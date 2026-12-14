-- Cheat sheet: ⌘⌃I (Cmd+Ctrl+I) opens a searchable list of the shortcuts.
-- Type to filter, Enter runs the selected one, Esc closes.
-- Keep in sync with config/bindings.lua when keys change.
local wezterm = require('wezterm')
local act = wezterm.action

local C = {
   section = '#cba6f7', key = '#fab387', desc = '#cdd6f4', dim = '#585b70',
}
local KEY_COL = 16 -- width of the key column, in cells

local function backdrop(method)
   return wezterm.action_callback(function(window)
      local backdrops = require('utils.backdrops')
      backdrops[method](backdrops, window)
   end)
end

-- { section } or { keys, description, action (optional: nil = reference only) }
-- ⌘ Cmd  ⌃ Ctrl  ⇧ Shift  ␣ Space   Leader = ⌘⌃␣
-- stylua: ignore
local ENTRIES = {
   { 'Agents & projects' },
   { '⌘⌃A',        'Agent switcher: jump to any agent session',  act.EmitEvent('workflow.agents') },
   { '⌘⌃O',        'Open a project in its own workspace',        act.EmitEvent('workflow.projects') },
   { '⌘⌃B',        'Send one prompt to several agents',          act.EmitEvent('workflow.send-agents') },
   { 'F5',         'Switch workspace',                           act.ShowLauncherArgs({ flags = 'FUZZY|WORKSPACES' }) },

   { 'Files & output' },
   { '⌃ click',    'Open file:line or URL under the mouse' },
   { '⌘⌃E',        'Pick a path on screen, open it in nvim',     act.EmitEvent('workflow.pick-file') },
   { '⌘⌃U',        'Pick a URL on screen, open it',              nil },
   { '⌘↑  ⌘↓',     'Jump to previous / next command',            act.ScrollToPrompt(-1) },
   { '⌘⌃Y',        'Copy the last command\'s output',            act.EmitEvent('workflow.copy-output') },
   { '⌘F',         'Search the scrollback',                      act.Search({ CaseInSensitiveString = '' }) },
   { 'F1',         'Copy mode (select text with the keyboard)',  act.ActivateCopyMode },

   { 'Tabs' },
   { '⌘T',         'New tab',                                    act.SpawnTab('DefaultDomain') },
   { '⌘[  ⌘]',     'Previous / next tab',                        act.ActivateTabRelative(1) },
   { '⌘⌃[  ⌘⌃]',   'Move tab left / right' },
   { '⌘0',         'Rename tab',                                 act.EmitEvent('tabs.manual-update-tab-title') },
   { '⌘⌃0',        'Reset tab name',                             act.EmitEvent('tabs.reset-tab-title') },
   { '⌘⌃W',        'Close tab',                                  act.CloseCurrentTab({ confirm = false }) },
   { '⌘9',         'Show / hide the tab bar',                    act.EmitEvent('tabs.toggle-tab-bar') },

   { 'Panes' },
   { '⌘\\',        'Split top / bottom',                         act.SplitVertical({ domain = 'CurrentPaneDomain' }) },
   { '⌘⌃\\',       'Split left / right',                         act.SplitHorizontal({ domain = 'CurrentPaneDomain' }) },
   { '⌘⌃H J K L',  'Move to the pane left / down / up / right' },
   { '⌘↩',         'Zoom pane (toggle)',                         act.TogglePaneZoomState },
   { '⌘⌃P',        'Swap panes',                                 act.PaneSelect({ alphabet = '1234567890', mode = 'SwapWithActiveKeepFocus' }) },
   { 'Leader P',   'Resize panes (then H J K L, Esc to stop)',   act.ActivateKeyTable({ name = 'resize_pane', one_shot = false }) },
   { '⌘W',         'Close pane',                                 act.CloseCurrentPane({ confirm = false }) },

   { 'Window & sessions' },
   { '⌘⌃F',        'Full screen (toggle)',                       act.ToggleFullScreen },
   { '⌘N',         'New window',                                 act.SpawnWindow },
   { '⌘-  ⌘=',     'Shrink / grow the window' },
   { '⌘⌃↩',        'Maximize the window' },
   { '⌘⌃S',        'Save sessions now (also every 5 min)',       act.EmitEvent('workflow.session-save') },
   { '⌘⌃R',        'Restore a saved session',                    act.EmitEvent('workflow.session-restore') },

   { 'Look' },
   { 'Leader F',   'Font size: K bigger, J smaller, R reset (per monitor)', act.ActivateKeyTable({ name = 'resize_font', one_shot = false }) },
   { '⌘/',         'Random background',                          backdrop('random') },
   { '⌘,  ⌘.',     'Previous / next background',                 backdrop('cycle_forward') },
   { '⌘⌃/',        'Choose a background',                        nil },
   { '⌘B',         'Background focus mode (toggle)',             backdrop('toggle_focus') },
   { '⌘⌃M',        'Matrix background (toggle)',                 backdrop('toggle_matrix') },

   { 'Help' },
   { 'F2',         'Command palette: every WezTerm action',      act.ActivateCommandPalette },
   { '⌘⌃I',         'This cheat sheet' },
   { 'Leader',     '⌘⌃␣  (then the next key)' },
}

local function pad(s, width)
   return s .. string.rep(' ', math.max(1, width - wezterm.column_width(s)))
end

wezterm.on('cheatsheet.open', function(window, pane)
   local choices, actions = {}, {}
   for i, e in ipairs(ENTRIES) do
      local id = tostring(i)
      if #e == 1 then
         table.insert(choices, {
            id = id,
            label = wezterm.format({
               { Foreground = { Color = C.section } }, { Attribute = { Intensity = 'Bold' } },
               { Text = '── ' .. e[1]:upper() .. ' ' .. string.rep('─', math.max(3, 44 - #e[1])) },
            }),
         })
      else
         actions[id] = e[3]
         table.insert(choices, {
            id = id,
            label = wezterm.format({
               { Text = '   ' },
               { Foreground = { Color = C.key } }, { Attribute = { Intensity = 'Bold' } },
               { Text = pad(e[1], KEY_COL) },
               'ResetAttributes',
               { Foreground = { Color = e[3] and C.desc or C.dim } }, { Text = e[2] },
            }),
         })
      end
   end
   window:perform_action(act.InputSelector({
      title = 'Cheat sheet',
      fuzzy = true,
      fuzzy_description = wezterm.format({
         { Foreground = { Color = C.section } }, { Attribute = { Intensity = 'Bold' } },
         { Text = ' Shortcuts ' },
         'ResetAttributes', { Foreground = { Color = C.dim } },
         { Text = '  type to search · Enter runs it · Esc closes:  ' },
      }),
      choices = choices,
      action = wezterm.action_callback(function(win, p, id)
         local a = id and actions[id]
         if a then win:perform_action(a, p) end
      end),
   }), pane)
end)

-- Also reachable from the command palette (F2): type "cheat".
wezterm.on('augment-command-palette', function()
   return { { brief = 'Cheat sheet: all shortcuts', icon = 'md_keyboard', action = act.EmitEvent('cheatsheet.open') } }
end)

return {}
