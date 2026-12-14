-- Which AI agent runs in a pane, and its status. Shared by the notifications
-- (wezterm.lua), the agent switcher and "send to agents" (events/workflow.lua).
local wezterm = require('wezterm')

local M = {}

-- stylua: ignore
M.AGENTS = {
   { id = 'claude',      name = 'Claude',      match = { '^claude$', '^%d+%.%d+%.%d+$' } }, -- runs as its version, e.g. "2.1.339"
   { id = 'codex',       name = 'Codex',       match = { '^codex' } },
   { id = 'grok',        name = 'Grok',        match = { '^grok' } },
   { id = 'cursor',      name = 'Cursor',      match = { '^cursor%-agent' } },
   { id = 'antigravity', name = 'Antigravity', match = { '^agy$', '^agy%.%d+%.old$', '^antigravity' } },
}

local by_id = {}
for _, a in ipairs(M.AGENTS) do by_id[a.id] = a end

function M.basename(path)
   return (path or ''):gsub('[/\\]+$', ''):match('([^/\\]+)$') or ''
end

-- Agent id running in the pane (by process name, binary or argv[0]), or nil
function M.pane_agent(pane)
   local ok, info = pcall(function() return pane:get_foreground_process_info() end)
   if not ok or not info then return nil end
   local names = { M.basename(info.name), M.basename(info.executable) }
   if info.argv and info.argv[1] then table.insert(names, M.basename(info.argv[1])) end
   for _, agent in ipairs(M.AGENTS) do
      for _, n in ipairs(names) do
         for _, pattern in ipairs(agent.match) do
            if n:lower():match(pattern) then return agent.id end
         end
      end
   end
   return nil
end

function M.name(id)
   return by_id[id] and by_id[id].name or id
end

-- Last notification per pane ('done' | 'input'), kept across config reloads
function M.set_state(pane_id, state)
   wezterm.GLOBAL.agent_state = wezterm.GLOBAL.agent_state or {}
   wezterm.GLOBAL.agent_state[tostring(pane_id)] = state
end

-- 'working' | 'input' | 'done' | 'idle'
function M.status(pane)
   local title = pane:get_title() or ''
   local ok, first = pcall(utf8.codepoint, title, 1)
   if not ok then first = 0 end
   -- agents animate their title while working: braille spinners, ◐◓◑◒, ✶✻✽…
   if (first >= 0x2800 and first <= 0x28FF) or (first >= 0x25D0 and first <= 0x25D3) then
      return 'working'
   end
   local state = (wezterm.GLOBAL.agent_state or {})[tostring(pane:pane_id())]
   return state or 'idle'
end

return M
