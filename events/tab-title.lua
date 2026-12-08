local wezterm = require('wezterm')
local OptsValidator = require('utils.opts-validator')

---@alias Event.TabTitleOptions { unseen_icon: 'circle' | 'numbered_circle' | 'numbered_box', hide_active_tab_unseen: boolean }

local EVENT_OPTS = {}

---@type OptsSchema
EVENT_OPTS.schema = {
   {
      name = 'unseen_icon',
      type = 'string',
      enum = { 'circle', 'numbered_circle', 'numbered_box' },
      default = 'circle',
   },
   {
      name = 'hide_active_tab_unseen',
      type = 'boolean',
      default = true,
   },
}
EVENT_OPTS.validator = OptsValidator:new(EVENT_OPTS.schema)

local nf = wezterm.nerdfonts
local M = {}

local GLYPH_ADMIN = nf.md_shield_half_full
local GLYPH_LINUX = nf.cod_terminal_linux
local GLYPH_DEBUG = nf.fa_bug
local GLYPH_CIRCLE = nf.fa_circle
local GLYPH_SEARCH = '🔭'

local GLYPH_UNSEEN_NUMBERED_BOX = {
   [1] = nf.md_numeric_1_box_multiple,
   [2] = nf.md_numeric_2_box_multiple,
   [3] = nf.md_numeric_3_box_multiple,
   [4] = nf.md_numeric_4_box_multiple,
   [5] = nf.md_numeric_5_box_multiple,
   [6] = nf.md_numeric_6_box_multiple,
   [7] = nf.md_numeric_7_box_multiple,
   [8] = nf.md_numeric_8_box_multiple,
   [9] = nf.md_numeric_9_box_multiple,
   [10] = nf.md_numeric_9_plus_box_multiple,
}

local GLYPH_UNSEEN_NUMBERED_CIRCLE = {
   [1] = nf.md_numeric_1_circle,
   [2] = nf.md_numeric_2_circle,
   [3] = nf.md_numeric_3_circle,
   [4] = nf.md_numeric_4_circle,
   [5] = nf.md_numeric_5_circle,
   [6] = nf.md_numeric_6_circle,
   [7] = nf.md_numeric_7_circle,
   [8] = nf.md_numeric_8_circle,
   [9] = nf.md_numeric_9_circle,
   [10] = nf.md_numeric_9_plus_circle,
}

---@type table<number, { locked: boolean, title: string }>
local locked_titles = {}

local function clean_process_name(proc)
   local a = string.gsub(proc, '(.*[/\\])(.*)', '%2')
   return a:gsub('%.exe$', '')
end

local function unseen_count(panes)
   local count = 0
   for i = 1, #panes do
      if panes[i].has_unseen_output then
         count = math.min(count + 1, 10)
      end
   end
   return count
end

local function build_title(opts, tab)
   local id = tab.tab_id
   if locked_titles[id] and locked_titles[id].locked then
      return locked_titles[id].title
   end

   local process = clean_process_name(tab.active_pane.foreground_process_name)
   local base = tab.active_pane.title
   local title

   if base == 'Debug' then
      title = GLYPH_DEBUG .. ' DEBUG'
   elseif base:match('^InputSelector:') then
      title = base:gsub('InputSelector:', GLYPH_SEARCH)
   elseif process:len() > 0 then
      title = process .. ' ~ ' .. base
   else
      title = base
   end

   if base:match('^Administrator: ') or base:match('(Admin)') then
      title = GLYPH_ADMIN .. ' ' .. title
   elseif process:match('^wsl') then
      title = GLYPH_LINUX .. ' ' .. title
   end

   local show_unseen = not opts.hide_active_tab_unseen or not tab.is_active
   local count = show_unseen and unseen_count(tab.panes) or 0
   if count > 0 then
      local icon = GLYPH_CIRCLE
      if opts.unseen_icon == 'numbered_box' then
         icon = GLYPH_UNSEEN_NUMBERED_BOX[count]
      elseif opts.unseen_icon == 'numbered_circle' then
         icon = GLYPH_UNSEEN_NUMBERED_CIRCLE[count]
      end
      title = title .. ' ' .. icon
   end

   return title
end

---@param opts? Event.TabTitleOptions
M.setup = function(opts)
   local valid_opts, err = EVENT_OPTS.validator:validate(opts or {})
   if err then
      wezterm.log_error(err)
   end

   wezterm.on('tabs.manual-update-tab-title', function(window, pane)
      window:perform_action(
         wezterm.action.PromptInputLine({
            description = wezterm.format({
               { Foreground = { Color = '#FFFFFF' } },
               { Attribute = { Intensity = 'Bold' } },
               { Text = 'Enter new name for tab' },
            }),
            action = wezterm.action_callback(function(_window, _pane, line)
               if line ~= nil then
                  local id = window:active_tab():tab_id()
                  locked_titles[id] = { locked = true, title = line }
               end
            end),
         }),
         pane
      )
   end)

   wezterm.on('tabs.reset-tab-title', function(window, _pane)
      local id = window:active_tab():tab_id()
      if locked_titles[id] then
         locked_titles[id].locked = false
      end
   end)

   wezterm.on('tabs.toggle-tab-bar', function(window, _pane)
      local effective_config = window:effective_config()
      window:set_config_overrides({
         enable_tab_bar = not effective_config.enable_tab_bar,
         background = effective_config.background,
      })
   end)

   wezterm.on('format-tab-title', function(tab, _tabs, _panes, _config, _hover, _max_width)
      return ' ' .. build_title(valid_opts, tab) .. ' '
   end)
end

return M
