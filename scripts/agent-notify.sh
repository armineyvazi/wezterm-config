#!/bin/bash
# Agent hook -> WezTerm notification. Usage: agent-notify.sh <agent> [json]
#   Claude Code (Stop/Notification hooks): JSON on stdin
#   Codex (notify = [...] in ~/.codex/config.toml): JSON as the last argument
# Sets the user var "agent_notify" on this session's WezTerm pane; the
# 'user-var-changed' handler in wezterm.lua shows the notification and marks
# the tab. Always exits 0 so it can never block the agent.

[ -n "$WEZTERM_PANE" ] || exit 0
command -v jq >/dev/null || exit 0
agent=${1:-}
if [ $# -ge 2 ]; then input=${!#}; else input=$(cat); fi

field() { jq -r "$1 // empty" <<<"$input" 2>/dev/null; }
one_line() { tr -s '\n\t\r ' ' ' | sed 's/^ //; s/ $//' | cut -c1-160; }

cwd=$(field '.cwd')
project=$(basename "${cwd:-$PWD}")

case "$(field '.hook_event_name // .type')" in
   Notification)
      event=input
      message=$(field '.message')
      ;;
   *) # Claude "Stop", Codex "agent-turn-complete"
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
