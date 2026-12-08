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
-- ║   left : "  1 nvim    2 zsh    3 agent  "                                ║
-- ║   right: "cpu 41%    mem 76%    gpu 23%    ↓ 92K  ↑ 4K    bat 80% …"     ║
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

   -- Tab name aliases: { Lua pattern matched against the process basename, shown name }.
   -- First match wins; add more rows as needed.
   local TAB_ALIASES = {
      { '^%d+%.%d+', 'claude' }, -- this CLI's process is named after its version, e.g. "2.1.339"
      { '^agent%-host', 'agent' }, -- "agent-host-2.0.15-macos-…"
   }
   local TAB_NAME_MAX = 12 -- longer names become 11 chars + "…"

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
   options.tab_max_width = 20 -- overrides the 25 in config/appearance.lua

   -- Replaces the window_frame from config/appearance.lua
   options.window_frame = {
      font = options.font, -- the single font defined in config/fonts.lua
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

   -- ── Tabs: "<index> <program>" ─────────────────────────────────────────────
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

   local function tab_name(tab)
      -- A name set via SUPER+0 wins
      if tab.tab_title and tab.tab_title ~= '' then return tab.tab_title end

      local name = basename(tab.active_pane.foreground_process_name)
      if name == '' then
         name = cwd_basename(tab.active_pane)
         if name == '' then name = 'zsh' end
      else
         for _, alias in ipairs(TAB_ALIASES) do
            if name:match(alias[1]) then
               name = alias[2]
               break
            end
         end
      end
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

   wezterm.on('format-tab-title', function(tab, _tabs, _panes, _cfg, hover, max_width)
      local text = '  ' .. (tab.tab_index + 1) .. ' ' .. shorten(tab_name(tab)) .. '  '
      text = wezterm.truncate_right(text, max_width)

      local fg = C.dim
      if tab.is_active then
         fg = C.blue
      elseif hover then
         fg = C.val
      end

      return {
         { Background = { Color = C.bar } },
         { Foreground = { Color = fg } },
         { Attribute = { Intensity = tab.is_active and 'Bold' or 'Normal' } },
         { Text = text },
      }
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

   local function battery_percent()
      local ok, info = pcall(wezterm.battery_info)
      if ok and info and info[1] then
         return info[1].state_of_charge * 100
      end
      return nil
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

      if s.cpu then
         seg('cpu', C.blue, string.format('%d%%', math.floor(s.cpu + 0.5)), s.cpu > WARN.cpu)
      end
      if s.mem then
         seg('mem', C.mauve, string.format('%d%%', math.floor(s.mem + 0.5)), s.mem > WARN.mem)
      end
      if s.gpu then
         seg('gpu', C.teal, string.format('%d%%', s.gpu), s.gpu > WARN.gpu)
      end
      if s.down and s.up then
         seg('↓', C.green, fmt_rate(s.down))
         table.insert(items, { Text = NET_GAP })
         table.insert(items, { Foreground = { Color = C.peach } })
         table.insert(items, { Text = '↑ ' })
         table.insert(items, { Foreground = { Color = C.val } })
         table.insert(items, { Text = fmt_rate(s.up) })
      end
      local bat = battery_percent()
      if bat then
         seg('bat', C.yellow, string.format('%d%%', math.floor(bat + 0.5)), bat < WARN.bat)
      end

      -- Date (pink) + time (fg, bold)
      if #items > 1 then table.insert(items, { Text = GAP }) end
      table.insert(items, { Foreground = { Color = C.pink } })
      table.insert(items, { Text = wezterm.strftime('%a %-d %b') .. '  ' })
      table.insert(items, { Foreground = { Color = C.fg } })
      table.insert(items, { Attribute = { Intensity = 'Bold' } })
      table.insert(items, { Text = wezterm.strftime('%H:%M') .. ' ' })

      window:set_left_status(wezterm.format({ { Background = { Color = C.bar } }, { Text = ' ' } }))
      window:set_right_status(wezterm.format(items))
   end)
end
-- ═══════════════════════════ END BOTTOM BAR ═════════════════════════════════

return options
