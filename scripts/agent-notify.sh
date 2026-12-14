#!/bin/bash
# Agent hook -> WezTerm notification. Usage: agent-notify.sh <agent> [json]
#   Claude Code (Stop/Notification hooks): JSON on stdin
#   Codex (notify = [...] in ~/.codex/config.toml): JSON as the last argument
#   Cursor (~/.cursor/hooks.json "stop") and Antigravity (~/.gemini/config/hooks.json
#   "Stop"): JSON on stdin
#   Grok and cursor-agent (same host; [[ui.notifications.hooks]]): env vars
# Sets the user var "agent_notify" on this session's WezTerm pane; the
# 'user-var-changed' handler in wezterm.lua shows the notification and marks
# the tab. Always prints "{}" (an empty hook reply) and exits 0, so it can
# never block the agent.

trap 'echo "{}"' EXIT
# Hooks may run with a minimal PATH
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:/Applications/WezTerm.app/Contents/MacOS"
[ -n "$WEZTERM_PANE" ] || exit 0
command -v jq >/dev/null || exit 0
agent=${1:-}
if [ -n "${GROK_EVENT:-}" ]; then
   # Grok / cursor-agent ([[ui.notifications.hooks]] in ~/.grok/config.toml):
   # the event comes in env vars, not stdin
   case "$GROK_EVENT" in
      approval_required) name=Notification ;;
      turn_complete) name=Stop ;;
      *) exit 0 ;;
   esac
   input=$(jq -n --arg e "$name" --arg m "${GROK_MESSAGE:-}" \
      '{hook_event_name: $e, message: $m, last_assistant_message: $m}')
elif [ $# -ge 2 ]; then input=${!#}; else input=$(cat); fi

field() { jq -r "$1 // empty" <<<"$input" 2>/dev/null; }
one_line() { tr -s '\n\t\r ' ' ' | sed 's/^ //; s/ $//' | cut -c1-160; }

# Antigravity fires Stop between steps too; only notify when the turn is over
[ "$(jq -r '.fullyIdle' <<<"$input" 2>/dev/null)" = "false" ] && exit 0
[ "$(jq -r '.continuationActive' <<<"$input" 2>/dev/null)" = "true" ] && exit 0
# Cursor: a turn you cancelled yourself needs no notification
[ "$(field '.status')" = "aborted" ] && exit 0

cwd=$(field '.cwd // .workspace_roots[0]')
project=$(basename "${cwd:-$PWD}")

case "$(field '.hook_event_name // .type')" in
   Notification)
      event=input
      message=$(field '.message')
      ;;
   *) # Claude/Antigravity "Stop", Cursor "stop", Codex "agent-turn-complete"
      event=done
      message=$(field '.last_assistant_message // ."last-assistant-message"')
      transcript=$(field '.transcript_path')
      if [ -z "$message" ] && [ -f "$transcript" ]; then
         message=$(tail -n 200 "$transcript" | jq -rs '
            [ .[] | select(.type == "assistant") | .message.content[]?
              | select(.type == "text") | .text ] | last // empty' 2>/dev/null)
      fi
      ;;
esac
message=$(printf '%s' "$message" | one_line)

# Hooks have no controlling terminal: write to this pane's tty directly
tty=$(wezterm cli list --format json 2>/dev/null |
   jq -r --argjson p "$WEZTERM_PANE" '.[] | select(.pane_id == $p) | .tty_name')
[ -w "$tty" ] || exit 0

US=$'\x1f'
value=$(printf '%s' "$event$US$agent$US$project$US$message$US$$-$(date +%s)" | base64 | tr -d '\n')
printf '\033]1337;SetUserVar=agent_notify=%s\007' "$value" >"$tty"
exit 0
