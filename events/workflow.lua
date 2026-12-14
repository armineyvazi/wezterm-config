-- Workflow helpers, each bound to a key in config/bindings.lua:
--   workflow.agents        agent switcher: every agent session + status, Enter jumps
--   workflow.projects      project launcher: fuzzy-pick a repo -> its own workspace
--   open-uri (editfile:)   click a "path/file.ext:line" -> open it in nvim
--   workflow.pick-file     quick-select a path on screen -> open it in nvim
--   workflow.copy-output   copy the last command's output (needs shell integration)
--   workflow.send-agents   type one prompt, send it to several agent sessions
--   workflow.font-*        font size, remembered per monitor
--   workflow.session-*     save / restore workspaces (tabs, splits, folders)
local wezterm = require('wezterm')
local agents = require('utils.agents')
local act = wezterm.action
local mux = wezterm.mux

local M = {}

local HOME = wezterm.home_dir
local STATE_DIR = HOME .. '/.local/share/wezterm'
local SESSION_DIR = STATE_DIR .. '/sessions'
local FONT_FILE = STATE_DIR .. '/font-sizes.json'
local PROJECT_ROOTS = { HOME .. '/Dropbox/coding', HOME .. '/.config' }
local NVIM = '/opt/homebrew/bin/nvim'
local NVIM_APPNAME = 'nvim-lazyvim' -- same config as the `nvl` alias
local SHELL = os.getenv('SHELL') or '/bin/zsh'

-- ── small helpers ───────────────────────────────────────────────────────────
local json_encode = (wezterm.serde and wezterm.serde.json_encode) or wezterm.json_encode
local json_decode = (wezterm.serde and wezterm.serde.json_decode) or wezterm.json_parse

local function read_file(path)
   local f = io.open(path, 'r')
   if not f then return nil end
   local s = f:read('a')
   f:close()
   return s
end

local function write_file(path, s)
   os.execute('mkdir -p ' .. wezterm.shell_quote_arg(path:match('^(.*)/')))
   local f = io.open(path, 'w')
   if not f then return false end
   f:write(s)
   f:close()
   return true
end

local function exists(path)
   local f = io.open(path, 'r')
   if f then f:close() end
   return f ~= nil
end

local function pane_cwd(pane)
   local ok, cwd = pcall(function() return pane:get_current_working_dir() end)
   if not ok or not cwd then return nil end
   if type(cwd) == 'string' then return (cwd:gsub('^file://[^/]*', '')) end
   return cwd.file_path
end

-- Short feedback message. Uses the notifier app (notifier/build.sh), since
-- WezTerm's own toast_notification needs a code-signed WezTerm.
local NOTIFIER = wezterm.config_dir .. '/notifier/apps/terminal.app/Contents/MacOS/AgentNotify'
local function toast(title, body)
   if exists(NOTIFIER) then
      wezterm.background_child_process({ NOTIFIER, '--title', title, '--body', body })
   else
      wezterm.log_info(title .. ': ' .. body)
   end
end

local function sh_quote(s)
   return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- Every pane in every window: { pane, tab, tab_index, mux_window, workspace }
local function all_panes()
   local out = {}
   for _, mw in ipairs(mux.all_windows()) do
      for ti, tab in ipairs(mw:tabs()) do
         for _, pane in ipairs(tab:panes()) do
            table.insert(out, { pane = pane, tab = tab, tab_index = ti, mux_window = mw,
                                workspace = mw:get_workspace() })
         end
      end
   end
   return out
end

local function focus_pane(window, entry)
   if entry.workspace ~= mux.get_active_workspace() then
      window:perform_action(act.SwitchToWorkspace({ name = entry.workspace }), window:active_pane())
   end
   entry.tab:activate()
   entry.pane:activate()
end

-- ── 1. agent switcher ───────────────────────────────────────────────────────
local STATUS = {
   input   = { order = 1, icon = '🔔', text = 'needs you', color = '#fab387' },
   done    = { order = 2, icon = '✅', text = 'done',      color = '#a6e3a1' },
   working = { order = 3, icon = '⏳', text = 'working',   color = '#89b4fa' },
   idle    = { order = 4, icon = '💤', text = 'idle',      color = '#7f849c' },
}

