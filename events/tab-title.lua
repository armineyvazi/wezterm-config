-- Tab keybinding events (see config/bindings.lua).
-- Tab *rendering* lives in the "BOTTOM BAR" block in wezterm.lua; this file
-- only handles renaming / resetting a tab and toggling the tab bar.
local wezterm = require('wezterm')

local M = {}

M.setup = function()
   -- SUPER+0: give the active tab a custom name (shown instead of the program)
   wezterm.on('tabs.manual-update-tab-title', function(window, pane)
      window:perform_action(
         wezterm.action.PromptInputLine({
            description = wezterm.format({
               { Foreground = { Color = '#FFFFFF' } },
               { Attribute = { Intensity = 'Bold' } },
               { Text = 'Enter new name for tab' },
            }),
            action = wezterm.action_callback(function(win, _pane, line)
               if line ~= nil then
                  win:active_tab():set_title(line)
               end
            end),
         }),
         pane
      )
   end)

   -- SUPER+SHIFT+0: drop the custom name, go back to the program name
   wezterm.on('tabs.reset-tab-title', function(window, _pane)
      window:active_tab():set_title('')
   end)

   -- SUPER+9: show / hide the tab bar
   wezterm.on('tabs.toggle-tab-bar', function(window, _pane)
      local effective_config = window:effective_config()
      window:set_config_overrides({
         enable_tab_bar = not effective_config.enable_tab_bar,
         background = effective_config.background,
      })
   end)
end

return M
