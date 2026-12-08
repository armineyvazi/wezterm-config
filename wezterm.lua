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
      bat_charging_above = 80, -- %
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
      antigravity = u(0xF14DE), -- NF  md-rocket_launch   (substitute: no logo exists)
      robot       = u(0xF06A9), -- NF  md-robot
      neovim      = u(0xE6AE),  -- NF  custom-neovim
      git         = u(0xE702),  -- NF  dev-git
      node        = u(0xE718),  -- NF  dev-nodejs_small
      bun         = u(0xE76F),  -- NF  dev-bun
      python      = u(0xE73C),  -- NF  dev-python
      server      = u(0xF048B), -- NF  md-server
      terminal    = u(0xF489),  -- NF  oct-terminal
      cpu         = u(0xF061A), -- NF  md-chip
      mem         = u(0xF035B), -- NF  md-memory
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
      { match = { '^antigravity$' },                icon = ICON.antigravity, color = C.mauve },
      { match = { '^agent%-host' },                 icon = ICON.robot,       color = C.val },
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
   local BAR_SAFETY_MARGIN = 4 -- cells kept free between the last tab and the status
   local TAB_MIN_NAME = 4 -- a shortened name keeps at least this many cells (incl. "…")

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
   --   bootstrap-icons: ~/Library/Fonts/bootstrap-icons.ttf (Bootstrap Icons 1.13.2)
   --   Simple Icons:    ~/Library/Fonts/SimpleIcons.ttf    (simple-icons-font 16.40.0)
   options.font = wezterm.font_with_fallback({
      { family = 'JetBrainsMono Nerd Font', weight = 'Medium' },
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

   wezterm.on('bell', function(window, pane)
      local ok, tab = pcall(function() return pane:tab() end)
      if not ok or not tab then return end
      local active = window:active_tab()
      if active and active:tab_id() == tab:tab_id() then return end
      attention[tab:tab_id()] = true
   end)

   -- Everything needed to draw one tab (pure: no side effects)
   local function tab_info(tab, hover)
      local proc = basename(tab.active_pane.foreground_process_name)
      local app = tab_app(proc)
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

   -- Budget calculation:
   --   available = bar width − status width (right + left) − BAR_SAFETY_MARGIN
   --   the active tab takes its full width first,
   --   each inactive tab gets floor((available − active) / number of inactive tabs).
   -- Exception: if the inactive tabs can't fit even in their tightest form next
   -- to a full active tab, the active tab shrinks too (the status always wins).
   -- Returns budget for the active tab, budget for each inactive tab.
   local function tab_budgets(tabs, cols, status)
      local available = cols - status - BAR_SAFETY_MARGIN
      local active_t, inactive_min, n_inactive = nil, 0, 0
      for _, other in ipairs(tabs) do
         local t = tab_info(other, false)
         if other.is_active then
            active_t = t
         else
            local _, w = tab_pieces(t, 'tight')
            inactive_min = inactive_min + w
            n_inactive = n_inactive + 1
         end
      end
      if not active_t or n_inactive == 0 then return available, available end

      local _, active_full = tab_pieces(active_t, 'full')
      local active_budget = math.max(available - inactive_min, active_full)
      if available - active_full < inactive_min then
         active_budget = available - inactive_min -- very narrow: active shrinks too
      end
      local active_used = 0
      for _, piece in ipairs(fit_tab(active_t, active_budget)) do
         active_used = active_used + wezterm.column_width(piece[2])
      end
      return active_budget, math.floor((available - active_used) / n_inactive)
   end

   wezterm.on('format-tab-title', function(tab, tabs, _panes, _cfg, hover, max_width)
      if tab.is_active then attention[tab.tab_id] = nil end -- switched to it: clear

      local t = tab_info(tab, hover)
      local budget = max_width

      local cols, status = bar_layout(tab.window_id)
      if cols and #tabs > 1 then
         local active_budget, inactive_budget = tab_budgets(tabs, cols, status)
         budget = math.min(budget, tab.is_active and active_budget or inactive_budget)
      end
      -- (before the first status update there are no measurements: budget = max_width)

      local items = {
         { Background = { Color = C.bar } },
         { Attribute = { Intensity = t.bold and 'Bold' or 'Normal' } },
      }
      for _, piece in ipairs(fit_tab(t, budget)) do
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

   -- Battery: percent and whether it's on power ("Charging" or "Full").
   local function battery()
      local ok, info = pcall(wezterm.battery_info)
      if ok and info and info[1] then
         local state = info[1].state
         return info[1].state_of_charge * 100, state == 'Charging' or state == 'Full'
      end
      return nil
   end

   local function battery_icon(pct, on_power)
      local idx = math.max(0, math.min(10, math.floor(pct / 10)))
      return (on_power and BAT_CHARGING or BAT)[idx]
   end

   -- ── Right status ──────────────────────────────────────────────────────────
   wezterm.on('update-status', function(window, _pane)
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
      -- battery: hidden when on power and above 80%
      local bat, on_power = battery()
      if bat and not (on_power and bat > HIDE.bat_charging_above) then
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

      -- Leader indicator (far left), only if a leader key is configured
      local left = { { Background = { Color = C.bar } }, { Text = ' ' } }
      if options.leader and window:leader_is_active() then
         table.insert(left, { Foreground = { Color = C.peach } })
         table.insert(left, { Text = ICON.leader .. ' ' })
      end

      -- Measure what the status occupies so format-tab-title can size tabs
      -- around it (plain text only; formatting codes take no space).
      local function plain_width(list)
         local w = 0
         for _, it in ipairs(list) do
            if it.Text then w = w + wezterm.column_width(it.Text) end
         end
         return w
      end
      local ok, mux_id = pcall(function() return window:mux_window():window_id() end)
      local ok2, cols = pcall(function() return window:active_tab():get_size().cols end)
      if ok and ok2 and mux_id and cols then
         wezterm.GLOBAL['bar_cols_' .. mux_id] = cols
         wezterm.GLOBAL['bar_status_' .. mux_id] = plain_width(items) + plain_width(left)
      end

      window:set_left_status(wezterm.format(left))
      window:set_right_status(wezterm.format(items))
   end)
end
-- ═══════════════════════════ END BOTTOM BAR ═════════════════════════════════

return options