local function agent_sessions()
   local list = {}
   for _, e in ipairs(all_panes()) do
      local id = agents.pane_agent(e.pane)
      if id then
         e.agent = id
         e.status = agents.status(e.pane)
         e.project = agents.basename(pane_cwd(e.pane) or '')
         table.insert(list, e)
      end
   end
   table.sort(list, function(a, b)
      local oa, ob = STATUS[a.status].order, STATUS[b.status].order
      if oa ~= ob then return oa < ob end
      return a.pane:pane_id() < b.pane:pane_id()
   end)
   return list
end

wezterm.on('workflow.agents', function(window, pane)
   local list = agent_sessions()
   if #list == 0 then
      toast('Agents', 'No agent sessions running')
      return
   end
   local here = mux.get_active_workspace()
   local choices = {}
   for _, e in ipairs(list) do
      local s = STATUS[e.status]
      local where = 'tab ' .. e.tab_index .. (e.workspace ~= here and ('  [' .. e.workspace .. ']') or '')
      table.insert(choices, {
         id = tostring(e.pane:pane_id()),
         label = wezterm.format({
            { Text = s.icon .. '  ' },
            { Foreground = { Color = s.color } }, { Text = string.format('%-10s', s.text) },
            { Foreground = { Color = '#cdd6f4' } }, { Attribute = { Intensity = 'Bold' } },
            { Text = string.format('%-12s', agents.name(e.agent)) },
            'ResetAttributes', { Foreground = { Color = '#bac2de' } }, { Text = e.project },
            { Foreground = { Color = '#585b70' } }, { Text = '   ' .. where },
         }),
      })
   end
   window:perform_action(act.InputSelector({
      title = 'Agents',
      fuzzy_description = 'Jump to agent: ',
      fuzzy = true,
      choices = choices,
      action = wezterm.action_callback(function(win, _, id)
         if not id then return end
         for _, e in ipairs(list) do
            if tostring(e.pane:pane_id()) == id then return focus_pane(win, e) end
         end
      end),
   }), pane)
end)

-- Looking at an agent clears its "done"/"needs you" status
wezterm.on('update-status', function(window, pane)
   if window:is_focused() then agents.set_state(pane:pane_id(), nil) end
end)

-- ── 2. project launcher ─────────────────────────────────────────────────────
local function find_projects()
   local args = { 'find' }
   for _, r in ipairs(PROJECT_ROOTS) do table.insert(args, r) end
   for _, a in ipairs({ '-maxdepth', '4', '-type', 'd', '-name', '.git', '-prune' }) do
      table.insert(args, a)
   end
   local ok, stdout = wezterm.run_child_process(args)
   local list = {}
   if not ok and (stdout or '') == '' then return list end
   for line in stdout:gmatch('[^\n]+') do
      table.insert(list, (line:gsub('/%.git$', '')))
   end
   table.sort(list)
   return list
end

-- New workspace layout: shell for an agent (left), nvim (right), small shell (bottom-left)
local function open_project(window, pane, path)
   local name = agents.basename(path)
   for _, ws in ipairs(mux.get_workspace_names()) do
      if ws == name then
         return window:perform_action(act.SwitchToWorkspace({ name = name }), pane)
      end
   end
   local _, main, _ = mux.spawn_window({ workspace = name, cwd = path })
   main:split({
      direction = 'Right', size = 0.5, cwd = path,
      args = { SHELL, '-lc', 'NVIM_APPNAME=' .. NVIM_APPNAME .. ' ' .. NVIM .. '; exec ' .. SHELL .. ' -l' },
   })
   main:split({ direction = 'Bottom', size = 0.25, cwd = path })
   main:activate()
   window:perform_action(act.SwitchToWorkspace({ name = name }), pane)
end

wezterm.on('workflow.projects', function(window, pane)
   local open = {}
   for _, ws in ipairs(mux.get_workspace_names()) do open[ws] = true end
   local choices = {}
   for _, path in ipairs(find_projects()) do
      local name = agents.basename(path)
      local short = path:gsub('^' .. HOME:gsub('%p', '%%%0'), '~')
      table.insert(choices, {
         id = path,
         label = wezterm.format({
            { Foreground = { Color = open[name] and '#a6e3a1' or '#585b70' } },
            { Text = open[name] and '● ' or '  ' },
            { Foreground = { Color = '#cdd6f4' } }, { Attribute = { Intensity = 'Bold' } },
            { Text = string.format('%-28s', name) },
            'ResetAttributes', { Foreground = { Color = '#585b70' } }, { Text = short },
         }),
      })
   end
   window:perform_action(act.InputSelector({
      title = 'Projects',
      fuzzy_description = 'Open project (● = already open): ',
      fuzzy = true,
      choices = choices,
      action = wezterm.action_callback(function(win, p, id)
         if id then open_project(win, p, id) end
      end),
   }), pane)
end)

