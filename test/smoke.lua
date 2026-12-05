-- Smoke test: loads homemade.lua in a rex do script, answers every palette
-- prompt from the arguments instead of a person, and runs one action.
--
--   rex do test/smoke.lua plugin=$PWD/homemade.lua cli=homemade-next action=list
--   rex do test/smoke.lua plugin=... cli=... action=homemade_sleep pick=<vm id>
--
-- action=list prints what "Open a VM" would show, and changes nothing.
local a = rex.args
assert(a.plugin, "pass plugin=/path/to/homemade.lua")
local actions = {}
local real_action = rex.action
rex.action = function(def) actions[def.name] = def end
rex.ui = rex.ui or {}
local shown
rex.ui.pick = function(o)
  shown = o.items
  if a.pick then return a.pick end
  return nil, "cancelled"
end
local M = dofile(a.plugin)
M.setup{ cli = a.cli or "homemade", names = "plain" }
rex.action = real_action
local want = { "homemade_open", "homemade_wake", "homemade_sleep", "homemade_new_vm", "homemade_new_sandbox", "homemade_link" }
for _, n in ipairs(want) do assert(actions[n], "missing action " .. n) end
-- nosession=1 runs the action the way the phone's session list does: no session.
local ctx = a.nosession and {} or { session_id = rex.session_id, block_id = rex.block_id }
if a.action == "list" then
  actions.homemade_open.run(ctx, {})
  for _, it in ipairs(shown or {}) do
    print(("%-18s %-28s %-12s %s"):format(it.id, it.title, it.detail or "", it.subtitle or ""))
  end
  print(("%d machines"):format(#(shown or {})))
  return
end
if a.action then
  local res = actions[a.action].run(ctx, { vm = a.vm })
  print(rex.json.encode(res or {}))
  return
end
print("ok: " .. #want .. " actions defined")
