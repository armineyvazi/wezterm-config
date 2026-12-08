local wezterm = require('wezterm')
local platform = require('utils.platform')

-- The one font used everywhere: terminal here, and the tab/status bar
-- (window_frame.font in wezterm.lua reuses this same value via options.font).
local font = wezterm.font('JetBrainsMono Nerd Font', { weight = 'Medium' })

local font_size = platform.is_mac and 15 or 9.75

return {
   font = font,
   font_size = font_size,
   line_height = 1.15,

   --ref: https://wezfurlong.org/wezterm/config/lua/config/freetype_pcf_long_family_names.html#why-doesnt-wezterm-use-the-distro-freetype-or-match-its-configuration
   freetype_load_target = 'Normal', ---@type 'Normal'|'Light'|'Mono'|'HorizontalLcd'
   freetype_render_target = 'Normal', ---@type 'Normal'|'Light'|'Mono'|'HorizontalLcd'
}
