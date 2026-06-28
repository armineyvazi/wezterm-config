#!/usr/bin/env bash
# Background system-stats collector for the wezterm right status bar.
#
# Writes a single line "CPU GPU MEM NET_UP NET_DOWN" to the stats file every
# INTERVAL seconds. This runs OUTSIDE wezterm's GUI thread so that gathering
# stats never blocks rendering or input. The lua side only reads the file.
#
# Runs as a singleton (guarded by a pid file), so it is safe to launch it
# repeatedly.

set -u

STATS_FILE="${1:-$HOME/.cache/wezterm-stats}"
INTERVAL="${2:-2}"

mkdir -p "$(dirname "$STATS_FILE")"

# Singleton guard: bail out if a live collector is already running.
PIDFILE="${STATS_FILE}.pid"
if [ -f "$PIDFILE" ] && kill -0 "$(cat "$PIDFILE" 2>/dev/null)" 2>/dev/null; then
   exit 0
fi
echo $$ >"$PIDFILE"
trap 'rm -f "$PIDFILE"' EXIT INT TERM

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
   gpu=$(ioreg -r -d 1 -c IOAccelerator -w 0 2>/dev/null | awk -F= '
      /"Device Utilization %"/{gsub(/[^0-9]/,"",$2); if ($2+0 > m) m = $2+0}
      END{print m+0}')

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
