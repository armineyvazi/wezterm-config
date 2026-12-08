local wezterm = require('wezterm')
local umath = require('utils.math')
local Cells = require('utils.cells')
local OptsValidator = require('utils.opts-validator')

---@alias Event.RightStatusOptions { date_format?: string }

---Setup options for the right status bar
local EVENT_OPTS = {}

---@type OptsSchema
EVENT_OPTS.schema = {
   {
      name = 'date_format',
      type = 'string',
      default = '%a %H:%M:%S',
   },
}
EVENT_OPTS.validator = OptsValidator:new(EVENT_OPTS.schema)

local nf = wezterm.nerdfonts
local attr = Cells.attr

local M = {}

local ICON_SEPARATOR = nf.oct_dash
local ICON_DATE = nf.fa_calendar
local ICON_CPU = nf.fa_microchip
local ICON_GPU = nf.md_expansion_card_variant
local ICON_MEM = nf.md_memory
local ICON_NET_UP = nf.md_upload
local ICON_NET_DOWN = nf.md_download

---@type string[]
local discharging_icons = {
   nf.md_battery_10,
   nf.md_battery_20,
   nf.md_battery_30,
   nf.md_battery_40,
   nf.md_battery_50,
   nf.md_battery_60,
   nf.md_battery_70,
   nf.md_battery_80,
   nf.md_battery_90,
   nf.md_battery,
}
---@type string[]
local charging_icons = {
   nf.md_battery_charging_10,
   nf.md_battery_charging_20,
   nf.md_battery_charging_30,
   nf.md_battery_charging_40,
   nf.md_battery_charging_50,
   nf.md_battery_charging_60,
   nf.md_battery_charging_70,
   nf.md_battery_charging_80,
   nf.md_battery_charging_90,
   nf.md_battery_charging,
}

---@type table<string, Cells.SegmentColors>
-- stylua: ignore
local colors = {
   date      = { fg = '#fab387', bg = 'rgba(0, 0, 0, 0.4)' },
   battery   = { fg = '#f9e2af', bg = 'rgba(0, 0, 0, 0.4)' },
   separator = { fg = '#74c7ec', bg = 'rgba(0, 0, 0, 0.4)' },
   cpu       = { fg = '#a6e3a1', bg = 'rgba(0, 0, 0, 0.4)' },
   gpu       = { fg = '#f38ba8', bg = 'rgba(0, 0, 0, 0.4)' },
   mem       = { fg = '#cba6f7', bg = 'rgba(0, 0, 0, 0.4)' },
   net       = { fg = '#89dceb', bg = 'rgba(0, 0, 0, 0.4)' },
}

-- All heavy stat collection happens in a background process (see
-- utils/collect-stats.sh) that writes a small line to STATS_FILE. The GUI
-- thread only reads that file, so updating the status bar never blocks
-- rendering or input.
local STATS_FILE = wezterm.home_dir .. '/.cache/wezterm-stats'
local COLLECTOR = wezterm.config_dir .. '/utils/collect-stats.sh'

-- Last values parsed from the stats file.
local cache = {
   cpu = '…',
   gpu = '…',
   mem = '…',
   net_up = '…',
   net_down = '…',
}

-- Spawn the background collector when missing. wezterm.GLOBAL persists across
-- config reloads, so we also check the lock pid — otherwise a killed collector
-- never comes back until the GUI process restarts.
local function collector_alive()
   local f = io.open(STATS_FILE .. '.lockdir/pid', 'r')
   if not f then return false end
   local pid = f:read('*l')
   f:close()
   if not pid or not pid:match('^%d+$') then return false end
   local ok = os.execute('kill -0 ' .. pid .. ' 2>/dev/null')
   -- Lua 5.4 / wezterm: os.execute returns success boolean (or exit code on 5.1)
   return ok == true or ok == 0
end

local function ensure_collector()
   if wezterm.GLOBAL.stats_collector_started and collector_alive() then return end
   wezterm.GLOBAL.stats_collector_started = true
   wezterm.background_child_process({ 'bash', COLLECTOR, STATS_FILE, '2' })
