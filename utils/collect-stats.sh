#!/usr/bin/env bash
# Background system-stats collector for the wezterm right status bar.
#
# Writes a single line "CPU GPU MEM NET_UP NET_DOWN" to the stats file every
# INTERVAL seconds. This runs OUTSIDE wezterm's GUI thread so that gathering
# stats never blocks rendering or input. The lua side only reads the file.
#
# Runs as a singleton (atomic mkdir lock), so it is safe to launch it
# repeatedly from several WezTerm windows.

set -u

# Avoid "illegal byte sequence" from sed/awk on binary-ish ioreg output.
export LC_ALL=C

STATS_FILE="${1:-$HOME/.cache/wezterm-stats}"
INTERVAL="${2:-2}"

mkdir -p "$(dirname "$STATS_FILE")"

# Singleton guard via atomic mkdir. Never delete a lock while waiting for the
# owner to publish its pid — that race used to let a second collector start
# and overwrite good GPU readings with 0.
LOCKDIR="${STATS_FILE}.lockdir"
if ! mkdir "$LOCKDIR" 2>/dev/null; then
   oldpid=""
   for _ in 1 2 3 4 5 6 7 8 9 10; do
      oldpid=$(cat "$LOCKDIR/pid" 2>/dev/null || true)
      [ -n "$oldpid" ] && break
      sleep 0.05
   done
   if [ -n "$oldpid" ] && kill -0 "$oldpid" 2>/dev/null; then
      exit 0
   fi
   # Owner dead or never published — reclaim once.
   rm -rf "$LOCKDIR"
   mkdir "$LOCKDIR" 2>/dev/null || exit 0
fi
echo $$ >"$LOCKDIR/pid"
trap 'rm -rf "$LOCKDIR"; rm -f "${STATS_FILE}.pid"' EXIT INT TERM
echo $$ >"${STATS_FILE}.pid"

ncpu=$(sysctl -n hw.logicalcpu)
memtotal=$(sysctl -n hw.memsize)
pagesize=$(sysctl -n hw.pagesize)

fmt_rate() {
   awk -v b="$1" 'BEGIN{
      if (b < 0) b = 0
      if (b < 1024) printf "%dB/s", b
      else if (b < 1048576) printf "%dK/s", b / 1024
      else printf "%.1fM/s", b / 1048576
   }'
}

prev_i=""
prev_o=""
prev_t=""

while :; do
   now=$(date +%s)

   # CPU: sum of per-process %cpu, normalized by logical core count.
   cpu=$(ps -A -o %cpu | awk -v n="$ncpu" 'NR>1{s+=$1} END{p=s/n; if(p>100)p=100; printf "%d", p}')

   # GPU: max "Device Utilization %" across accelerators (no sudo required).
   # PerformanceStatistics is one dict line with many key=value pairs, so we must
   # extract the Device Utilization field by name — not awk $2 after splitting on '='.
   gpu=$(ioreg -r -d 1 -c IOAccelerator -w 0 2>/dev/null \
      | sed -nE 's/.*"Device Utilization %"[[:space:]]*=[[:space:]]*([0-9]+).*/\1/p' \
      | sort -n | tail -1)
   gpu=${gpu:-0}

   # Memory: (active + wired + compressed) pages * page size / total RAM.
   memused=$(vm_stat | awk -v ps="$pagesize" '
      /^Pages active:/{gsub(/\./,"",$3); a=$3+0}
      /^Pages wired down:/{gsub(/\./,"",$4); w=$4+0}
      /^Pages occupied by compressor:/{gsub(/\./,"",$NF); c=$NF+0}
      END{print (a+w+c)*ps}')
   mem=$(awk -v u="$memused" -v t="$memtotal" 'BEGIN{printf "%d", u*100/t}')

   # Network: byte deltas across non-loopback links since the last sample.
   read -r ib ob < <(netstat -ib | awk '/Link#/ && !/lo/{i+=$7; o+=$10} END{print i+0, o+0}')

   up="…"
   down="…"
   if [ -n "$prev_i" ]; then
      el=$((now - prev_t))
      [ "$el" -lt 1 ] && el=1
      up=$(fmt_rate $(((ob - prev_o) / el)))
      down=$(fmt_rate $(((ib - prev_i) / el)))
   fi
   prev_i=$ib
   prev_o=$ob
   prev_t=$now

   printf '%s %s %s %s %s\n' "$cpu" "$gpu" "$mem" "$up" "$down" >"${STATS_FILE}.tmp"
   mv -f "${STATS_FILE}.tmp" "$STATS_FILE"

   sleep "$INTERVAL"
done
