#!/bin/bash
# Builds one notifier app per agent into notifier/apps/<id>.app, each with the
# agent's name and logo, so macOS shows them on the notification.
# Logo per agent, first found: logos/<id>.png|.icns (your own) -> the app icon
# listed below -> a generated letter badge. Re-run after changing any of them.
set -euo pipefail
cd "$(dirname "$0")"

# id | display name | logo source (installed app icon, may be empty) | badge letter | badge color
AGENTS='
claude|Claude Code|/Applications/Claude.app/Contents/Resources/electron.icns|C|#fab387
codex|Codex||X|#cdd6f4
grok|Grok||G|#cdd6f4
cursor|Cursor Agent|/Applications/Cursor.app/Contents/Resources/Cursor.icns|C|#89b4fa
antigravity|Antigravity|/Applications/Antigravity.app/Contents/Resources/icon.icns|A|#cba6f7
terminal|Terminal|/Applications/WezTerm.app/Contents/Resources/terminal.icns|T|#a6e3a1
'

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -O -o "$work/AgentNotify" AgentNotify.swift
mkdir -p apps logos

# png -> icns
png_to_icns() {
   local set="$work/$2.iconset"
   mkdir -p "$set"
   for s in 16 32 128 256 512; do
      sips -z $s $s "$1" --out "$set/icon_${s}x${s}.png" >/dev/null
      sips -z $((s * 2)) $((s * 2)) "$1" --out "$set/icon_${s}x${s}@2x.png" >/dev/null
   done
   iconutil -c icns "$set" -o "$3"
}

while IFS='|' read -r id name src letter color; do
   [ -n "$id" ] || continue
   app="apps/$id.app"
   rm -rf "$app"
   mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
   cp "$work/AgentNotify" "$app/Contents/MacOS/AgentNotify"

   icon="$app/Contents/Resources/AppIcon.icns"
   if [ -f "logos/$id.icns" ]; then cp "logos/$id.icns" "$icon"
   elif [ -f "logos/$id.png" ]; then png_to_icns "logos/$id.png" "$id" "$icon"
   elif [ -n "$src" ] && [ -f "$src" ]; then cp "$src" "$icon"
   else
      "$work/AgentNotify" --badge "$work/$id-badge.png" --letter "$letter" --color "$color"
      png_to_icns "$work/$id-badge.png" "$id" "$icon"
   fi

   cat >"$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
   <key>CFBundleIdentifier</key><string>local.agentnotify.$id</string>
   <key>CFBundleName</key><string>$name</string>
   <key>CFBundleDisplayName</key><string>$name</string>
   <key>CFBundleExecutable</key><string>AgentNotify</string>
   <key>CFBundleIconFile</key><string>AppIcon</string>
   <key>CFBundlePackageType</key><string>APPL</string>
   <key>CFBundleShortVersionString</key><string>1.0</string>
   <key>CFBundleVersion</key><string>1</string>
   <key>LSUIElement</key><true/>
</dict></plist>
EOF
   # Ad-hoc signature: macOS only allows notifications from signed apps
   codesign --force --sign - "$app" >/dev/null 2>&1
   /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$app"
   echo "built $app ($name)"
done <<<"$AGENTS"