-- ── 3. open "path/file.ext:line" in nvim ────────────────────────────────────
-- In this tab's nvim if there is one, else in a new split on the right.
local function open_in_nvim(window, pane, target)
   local path, line = target:match('^(.-):(%d+)')
   path = path or target
   line = line or '1'
   if path:sub(1, 1) == '~' then path = HOME .. path:sub(2) end
   if path:sub(1, 1) ~= '/' then path = (pane_cwd(pane) or HOME) .. '/' .. path end
   -- The path is typed into nvim as an :e command, so only plain path characters
   -- are allowed (no | ! ` $ quotes or newlines that nvim would run as commands).
   if not path:match('^[%w%._@+%-/~ ]+$') then
      toast('Open file', 'Refusing unsafe path: ' .. path)
      return
   end
   if not exists(path) then
      toast('Open file', 'Not found: ' .. path)
      return
   end
   local tab = pane:tab()
   for _, p in ipairs(tab and tab:panes() or {}) do
      local ok, proc = pcall(function() return p:get_foreground_process_name() end)
      if ok and agents.basename(proc) == 'nvim' then
         p:activate()
         window:perform_action(act.SendKey({ key = 'Escape' }), p)
         window:perform_action(act.SendString(':e +' .. line .. ' ' .. path:gsub('([ %%#])', '\\%1') .. '\r'), p)
         return
      end
   end
   pane:split({
      direction = 'Right', size = 0.5,
      args = { SHELL, '-lc', 'NVIM_APPNAME=' .. NVIM_APPNAME .. ' ' .. NVIM .. ' +' .. line .. ' '
         .. sh_quote(path) .. '; exec ' .. SHELL .. ' -l' },
   })
end

wezterm.on('open-uri', function(window, pane, uri)
   local target = uri:match('^editfile:(.+)$')
   if not target then return end -- other links: default handling
   open_in_nvim(window, pane, target)
   return false
end)

wezterm.on('workflow.pick-file', function(window, pane)
   window:perform_action(act.QuickSelectArgs({
      label = 'open in nvim',
      patterns = {
         [[(?:~|\.{1,2})?/?(?:[\w.@+-]+/)+[\w.@+-]+(?::\d+)?]], -- a/b/c.rs(:12)
         [[\b[\w@+-]+\.[A-Za-z][A-Za-z0-9]*:\d+]],             -- main.go:12
      },
      action = wezterm.action_callback(function(win, p)
         local text = win:get_selection_text_for_pane(p)
         if text and text ~= '' then open_in_nvim(win, p, text) end
      end),
   }), pane)
end)

-- ── 5. copy the last command's output (OSC 133 zones from shell integration)
wezterm.on('workflow.copy-output', function(window, pane)
   local zones = pane:get_semantic_zones('Output')
   for i = #zones, 1, -1 do
      local text = pane:get_text_from_semantic_zone(zones[i]):gsub('%s+$', '')
      if text ~= '' then
         window:copy_to_clipboard(text, 'Clipboard')
         toast('Copied', 'Last command output (' .. select(2, text:gsub('\n', '')) + 1 .. ' lines)')
         return
      end
   end
   toast('Copy output', 'No command output found (shell integration on?)')
end)

-- ── 7. send one prompt to several agents ────────────────────────────────────
local function send_prompt(window, targets, text)
   for _, e in ipairs(targets) do
      e.pane:send_paste(text)
   end
   -- after the paste lands, press Enter in each (an Enter inside the paste wouldn't submit)
   wezterm.time.call_after(0.4, function()
      for _, e in ipairs(targets) do
         window:perform_action(act.SendKey({ key = 'Enter' }), e.pane)
      end
   end)
end

wezterm.on('workflow.send-agents', function(window, pane)
   local list = agent_sessions()
   if #list == 0 then
      toast('Agents', 'No agent sessions running')
      return
   end
   local here_tab = pane:tab() and pane:tab():tab_id()
   local in_tab = {}
   for _, e in ipairs(list) do
      if e.tab:tab_id() == here_tab then table.insert(in_tab, e) end
   end
   local choices = {
      { id = 'all', label = 'All agents (' .. #list .. ')' },
   }
   if #in_tab > 0 and #in_tab < #list then
      table.insert(choices, { id = 'tab', label = 'Agents in this tab (' .. #in_tab .. ')' })
   end
   for _, e in ipairs(list) do
      table.insert(choices, {
         id = tostring(e.pane:pane_id()),
         label = 'Only ' .. agents.name(e.agent) .. ' · ' .. e.project .. ' (tab ' .. e.tab_index .. ')',
      })
   end
   window:perform_action(act.InputSelector({
      title = 'Send prompt to…',
      choices = choices,
      action = wezterm.action_callback(function(win, p, id)
         if not id then return end
         local targets = {}
         if id == 'all' then targets = list
         elseif id == 'tab' then targets = in_tab
         else
            for _, e in ipairs(list) do
               if tostring(e.pane:pane_id()) == id then targets = { e } end
            end
         end
         win:perform_action(act.PromptInputLine({
            description = wezterm.format({
               { Attribute = { Intensity = 'Bold' } },
               { Text = 'Prompt for ' .. #targets .. ' agent(s), Enter to send, Esc to cancel:' },
            }),
            action = wezterm.action_callback(function(w, _, line)
               if line and line ~= '' then send_prompt(w, targets, line) end
            end),
         }), p)
      end),
   }), pane)
end)

-- ── 6. font size per monitor ────────────────────────────────────────────────
-- Adjust with Leader f then k/j/r; the size is saved for the monitor the window
-- is on and applied again whenever a window lands on that monitor.
local DEFAULT_FONT_SIZE = require('config.fonts').font_size

local function font_sizes()
   if not wezterm.GLOBAL.font_sizes then
      local ok, data = pcall(json_decode, read_file(FONT_FILE) or '{}')
      wezterm.GLOBAL.font_sizes = (ok and type(data) == 'table') and data or {}
   end
   return wezterm.GLOBAL.font_sizes
end

local function screen_name()
   local ok, screens = pcall(wezterm.gui.screens)
   return ok and screens.active and screens.active.name or 'default'
end

local function apply_font(window, size)
   local o = window:get_config_overrides() or {}
   if o.font_size ~= size then
      o.font_size = size
      window:set_config_overrides(o)
   end
end

wezterm.on('update-status', function(window, _)
   local key = 'font_screen_' .. window:window_id()
   local screen = screen_name()
   if wezterm.GLOBAL[key] == screen then return end
   wezterm.GLOBAL[key] = screen
   apply_font(window, font_sizes()[screen] or DEFAULT_FONT_SIZE)
end)

local function change_font(window, delta)
   local screen = screen_name()
   local sizes = font_sizes()
   local size = delta and math.max(6, (sizes[screen] or DEFAULT_FONT_SIZE) + delta) or DEFAULT_FONT_SIZE
   sizes[screen] = (size ~= DEFAULT_FONT_SIZE) and size or nil
   wezterm.GLOBAL.font_sizes = sizes
   write_file(FONT_FILE, json_encode(sizes))
   apply_font(window, size)
end

wezterm.on('workflow.font-bigger', function(window) change_font(window, 0.5) end)
wezterm.on('workflow.font-smaller', function(window) change_font(window, -0.5) end)
wezterm.on('workflow.font-reset', function(window) change_font(window, nil) end)

-- ── 4. sessions: save / restore workspaces ──────────────────────────────────
-- Saves every tab's split layout and each pane's folder (not running programs).
-- Auto-saves every 5 minutes; Cmd+Ctrl+S saves now, Cmd+Ctrl+R restores.
local function save_workspace(name)
   local data = { workspace = name, saved = os.date('%Y-%m-%d %H:%M'), tabs = {} }
   for _, mw in ipairs(mux.all_windows()) do
      if mw:get_workspace() == name then
         for _, tab in ipairs(mw:tabs()) do
            local panes = {}
            for _, info in ipairs(tab:panes_with_info()) do
               table.insert(panes, {
                  left = info.left, top = info.top, width = info.width, height = info.height,
                  cwd = pane_cwd(info.pane) or HOME,
               })
            end
            table.insert(data.tabs, { title = tab:get_title(), panes = panes })
         end
      end
   end
   if #data.tabs == 0 then return false end
   return write_file(SESSION_DIR .. '/' .. name:gsub('[^%w._-]', '_') .. '.json', json_encode(data))
end

local function save_all()
   local n = 0
   for _, ws in ipairs(mux.get_workspace_names()) do
      if save_workspace(ws) then n = n + 1 end
   end
   wezterm.GLOBAL.session_saved_at = os.time()
   return n
end

-- Rebuild a tab's splits: cut the panes' rectangles along a full-height (Right)
-- or full-width (Bottom) line, split, and recurse into both halves.
local function top_left(items)
   table.sort(items, function(a, b) return a.top < b.top or (a.top == b.top and a.left < b.left) end)
   return items[1]
end

local function build(pane, items)
   if #items <= 1 then return end
   for _, dir in ipairs({ 'Right', 'Bottom' }) do
      local pos, len = 'left', 'width'
      if dir == 'Bottom' then pos, len = 'top', 'height' end
      local lo, hi = math.huge, 0
      for _, it in ipairs(items) do
         lo = math.min(lo, it[pos])
         hi = math.max(hi, it[pos] + it[len])
      end
      for _, cut in ipairs(items) do
         local x = cut[pos]
         if x > lo then
            local a, b, clean = {}, {}, true
            for _, it in ipairs(items) do
               if it[pos] + it[len] <= x then table.insert(a, it)
               elseif it[pos] >= x then table.insert(b, it)
               else clean = false break end
            end
            if clean and #a > 0 and #b > 0 then
               local new = pane:split({
                  direction = dir, size = (hi - x) / (hi - lo), cwd = top_left(b).cwd,
               })
               build(pane, a)
               build(new, b)
               return
            end
         end
      end
   end
end

local function restore_workspace(window, pane, file)
   local ok, data = pcall(json_decode, read_file(file) or '')
   if not ok or type(data) ~= 'table' or not data.tabs then return end
   local name = data.workspace
   for _, ws in ipairs(mux.get_workspace_names()) do
      if ws == name then
         return window:perform_action(act.SwitchToWorkspace({ name = name }), pane)
      end
   end
   local mw
   for i, t in ipairs(data.tabs) do
      local first = top_left(t.panes)
      local tab, root
      if i == 1 then
         tab, root, mw = mux.spawn_window({ workspace = name, cwd = first.cwd })
      else
         tab, root = mw:spawn_tab({ cwd = first.cwd })
      end
      build(root, t.panes)
      if t.title and t.title ~= '' then tab:set_title(t.title) end
   end
   window:perform_action(act.SwitchToWorkspace({ name = name }), pane)
end

wezterm.on('workflow.session-save', function(window)
   local n = save_all()
   toast('Sessions', 'Saved ' .. n .. ' workspace(s)')
end)

wezterm.on('workflow.session-restore', function(window, pane)
   local ok, stdout = wezterm.run_child_process({ 'sh', '-c', 'ls -t "$0"/*.json 2>/dev/null', SESSION_DIR })
   local choices = {}
   for file in (ok and stdout or ''):gmatch('[^\n]+') do
      local okd, data = pcall(json_decode, read_file(file) or '')
      if okd and type(data) == 'table' and data.workspace then
         local panes = 0
         for _, t in ipairs(data.tabs or {}) do panes = panes + #(t.panes or {}) end
         table.insert(choices, {
            id = file,
            label = string.format('%-24s %d tabs, %d panes   saved %s',
               data.workspace, #(data.tabs or {}), panes, data.saved or '?'),
         })
      end
   end
   if #choices == 0 then
      toast('Sessions', 'No saved sessions yet (Cmd+Ctrl+S)')
      return
   end
   window:perform_action(act.InputSelector({
      title = 'Restore session',
      fuzzy = true,
      choices = choices,
      action = wezterm.action_callback(function(win, p, id)
         if id then restore_workspace(win, p, id) end
      end),
   }), pane)
end)

-- auto-save every 5 minutes
wezterm.on('update-status', function()
   local last = wezterm.GLOBAL.session_saved_at or 0
   if os.time() - last >= 300 then save_all() end
end)

M.setup = function() end -- handlers register on require
return M