end

-- Read the latest stats from the cache file (cheap, non-blocking file read).
local function update_stats()
   ensure_collector()

   local f = io.open(STATS_FILE, 'r')
   if not f then return end
   local line = f:read('*l')
   f:close()
   if not line then return end

   local cpu, gpu, mem, up, down = line:match('(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)')
   if not cpu then return end

   cache.cpu = cpu .. '%'
   cache.gpu = gpu .. '%'
   cache.mem = mem .. '%'
   cache.net_up = up
   cache.net_down = down
end

local cells = Cells:new()

cells
   :add_segment('cpu_icon', ICON_CPU .. '  ', colors.cpu, attr(attr.intensity('Bold')))
   :add_segment('cpu_text', '', colors.cpu, attr(attr.intensity('Bold')))
   :add_segment('sep_gpu', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('gpu_icon', ICON_GPU .. '  ', colors.gpu, attr(attr.intensity('Bold')))
   :add_segment('gpu_text', '', colors.gpu, attr(attr.intensity('Bold')))
   :add_segment('sep1', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('mem_icon', ICON_MEM .. '  ', colors.mem, attr(attr.intensity('Bold')))
   :add_segment('mem_text', '', colors.mem, attr(attr.intensity('Bold')))
   :add_segment('sep2', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('net_up_icon', ICON_NET_UP .. '  ', colors.net, attr(attr.intensity('Bold')))
   :add_segment('net_up_text', '', colors.net)
   :add_segment('net_down_icon', '  ' .. ICON_NET_DOWN .. '  ', colors.net, attr(attr.intensity('Bold')))
   :add_segment('net_down_text', '', colors.net)
   :add_segment('sep3', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('date_icon', ICON_DATE .. '  ', colors.date, attr(attr.intensity('Bold')))
   :add_segment('date_text', '', colors.date, attr(attr.intensity('Bold')))
   :add_segment('sep4', ' ' .. ICON_SEPARATOR .. '  ', colors.separator)
   :add_segment('battery_icon', '', colors.battery)
   :add_segment('battery_text', '', colors.battery, attr(attr.intensity('Bold')))

---@return string, string
local function battery_info()
   local charge = ''
   local icon = ''

   for _, b in ipairs(wezterm.battery_info()) do
      local idx = umath.clamp(umath.round(b.state_of_charge * 10), 1, 10)
      charge = string.format('%.0f%%', b.state_of_charge * 100)

      if b.state == 'Charging' then
         icon = charging_icons[idx]
      else
         icon = discharging_icons[idx]
      end
   end

   return charge, icon .. ' '
end

---@param opts? Event.RightStatusOptions Default: {date_format = '%a %H:%M:%S'}
M.setup = function(opts)
   local valid_opts, err = EVENT_OPTS.validator:validate(opts or {})

   if err then
      wezterm.log_error(err)
   end

   wezterm.on('update-status', function(window, _pane)
      update_stats()
      local battery_text, battery_icon = battery_info()

      cells
         :update_segment_text('cpu_text', cache.cpu)
         :update_segment_text('gpu_text', cache.gpu)
         :update_segment_text('mem_text', cache.mem)
         :update_segment_text('net_up_text', cache.net_up)
         :update_segment_text('net_down_text', cache.net_down)
         :update_segment_text('date_text', wezterm.strftime(valid_opts.date_format))
         :update_segment_text('battery_icon', battery_icon)
         :update_segment_text('battery_text', battery_text)

      window:set_right_status(
         wezterm.format(
            cells:render({
               'cpu_icon', 'cpu_text',
               'sep_gpu',
               'gpu_icon', 'gpu_text',
               'sep1',
               'mem_icon', 'mem_text',
               'sep2',
               'net_up_icon', 'net_up_text',
               'net_down_icon', 'net_down_text',
               'sep3',
               'date_icon', 'date_text',
               'sep4',
               'battery_icon', 'battery_text',
            })
         )
      )
   end)
end

return M
