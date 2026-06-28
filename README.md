# My WezTerm Config

Personal WezTerm setup for macOS, based on [KevinSilvester/wezterm-config](https://github.com/KevinSilvester/wezterm-config).

![screenshot](./.github/screenshots/wezterm.gif)

## My customizations

- **Default shell** — zsh (with fish available in the launch menu)
- **Copy/paste** — `Cmd+C` / `Cmd+V` (macOS-native bindings)
- **Live system stats** — CPU, GPU, memory, and network usage in the right status bar (collected by a background script so the GUI never blocks)
- **Animated backdrops** — custom GIF wallpapers with lighter overlay opacity so motion stays visible
- **Matrix rain toggle** — `Super+Shift+M` toggles the matrix-rain backdrop on/off
- **Backdrop generators** — Python scripts in `backdrops/generators/` to regenerate animated wallpapers (see [backdrops/generators/README.md](./backdrops/generators/README.md))

Everything else (tab titles, GPU adapter picker, fuzzy backdrop search, keybinding layout) comes from the upstream config.

## Requirements

- [WezTerm](https://wezfurlong.org/wezterm/installation.html) — nightly recommended
- macOS (stats collector uses `sysctl` / `netstat`)
- Optional: `ffmpeg` + Python 3 if you want to regenerate backdrop GIFs

## Install

```bash
git clone git@github.com:armineyvazi/wezterm-config.git ~/.config/wezterm
```

WezTerm loads config from `~/.config/wezterm/wezterm.lua` automatically.

## Key bindings (custom)

| Action | Binding |
|--------|---------|
| Copy | `Cmd+C` |
| Paste | `Cmd+V` |
| Toggle matrix rain backdrop | `Super+Shift+M` |

See [config/bindings.lua](./config/bindings.lua) for the full keymap (backdrop cycling, GPU picker, tabs, splits, etc.).

## Credits

Forked from [KevinSilvester/wezterm-config](https://github.com/KevinSilvester/wezterm-config) — MIT License (see [LICENSE](./LICENSE)).
