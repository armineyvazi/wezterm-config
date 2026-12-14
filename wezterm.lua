local wezterm = require('wezterm')
local Config = require('config')
local config = wezterm.config_builder()

require('utils.backdrops')
   -- :set_focus('#000000')
   :add_images_dir(require('wezterm').home_dir .. '/Downloads/wallpaper/')
   :set_images()
   :random()

require('events.tab-title').setup() -- rename / reset / toggle-tab-bar keybinding events
require('events.gui-startup').setup()
require('events.workflow') -- agent switcher, projects, file links, sessions, … (keys in config/bindings.lua)
require('events.cheatsheet') -- ⌘⌃I (Cmd+Ctrl+I) searchable shortcut list

local options = Config:init()
   :append(require('config.appearance'))
   :append(require('config.bindings'))
   :append(require('config.domains'))
   :append(require('config.fonts'))
   :append(require('config.general'))
   :append(require('config.launch')).options

-- ╔══════════════════════════════════════════════════════════════════════════╗
-- ║ BOTTOM BAR (tab bar + status bar)                                        ║
-- ║ Minimal Catppuccin Mocha bar at the bottom of the window:                ║
-- ║   left : "[leader]  1 <app icon> <project> ●    2 <app icon> <project>"   ║
-- ║   right: "<cpu> 41%  <mem> 76%  <gpu> 23%  <↓> 92K <↑> 4K  <bat> 80% …"    ║
-- ║ Everything that draws the bar lives in this block.                       ║
-- ╚══════════════════════════════════════════════════════════════════════════╝
do
   -- ── Palette ───────────────────────────────────────────────────────────────
   -- stylua: ignore
   local C = {
      fg = '#cdd6f4', val = '#bac2de', dim = '#585b70',
      blue = '#89b4fa', mauve = '#cba6f7', green = '#a6e3a1', peach = '#fab387',
      yellow = '#f9e2af', pink = '#f5c2e7', red = '#f38ba8', teal = '#94e2d5',
   }

   -- Terminal background, read from the palette the terminal actually uses
   -- (config.colors = colors/custom.lua), so bar and terminal can't drift apart.
   C.bg = (options.colors and options.colors.background) or '#1e1e2e'

   -- Bar background. The terminal is a wallpaper under a 96%-opaque color
   -- layer (utils/backdrops.lua); a fully transparent bar lets those same
   -- layers show through, so the bar looks exactly like the terminal.
   -- Set TRANSPARENT_BAR = false to paint the bar solid C.bg instead.
   local TRANSPARENT_BAR = true
   C.bar = TRANSPARENT_BAR and 'rgba(0, 0, 0, 0)' or C.bg

   -- Values above these thresholds (below, for battery) turn red
   local WARN = { cpu = 80, mem = 85, gpu = 85, bat = 20 }
   local GAP = '    ' -- spacing between right-side segments
   local NET_GAP = '  ' -- spacing between ↓ and ↑

   -- Hide-when-idle rules for the right side
   local HIDE = {
      gpu_at_or_below = 2, -- %
      net_below = 10 * 1024, -- bytes/s, both ↓ and ↑ must be below this
   }

   -- ── Icons ─────────────────────────────────────────────────────────────────
   -- Every codepoint below was checked with `wezterm ls-fonts --text`.
   -- Font that supplies each glyph: NF = JetBrainsMono Nerd Font,
   -- BI = bootstrap-icons, SI = Simple Icons (see the font list further down).
   local u = utf8.char
   -- stylua: ignore
   local ICON = {
      claude      = u(0xF914),  -- BI  (Bootstrap Icons logo, U+F914)
      cursor      = u(0xECB1),  -- SI  si-cursor
      vscode      = u(0xF0A1E), -- NF  md-microsoft_visual_studio_code
      antigravity = u(0xF1A0),  -- NF  fa-google (Antigravity is Google's; no Antigravity glyph exists)
      openai      = u(0xEC81),  -- NF  cod-openai (Codex)
      robot       = u(0xF06A9), -- NF  md-robot
      neovim      = u(0xE6AE),  -- NF  custom-neovim
      git         = u(0xE702),  -- NF  dev-git
      node        = u(0xE718),  -- NF  dev-nodejs_small
      bun         = u(0xE76F),  -- NF  dev-bun
      python      = u(0xE73C),  -- NF  dev-python
      server      = u(0xF048B), -- NF  md-server
      terminal    = u(0xF489),  -- NF  oct-terminal
      cpu         = u(0xF4BC),  -- NF  oct-cpu   (was md-chip, which looks like a RAM chip)
      mem         = u(0xEFC5),  -- NF  fa-memory (RAM stick; was md-memory, which looks like a CPU)
      folder      = u(0xF024B), -- NF  md-folder
      branch      = u(0xE725),  -- NF  dev-git_branch
      gpu         = u(0xF08AE), -- NF  md-expansion_card
      down        = u(0xF01DA), -- NF  md-download
      up          = u(0xF0552), -- NF  md-upload
      calendar    = u(0xF00ED), -- NF  md-calendar
      clock       = u(0xF0150), -- NF  md-clock_outline
      leader      = u(0xF030C), -- NF  md-keyboard
      attention   = u(0xF009E), -- NF  md-bell_ring
      active      = '●',        -- U+25CF, in JetBrainsMono itself
   }
   -- Battery by charge level: index 0 (<10%) … 10 (100%)
   -- stylua: ignore
   local BAT = {
      [0] = u(0xF008E), -- md-battery_outline
      u(0xF007A), u(0xF007B), u(0xF007C), u(0xF007D), u(0xF007E), -- md-battery_10 … _50
      u(0xF007F), u(0xF0080), u(0xF0081), u(0xF0082), u(0xF0079), -- md-battery_60 … _90, md-battery
   }
   -- stylua: ignore
   local BAT_CHARGING = {
      [0] = u(0xF089C), -- md-battery_charging_10
      u(0xF089C), u(0xF0086), u(0xF0087), u(0xF0088), u(0xF089D), -- md-battery_charging_10 … _50
      u(0xF0089), u(0xF089E), u(0xF008A), u(0xF008B), u(0xF0085), -- md-battery_charging_60 … _100
   }

   -- ── Tab apps ──────────────────────────────────────────────────────────────
   -- Matched (in order) against the lowercased basename of the tab's foreground
   -- process. `color = nil` means "use the tab's own color" (dim/blue/hover).
   -- Add a row to support another app.
   -- stylua: ignore
   local APPS = {
      { match = { '^%d+%.%d+', '^claude$' },        icon = ICON.claude,      color = C.peach },  -- this CLI runs as its version number, e.g. "2.1.339"
      { match = { '^cursor$', '^cursor%-agent$' },  icon = ICON.cursor,      color = C.blue },
      { match = { '^code$', '^code%-insiders$' },   icon = ICON.vscode,      color = C.blue },
      { match = { '^codex' },                       icon = ICON.openai,      color = C.teal },
      -- "agy" CLI; after a self-update the running binary is renamed "agy.<digits>.old"
      { match = { '^agy$', '^agy%.%d+%.old$', '^antigravity' }, icon = ICON.antigravity, color = C.mauve },
      { match = { '^agent%-host', '^grok' },        icon = ICON.robot,       color = C.val },
      { match = { '^n?vim$' },                      icon = ICON.neovim,      color = C.green },
      { match = { '^git$', '^lazygit$' },           icon = ICON.git,         color = C.peach },
      { match = { '^node$' },                       icon = ICON.node,        color = C.green },
      { match = { '^bun$' },                        icon = ICON.bun,         color = C.fg },
      { match = { '^python[%d%.]*$' },              icon = ICON.python,      color = C.yellow },
      { match = { '^ssh$' },                        icon = ICON.server,      color = C.teal },
   }
   local DEFAULT_APP = { icon = ICON.terminal, color = nil } -- zsh, bash, fish, anything else

   local TAB_NAME_MAX = 14 -- longer project names become 13 chars + "…"

   -- Adaptive tab widths (see format-tab-title): the right status always wins.
   local BAR_SAFETY_MARGIN = 2 -- cells kept free between the last tab and the status
   local TAB_MIN_NAME = 5 -- a shortened name keeps at least this many cells (incl. "…")

   -- Left status: current directory + git branch
   local PATH_MAX = 30 -- longer paths become "~/…/<parent>/<dir>"
   local GIT_CACHE_SECONDS = 10 -- how long a directory's branch is cached
   local LEFT_GAP = '   ' -- between the left status and the first tab
   local BRANCH_GAP = '   ' -- between the path and the branch

   -- ── Bar layout ────────────────────────────────────────────────────────────
   options.enable_tab_bar = true
   options.hide_tab_bar_if_only_one_tab = false
   -- Retro bar: drawn with the terminal font, so it scales with font_size
   -- (config/fonts.lua). The fancy bar adds ✕ buttons and crowds the status.
   options.use_fancy_tab_bar = false
   options.tab_bar_at_bottom = true
   options.show_new_tab_button_in_tab_bar = false
   options.show_tab_index_in_tab_bar = false -- the index is part of our own title
   options.status_update_interval = 2000
   options.tab_max_width = 30 -- room for "  N <icon> <14-char name> ●  "; overrides config/appearance.lua

   -- Font: JetBrainsMono Nerd Font first, then icon fonts for logos Nerd Fonts
   -- lacks. Per glyph, the first font that has it wins, so the icon fonts can
   -- never replace a Nerd Font glyph; the codepoints used from them (BI U+F914,
   -- SI U+ECB1) were checked to be absent from JetBrainsMono Nerd Font.
   -- Overrides the font from config/fonts.lua (size still comes from there).
   --   Vazir Code:      ~/Library/Fonts/Vazir-Code.ttf     (vazir-code-font v1.1.2) — monospaced
   --                    Persian/Arabic; has no PUA/icon codepoints, so it can't shadow the logos
   --   bootstrap-icons: ~/Library/Fonts/bootstrap-icons.ttf (Bootstrap Icons 1.13.2)
   --   Simple Icons:    ~/Library/Fonts/SimpleIcons.ttf    (simple-icons-font 16.40.0)
   options.font = wezterm.font_with_fallback({
      { family = 'JetBrainsMono Nerd Font', weight = 'Medium' },
      -- Persian fallback (only Regular exists; WezTerm uses it for all weights).
      -- Vazir Code is drawn for a 0.5 em cell, JetBrainsMono's cell is 0.6 em:
      -- scale 1.2 makes joined letters reach the cell edge instead of leaving gaps.
      { family = 'Vazir Code', scale = 1.2 },
      'bootstrap-icons',
      'Simple Icons',
   })

   -- Replaces the window_frame from config/appearance.lua
   options.window_frame = {
      font = options.font, -- same font + icon fallbacks as the terminal
      font_size = 16, -- bar size (terminal font_size is in config/fonts.lua)
      active_titlebar_bg = C.bg,
      inactive_titlebar_bg = C.bg,
      -- no visible edge between terminal and bar
      border_left_width = 0,
      border_right_width = 0,
      border_top_height = 0,
      border_bottom_height = 0,
   }

   -- Every part of the bar uses exactly `bg`: no borders, no separators
   options.colors = options.colors or {}
   options.colors.tab_bar = {
      background = C.bar,
      inactive_tab_edge = C.bar, -- hides the fancy bar's tab edges
      active_tab = { bg_color = C.bar, fg_color = C.blue, intensity = 'Bold' },
      inactive_tab = { bg_color = C.bar, fg_color = C.dim },
      inactive_tab_hover = { bg_color = C.bar, fg_color = C.val },
      new_tab = { bg_color = C.bar, fg_color = C.bar },
      new_tab_hover = { bg_color = C.bar, fg_color = C.bar },
   }

   -- ── Tabs: "<index> <app icon> <project> ●" ────────────────────────────────
   local function basename(path)
      return (path or ''):gsub('[/\\]+$', ''):match('([^/\\]+)$') or ''
   end

   -- Pane cwd: a Url object in recent WezTerm, a "file://host/path" string in older ones.
   local function cwd_basename(pane)
      local cwd = pane.current_working_dir
      if not cwd then return '' end
      if type(cwd) == 'userdata' or type(cwd) == 'table' then
         return basename(cwd.file_path)
      end
      return basename(tostring(cwd):gsub('^file://[^/]*', ''))
   end

   -- Which app is running in the tab → { icon, color }
   local function tab_app(proc)
      proc = proc:lower()
      for _, app in ipairs(APPS) do
         for _, pattern in ipairs(app.match) do
            if proc:match(pattern) then return app end
         end
      end
      return DEFAULT_APP
   end

   -- Project name = cwd basename; falls back to the process name, then "zsh".
   local function tab_name(tab, proc)
      -- A name set via SUPER+0 wins
      if tab.tab_title and tab.tab_title ~= '' then return tab.tab_title end
      local name = cwd_basename(tab.active_pane)
      if name == '' then name = proc end
      if name == '' then name = 'zsh' end
      return name
   end

   local function shorten(name)
      local len = utf8.len(name) or #name
      if len > TAB_NAME_MAX then
         local cut = utf8.offset(name, TAB_NAME_MAX) or TAB_NAME_MAX
         return name:sub(1, cut - 1) .. '…'
      end
      return name
   end

   -- ── Attention: tabs whose pane rang the bell while you were elsewhere ─────
   -- e.g. a long-running CLI finishing a task.
   -- Keyed by tab_id; cleared as soon as the tab becomes active.
   local attention = {}

   -- ── Agent notifications ───────────────────────────────────────────────────
   -- Any agent session (Claude, Codex, Grok, Cursor, Antigravity, …) gets a
   -- macOS notification with its own name + logo when it finishes or needs you,
   -- unless you're already looking at its tab. Two sources, no per-session setup:
   --   • the agent's hook (scripts/agent-notify.sh) sets the user var
   --     "agent_notify" = "<event>\31<agent>\31<project>\31<message>\31<nonce>"
   --     → exact event + a preview of the answer
   --   • a terminal bell from a pane running a known agent → generic "ready"
   -- Shown by notifier/apps/<agent>.app (built by notifier/build.sh), since
   -- WezTerm's own toast_notification needs a code-signed WezTerm.
   local agents = require('utils.agents') -- agent list + detection (shared)
   local pane_agent = agents.pane_agent
   local NOTIFIER_DIR = wezterm.config_dir .. '/notifier/apps/'
   local WEZTERM_BIN = wezterm.executable_dir .. '/wezterm'

   local function notify(window, pane, tab, event, agent, project, message)
      agents.set_state(pane:pane_id(), event) -- for the agent switcher
      local active = window:active_tab()
      local in_active_tab = active and active:tab_id() == tab:tab_id()
      if not in_active_tab then attention[tab:tab_id()] = true end
      if in_active_tab and window:is_focused() then return end -- you're looking at it

      local index = '?'
      for _, info in ipairs(window:mux_window():tabs_with_info()) do
         if info.tab:tab_id() == tab:tab_id() then index = tostring(info.index + 1) end
      end
      if project == '' then
         local cwd = pane:get_current_working_dir()
         project = cwd and basename(cwd.file_path or tostring(cwd)) or ''
      end
      if project == '' then project = 'session' end

      -- Minimal: the app name and logo say which agent; title = project,
      -- subtitle = state and where the session is (tab, workspace).
      local status, sound
      if event == 'input' then
         status, sound = 'Needs input', 'Ping'
         if message == '' then message = 'Waiting for you to respond' end
      else
         status, sound = 'Done', 'Glass'
         if message == '' then message = 'Ready for your next prompt' end
      end
      local where = status .. ' · Tab ' .. index
      local ws = window:mux_window():get_workspace()
      if ws and ws ~= '' and ws ~= 'default' then where = where .. ' · ' .. ws end

      local app = NOTIFIER_DIR .. (agent or 'terminal') .. '.app/Contents/MacOS/AgentNotify'
      local f = io.open(app, 'r')
      if f then f:close() else app = NOTIFIER_DIR .. 'terminal.app/Contents/MacOS/AgentNotify' end
      wezterm.background_child_process({
         app, '--title', project, '--subtitle', where, '--body', message,
         '--sound', sound, '--thread', project,
         '--pane', tostring(pane:pane_id()), '--wezterm', WEZTERM_BIN,
      })
   end

   -- Agents with a hook also ring the bell: a hook event within a few seconds
   -- wins, so each finish gives exactly one notification.
   local pending_bell, last_hook, last_event = {}, {}, {}

   wezterm.on('bell', function(window, pane)
      local ok, tab = pcall(function() return pane:tab() end)
      if not ok or not tab then return end
      local id = pane:pane_id()
      local agent = pane_agent(pane)
      if not agent then
         -- not an agent: just mark the tab, as before
         local active = window:active_tab()
         if not (active and active:tab_id() == tab:tab_id()) then attention[tab:tab_id()] = true end
         return
      end
      if last_hook[id] and os.time() - last_hook[id] < 5 then return end
      local token = {}
      pending_bell[id] = token
      wezterm.time.call_after(1.5, function()
         if pending_bell[id] ~= token then return end
         pending_bell[id] = nil
         notify(window, pane, tab, 'done', agent, '', '')
      end)
   end)

   wezterm.on('user-var-changed', function(window, pane, name, value)
      if name ~= 'agent_notify' then return end
      local event, agent, project, message = value:match('^(.-)\31(.-)\31(.-)\31(.-)\31')
      if not event then return end
      local ok, tab = pcall(function() return pane:tab() end)
      if not ok or not tab then return end
      local id = pane:pane_id()
      -- Grok's host also runs Claude/Cursor-style hooks: drop a repeat of the
      -- same event from the same pane within a few seconds
      local now = os.time()
      local dup = last_hook[id] and now - last_hook[id] < 3 and last_event[id] == event
      pending_bell[id], last_hook[id], last_event[id] = nil, now, event
      if dup then return end
      -- Trust the process actually running in the pane over the hook's label
      agent = pane_agent(pane) or (agent ~= '' and agent or nil)
      notify(window, pane, tab, event, agent, project, message)
   end)

   local agents_mod = require('utils.agents')
   local tab_agent_cache = {} -- tab_id -> { key, at, id }

   -- Everything needed to draw one tab
   local function tab_info(tab, hover)
      local proc = basename(tab.active_pane.foreground_process_name)
      local app = tab_app(proc)
      -- cursor-agent and grok both run as "agent-host", and an agent may sit in
      -- a split that isn't focused: then ask the tab's panes which agent runs
      -- (cached per tab: tabs are redrawn many times a second, process lookups are slow)
      if app == DEFAULT_APP or proc:lower():match('^agent%-host') then
         local key = tab.tab_id .. ':' .. tab.active_pane.pane_id .. ':' .. proc
         local cached = tab_agent_cache[tab.tab_id]
         if not cached or cached.key ~= key or os.time() - cached.at >= 10 then
            local found = false
            local mux_tab = wezterm.mux.get_tab(tab.tab_id)
            local panes = mux_tab and mux_tab:panes_with_info() or {}
            -- Inspect only what can hold an agent: an "agent-host" focused pane,
            -- or the other panes of a split tab (a lone shell tab costs nothing)
            for _, info in ipairs(panes) do
               if info.is_active == (app ~= DEFAULT_APP) then
                  found = agents_mod.pane_agent(info.pane)
                  if found then break end
               end
            end
            cached = { key = key, at = os.time(), id = found }
            tab_agent_cache[tab.tab_id] = cached
         end
         if cached.id then app = tab_app(cached.id) end
      end
      local needs = not tab.is_active and attention[tab.tab_id] == true

      local fg = C.dim
      if tab.is_active then
         fg = C.blue
      elseif needs then
         fg = C.peach -- attention color survives every compact form below
      elseif hover then
         fg = C.val
      end

      local mark = nil
      if tab.is_active then
         mark = ICON.active
      elseif needs then
         mark = ICON.attention
      end

      return {
         index = tostring(tab.tab_index + 1),
         icon = app.icon,
         icon_color = app.color or fg,
         fg = fg,
         bold = tab.is_active,
         name = shorten(tab_name(tab, proc)),
         mark = mark,
      }
   end

   -- Layouts, from roomiest to tightest:
   --   full   "  <index> <icon> <name>[ mark]  "
   --   short  same, with the name passed in already shortened
   --   noname "  <index> <icon>  "
   --   tight  " <index><icon> "
   -- Returns { {color, text}, ... } and its width in cells.
   local function tab_pieces(t, layout, name)
      local p
      if layout == 'tight' then
         p = { { t.fg, ' ' .. t.index }, { t.icon_color, t.icon }, { t.fg, ' ' } }
      elseif layout == 'noname' then
         p = { { t.fg, '  ' .. t.index .. ' ' }, { t.icon_color, t.icon }, { t.fg, '  ' } }
      else
         p = { { t.fg, '  ' .. t.index .. ' ' }, { t.icon_color, t.icon .. ' ' }, { t.fg, name or t.name } }
         if t.mark then table.insert(p, { t.fg, ' ' .. t.mark }) end
         table.insert(p, { t.fg, '  ' })
      end
      local w = 0
      for _, piece in ipairs(p) do w = w + wezterm.column_width(piece[2]) end
      return p, w
   end

   -- Best layout that fits in `budget` cells (falls through to 'tight').
   local function fit_tab(t, budget)
      local p, w = tab_pieces(t, 'full')
      if w <= budget then return p end

      -- shorten the name, keeping at least TAB_MIN_NAME cells (incl. "…")
      local room = budget - (w - wezterm.column_width(t.name))
      if room >= TAB_MIN_NAME then
         return (tab_pieces(t, 'short', wezterm.truncate_right(t.name, room - 1) .. '…'))
      end

      p, w = tab_pieces(t, 'noname')
      if w <= budget then return p end
      return (tab_pieces(t, 'tight'))
   end

   -- Per-window measurements written by update-status (see below).
   -- Keyed by the mux window id, which is what format-tab-title sees as tab.window_id.
   local function bar_layout(mux_window_id)
      local cols = wezterm.GLOBAL['bar_cols_' .. mux_window_id]
      local status = wezterm.GLOBAL['bar_status_' .. mux_window_id]
      if cols and status then return cols, status end
      return nil
   end

   -- Width of every layout of one tab
   local function tab_entry(tab)
      local t = tab_info(tab, false)
      local _, full = tab_pieces(t, 'full')
      local _, noname = tab_pieces(t, 'noname')
      local _, tight = tab_pieces(t, 'tight')
      local name_w = wezterm.column_width(t.name)
      return { full = full, noname = noname, tight = tight, name_w = name_w, base = full - name_w }
   end

   -- Put entry `e` in the best layout that fits `budget` (used when the active tab must shrink)
   local function fit_entry(e, budget)
      if e.full <= budget then
         e.layout, e.w = 'full', e.full
      elseif budget - e.base >= TAB_MIN_NAME then
         e.layout, e.k, e.w = 'short', budget - e.base, budget
      elseif e.noname <= budget then
         e.layout, e.w = 'noname', e.noname
      else
         e.layout, e.w = 'tight', e.tight
      end
   end

   -- Plan the width of EVERY tab so that together they use the available space:
   --   1. inactive tabs start at their tightest form; the active tab gets its full
   --      title (it only shrinks if even that doesn't leave room for the others),
   --   2. leftover space upgrades inactive tabs to icon-only "  N <icon>  ",
   --   3. then to a name of at least TAB_MIN_NAME cells ("api", "webs…"),
   --   4. then the rest is handed out one cell at a time, round-robin, to the
   --      shortened names until they're complete or the space runs out.
   -- Upgrades go left to right, so when space is short the first tabs win.
   local function plan_tabs(tabs, available)
      local plan, active, inactive = {}, nil, {}
      for _, tb in ipairs(tabs) do
         local e = tab_entry(tb)
         plan[tb.tab_id] = e
         if tb.is_active then active = e else table.insert(inactive, e) end
      end

      local left = available
      for _, e in ipairs(inactive) do
         e.layout, e.w = 'tight', e.tight
         left = left - e.tight
      end
      if active then
         fit_entry(active, math.max(left, 0))
         left = left - active.w
      end

      for _, e in ipairs(inactive) do -- step 2: icon-only
         local d = e.noname - e.w
         if d <= left then e.layout, e.w, left = 'noname', e.noname, left - d end
      end
      for _, e in ipairs(inactive) do -- step 3: minimum name
         if e.layout == 'noname' then
            if e.name_w <= TAB_MIN_NAME then
               local d = e.full - e.w
               if d <= left then e.layout, e.w, left = 'full', e.full, left - d end
            else
               local d = e.base + TAB_MIN_NAME - e.w
               if d <= left then
                  e.layout, e.k, e.w, left = 'short', TAB_MIN_NAME, e.base + TAB_MIN_NAME, left - d
               end
            end
         end
      end
      local progressed = true -- step 4: share out the rest
      while progressed and left > 0 do
         progressed = false
         for _, e in ipairs(inactive) do
            if e.layout == 'short' and left > 0 then
               e.k, e.w, left = e.k + 1, e.w + 1, left - 1
               if e.k >= e.name_w then
                  left = left - (e.full - e.w)
                  e.layout, e.w = 'full', e.full
               end
               progressed = true
            end
         end
      end
      return plan, available - left
   end

   -- How much room the tabs want, for update-status to size the left status:
   --   comfortable = active full + every inactive tab with at least a minimal name
   --   icon_only   = active full + every inactive tab as "  N <icon>  "
   local function tabs_need(tabs)
      local comfortable, icon_only = 0, 0
      for _, tb in ipairs(tabs) do
         local e = tab_entry(tb)
         if tb.is_active then
            comfortable, icon_only = comfortable + e.full, icon_only + e.full
         else
            comfortable = comfortable + math.min(e.full, e.base + TAB_MIN_NAME)
            icon_only = icon_only + e.noname
         end
      end
      return comfortable, icon_only
   end

   local function pieces_for(t, e)
      if e.layout == 'short' then
         return tab_pieces(t, 'short', wezterm.truncate_right(t.name, e.k - 1) .. '…')
      end
      return tab_pieces(t, e.layout)
   end

   wezterm.on('format-tab-title', function(tab, tabs, _panes, _cfg, hover, max_width)
      if tab.is_active then attention[tab.tab_id] = nil end -- switched to it: clear

      local t = tab_info(tab, hover)
      local pieces = nil

      local cols, status = bar_layout(tab.window_id)
      if cols then
         local plan = plan_tabs(tabs, cols - status - BAR_SAFETY_MARGIN)
         local e = plan[tab.tab_id]
         if e then
            local p, w = pieces_for(t, e)
            if w <= max_width then pieces = p end
         end
      end
      -- before the first status update (no measurements), or if WezTerm itself
      -- clamps harder than planned: best fit for max_width
      pieces = pieces or fit_tab(t, max_width)

      local items = {
         { Background = { Color = C.bar } },
         { Attribute = { Intensity = t.bold and 'Bold' or 'Normal' } },
      }
      for _, piece in ipairs(pieces) do
         table.insert(items, { Foreground = { Color = piece[1] } })
         table.insert(items, { Text = piece[2] })
      end
      return items
   end)

   -- ── System stats (macOS) ──────────────────────────────────────────────────
   -- Absolute paths: WezTerm launched from Finder/Dock has a minimal $PATH.

   -- Run a command; return stdout, or nil if it fails for any reason.
   local function run(args)
      local ok, success, stdout = pcall(wezterm.run_child_process, args)
      if ok and success and stdout then
         return stdout
      end
      return nil
   end

   -- Seconds as a float (ms precision) so rate math is accurate.
   local function now()
      local ok, t = pcall(function()
         return tonumber(wezterm.time.now():format('%s%.3f'))
      end)
      return (ok and t) or os.time()
   end

   -- Static hardware facts: queried once per config load, never per update.
   local HW = {
      ncpu = tonumber(run({ '/usr/sbin/sysctl', '-n', 'hw.ncpu' }) or ''),
      memsize = tonumber(run({ '/usr/sbin/sysctl', '-n', 'hw.memsize' }) or ''),
      pagesize = tonumber(run({ '/usr/sbin/sysctl', '-n', 'hw.pagesize' }) or ''),
   }

   -- CPU %: sum of every process' %cpu divided by the number of cores.
   local function cpu_percent()
      if not HW.ncpu or HW.ncpu == 0 then return nil end
      local out = run({ '/bin/ps', '-A', '-o', '%cpu' })
      if not out then return nil end
      local sum = 0
      for v in out:gmatch('[%d%.]+') do -- the "%CPU" header has no digits
         sum = sum + (tonumber(v) or 0)
      end
      return math.min(sum / HW.ncpu, 100)
   end

   -- Memory %: (active + wired + compressed) pages × page size / total RAM.
   local function mem_percent()
      if not HW.memsize or not HW.pagesize then return nil end
      local out = run({ '/usr/bin/vm_stat' })
      if not out then return nil end
      local active = tonumber(out:match('Pages active:%s+(%d+)'))
      local wired = tonumber(out:match('Pages wired down:%s+(%d+)'))
      local compressed = tonumber(out:match('Pages occupied by compressor:%s+(%d+)'))
      if not (active and wired and compressed) then return nil end
      return (active + wired + compressed) * HW.pagesize / HW.memsize * 100
   end

   -- GPU %: "Device Utilization %"=NN from the IOAccelerator entries (no sudo).
   -- Takes the highest value if there is more than one accelerator.
   local function gpu_percent()
      local out = run({ '/usr/sbin/ioreg', '-r', '-d', '1', '-w', '0', '-c', 'IOAccelerator' })
      if not out then return nil end
      local best
      for v in out:gmatch('"Device Utilization %%"%s*=%s*(%d+)') do
         local n = tonumber(v)
         if n and (not best or n > best) then best = n end
      end
      return best
   end

   -- Network: byte counters of the interface that carries the default route.
   local function net_counters()
      local route = run({ '/sbin/route', '-n', 'get', 'default' })
      local iface = route and route:match('interface:%s*(%S+)')
      if not iface then return nil end
      local out = run({ '/usr/sbin/netstat', '-ibn', '-I', iface })
      if not out then return nil end
      for line in out:gmatch('[^\n]+') do
         if line:find('<Link#', 1, true) then
            -- Count from the end: "... Ibytes Opkts Oerrs Obytes Coll".
            -- (VPN/utun rows have no Address column, so counting from the
            -- start would pick the wrong fields.)
            local f = {}
            for w in line:gmatch('%S+') do f[#f + 1] = w end
            local rx, tx = tonumber(f[#f - 4]), tonumber(f[#f - 1])
            if rx and tx then return iface, rx, tx end
         end
      end
      return nil
   end

   -- 164K / 1.2M (bytes per second)
   local function fmt_rate(bps)
      if bps >= 1024 * 1024 then
         return string.format('%.1fM', bps / (1024 * 1024))
      end
      return string.format('%dK', math.floor(bps / 1024 + 0.5))
   end

   -- Shared cache: update-status fires once per window, so several windows can
   -- ask within milliseconds of each other. Only the first one in each
   -- MIN_AGE window samples; the rest reuse the result. This also guarantees
   -- the network delta is taken over a real time span (no ÷0, no bogus spikes).
   local MIN_AGE = 1.0 -- seconds
   local cache = { at = -math.huge, cpu = nil, mem = nil, gpu = nil, down = nil, up = nil }
   local net_prev = nil -- { iface, rx, tx, t }

   local function refresh_stats()
      local t = now()
      if t - cache.at < MIN_AGE then return cache end
      cache.at = t

      cache.cpu = cpu_percent()
      cache.mem = mem_percent()
      cache.gpu = gpu_percent()

      local iface, rx, tx = net_counters()
      cache.down, cache.up = nil, nil
      if iface then
         local p = net_prev
         -- Need a previous sample on the same interface, a positive time span,
         -- and counters that didn't reset; otherwise just store a new baseline.
         if p and p.iface == iface and t > p.t and rx >= p.rx and tx >= p.tx then
            local dt = t - p.t
            cache.down = (rx - p.rx) / dt
            cache.up = (tx - p.tx) / dt
         end
         net_prev = { iface = iface, rx = rx, tx = tx, t = t }
      else
         net_prev = nil
      end
      return cache
   end

   -- Battery: percent and whether it's on power. On AC macOS reports
   -- "Charging", "Full" or "Unknown" (e.g. charge held at 80%).
   local function battery()
      local ok, info = pcall(wezterm.battery_info)
      if ok and info and info[1] then
         local state = info[1].state
         return info[1].state_of_charge * 100, state ~= 'Discharging' and state ~= 'Empty'
      end
      return nil
   end

   local function battery_icon(pct, on_power)
      local idx = math.max(0, math.min(10, math.floor(pct / 10)))
      return (on_power and BAT_CHARGING or BAT)[idx]
   end

   -- ── Left status helpers: current directory + git branch ───────────────────
   local HOME = wezterm.home_dir

   -- Visible width of formatted items (plain text only; codes take no space)
   local function plain_width(list)
      local w = 0
      for _, it in ipairs(list) do
         if it.Text then w = w + wezterm.column_width(it.Text) end
      end
      return w
   end

   -- Absolute path of the pane's cwd. Newer WezTerm returns a Url object,
   -- older versions a "file://host/path" string (percent-encoded).
   local function cwd_path(pane)
      local ok, cwd = pcall(function() return pane:get_current_working_dir() end)
      if not ok or not cwd then return nil end
      local path
      if type(cwd) == 'userdata' or type(cwd) == 'table' then
         path = cwd.file_path
      else
         path = tostring(cwd):gsub('^file://[^/]*', '')
         path = path:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)
      end
      if not path or path == '' then return nil end
      if #path > 1 then path = path:gsub('/+$', '') end
      return path
   end

   -- Display forms, longest first: { full-or-"~/…/a/b", "~/…/a/b", "<last dir>" }
   local function path_forms(path)
      local display = path
      if path == HOME then
         display = '~'
      elseif path:sub(1, #HOME + 1) == HOME .. '/' then
         display = '~' .. path:sub(#HOME + 1)
      end

      local prefix = display:sub(1, 1) == '~' and '~' or ''
      local parts = {}
      for part in display:gmatch('[^/]+') do table.insert(parts, part) end
      if prefix == '~' then table.remove(parts, 1) end -- the "~" itself

      local last1 = parts[#parts] or (prefix == '~' and '~' or '/')
      local last2 = display
      if #parts > 2 then
         last2 = prefix .. '/…/' .. parts[#parts - 1] .. '/' .. parts[#parts]
      end
      local first = wezterm.column_width(display) <= PATH_MAX and display or last2

      local forms, seen = {}, {}
      for _, f in ipairs({ first, last2, last1 }) do
         if not seen[f] then
            seen[f] = true
            table.insert(forms, f)
         end
      end
      return forms
   end

   -- git branch of a directory, cached per directory for GIT_CACHE_SECONDS.
   -- nil outside git repos (or on a detached HEAD).
   local GIT = '/usr/bin/git'
   for _, candidate in ipairs({ '/opt/homebrew/bin/git', '/usr/local/bin/git' }) do
      local f = io.open(candidate, 'r')
      if f then
         f:close()
         GIT = candidate
         break
      end
   end
   local branch_cache = {} -- dir -> { branch = string|false, at = seconds }
   local function git_branch(dir)
      local t = now()
      local hit = branch_cache[dir]
      if hit and t - hit.at < GIT_CACHE_SECONDS then return hit.branch or nil end
      local out = run({ GIT, '-C', dir, 'branch', '--show-current' })
      local branch = out and out:gsub('%s+$', '') or ''
      branch_cache[dir] = { branch = branch ~= '' and branch or false, at = t }
      return branch ~= '' and branch or nil
   end

   -- " [leader] <folder> path   <branch> name" + LEFT_GAP; returns items, width
   local function left_items(leader_on, path, branch)
      local items = { { Background = { Color = C.bar } }, { Text = ' ' } }
      if leader_on then
         table.insert(items, { Foreground = { Color = C.peach } })
         table.insert(items, { Text = ICON.leader .. ' ' })
      end
      if path then
         table.insert(items, { Foreground = { Color = C.blue } })
         table.insert(items, { Text = ICON.folder .. ' ' })
         table.insert(items, { Foreground = { Color = C.val } })
         table.insert(items, { Text = path })
         if branch then
            table.insert(items, { Text = BRANCH_GAP })
            table.insert(items, { Foreground = { Color = C.mauve } })
            table.insert(items, { Text = ICON.branch .. ' ' .. branch })
         end
         table.insert(items, { Text = LEFT_GAP })
      end
      return items, plain_width(items)
   end

   -- The window's tabs in the same shape format-tab-title receives, so the
   -- tab-width math can run from update-status too.
   local function mux_tabs(window)
      local ok, list = pcall(function()
         local out = {}
         for _, info in ipairs(window:mux_window():tabs_with_info()) do
            local pane = info.tab:active_pane()
            table.insert(out, {
               tab_id = info.tab:tab_id(),
               tab_index = info.index,
               is_active = info.is_active,
               tab_title = info.tab:get_title(),
               active_pane = {
                  pane_id = pane:pane_id(),
                  foreground_process_name = pane:get_foreground_process_name() or '',
                  current_working_dir = pane:get_current_working_dir(),
               },
            })
         end
         return out
      end)
      return ok and list or nil
   end

   -- ── Right status ──────────────────────────────────────────────────────────
   wezterm.on('update-status', function(window, pane)
      local s = refresh_stats()
      local items = { { Background = { Color = C.bar } } }

      -- Append "<label> <value>"; label in its own color, value in `val`/red.
      local function seg(label, label_color, value, warn)
         if #items > 1 then table.insert(items, { Text = GAP }) end
         table.insert(items, { Foreground = { Color = label_color } })
         table.insert(items, { Text = label .. ' ' })
         table.insert(items, { Foreground = { Color = warn and C.red or C.val } })
         table.insert(items, { Text = value })
      end

      -- Hidden segments are simply skipped; seg() only adds GAP between
      -- segments that are actually shown, so nothing leaves an empty gap.
      -- cpu and mem always show (if the command works)
      if s.cpu then
         seg(ICON.cpu, C.blue, string.format('%d%%', math.floor(s.cpu + 0.5)), s.cpu > WARN.cpu)
      end
      if s.mem then
         seg(ICON.mem, C.mauve, string.format('%d%%', math.floor(s.mem + 0.5)), s.mem > WARN.mem)
      end
      -- gpu: hidden when idle (0–2%)
      if s.gpu and s.gpu > HIDE.gpu_at_or_below then
         seg(ICON.gpu, C.teal, string.format('%d%%', s.gpu), s.gpu > WARN.gpu)
      end
      -- network: hidden when both directions are below 10K/s
      if s.down and s.up and (s.down >= HIDE.net_below or s.up >= HIDE.net_below) then
         seg(ICON.down, C.green, fmt_rate(s.down))
         table.insert(items, { Text = NET_GAP })
         table.insert(items, { Foreground = { Color = C.peach } })
         table.insert(items, { Text = ICON.up .. ' ' })
         table.insert(items, { Foreground = { Color = C.val } })
         table.insert(items, { Text = fmt_rate(s.up) })
      end
      -- battery: always shown (charging icon when on power)
      local bat, on_power = battery()
      if bat then
         seg(battery_icon(bat, on_power), C.yellow, string.format('%d%%', math.floor(bat + 0.5)), bat < WARN.bat)
      end

      -- Date (pink) + time (fg, bold): always shown
      if #items > 1 then table.insert(items, { Text = GAP }) end
      table.insert(items, { Foreground = { Color = C.pink } })
      table.insert(items, { Text = ICON.calendar .. ' ' .. wezterm.strftime('%a %-d %b') .. '  ' })
      table.insert(items, { Foreground = { Color = C.fg } })
      table.insert(items, { Text = ICON.clock .. ' ' })
      table.insert(items, { Attribute = { Intensity = 'Bold' } })
      table.insert(items, { Text = wezterm.strftime('%H:%M') .. ' ' })

      local right_w = plain_width(items)
      local leader_on = options.leader ~= nil and window:leader_is_active()

      -- Left status: pick the richest form that still leaves the tabs enough
      -- room. Order of sacrifice: full path → "~/…/a/b" → last dir → drop branch;
      -- only after that do tab names shrink (see plan_tabs).
      local dir = cwd_path(pane)
      local branch = dir and git_branch(dir) or nil
      local candidates = {}
      if dir then
         local forms = path_forms(dir)
         for _, p in ipairs(forms) do table.insert(candidates, { path = p, branch = branch }) end
         if branch then table.insert(candidates, { path = forms[#forms], branch = nil }) end
      else
         candidates = { {} } -- no cwd known: just the leader slot
      end

      local ok, mux_id = pcall(function() return window:mux_window():window_id() end)
      local ok2, cols = pcall(function() return window:active_tab():get_size().cols end)
      local chosen = nil
      if ok and ok2 and mux_id and cols and #candidates > 1 then
         local tabs = mux_tabs(window)
         if tabs then
            local comfortable, icon_only = tabs_need(tabs)
            local room = cols - right_w - BAR_SAFETY_MARGIN
            for _, need in ipairs({ comfortable, icon_only }) do
               for _, c in ipairs(candidates) do
                  local _, w = left_items(leader_on, c.path, c.branch)
                  if room - w >= need then
                     chosen = c
                     break
                  end
               end
               if chosen then break end
            end
         end
      end
      chosen = chosen or candidates[#candidates > 1 and #candidates or 1]
      if not (ok and ok2 and mux_id and cols) then chosen = candidates[1] end
      local left, left_w = left_items(leader_on, chosen.path, chosen.branch)

      -- Store measurements so format-tab-title can size tabs around both statuses
      if ok and ok2 and mux_id and cols then
         wezterm.GLOBAL['bar_cols_' .. mux_id] = cols
         wezterm.GLOBAL['bar_status_' .. mux_id] = right_w + left_w
      end

      window:set_left_status(wezterm.format(left))
      window:set_right_status(wezterm.format(items))
   end)
end
-- ═══════════════════════════ END BOTTOM BAR ═════════════════════════════════

return options
