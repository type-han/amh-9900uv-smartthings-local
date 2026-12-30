-- 오프라인 단위 테스트: 전원을 켰을 때의 순서 (가짜 시계)
-- 실행 (driver/ 에서): lua5.3 test/test_power_on.lua
package.path = "src/?.lua;" .. package.path
local power_on = require "power_on"

local pass, fail = 0, 0
local function eq(name, got, want)
  if got == want then pass = pass + 1 else
    fail = fail + 1
    print("FAIL " .. name .. ": got [" .. tostring(got) .. "] want [" .. tostring(want) .. "]")
  end
end

local function setup()
  local t = { now = 0, timers = {}, sent = {} }
  t.p = power_on.new({
    after = function(d, fn) table.insert(t.timers, { at = t.now + d, fn = fn }) end,
    power_on = function() table.insert(t.sent, "on") end,
    on_preset = function() table.insert(t.sent, "preset") end,
    warn = function() table.insert(t.sent, "warn") end,
  })
  function t.cmd(name) return function() table.insert(t.sent, name) end end
  function t.advance(s)
    t.now = t.now + s
    local due, rest = {}, {}
    for _, x in ipairs(t.timers) do table.insert(x.at <= t.now and due or rest, x) end
    t.timers = rest
    for _, x in ipairs(due) do x.fn() end
  end
  function t.log() return table.concat(t.sent, " ") end
  return t
end

local t = setup()
t.p:observe(true); t.advance(10)
eq("already on at connect", t.log(), "")
t.p:observe(true); t.advance(10)
eq("on reported again", t.log(), "")
t.p:observe(false); t.p:observe(true)
eq("waits before preset", t.log(), "")
t.advance(2)
eq("turned on from button/app", t.log(), "preset")
t.p:run(t.cmd("heat_off"))
eq("later command is immediate", t.log(), "preset heat_off")
t.p:observe(false); t.p:observe(true); t.advance(2)
eq("every power on", t.log(), "preset heat_off preset")

t = setup()
t.p:observe(false); t.p:start(); t.p:observe(true); t.advance(10)
eq("turned on from SmartThings", t.log(), "on preset")

t = setup()
t.p:observe(false); t.p:run(t.cmd("mist1")); t.p:observe(false); t.p:run(t.cmd("heat_off")); t.p:observe(true)
t.p:run(t.cmd("target60")); t.advance(2)
eq("commands go after preset, in order", t.log(), "on preset mist1 heat_off target60")

t = setup()
t.p:observe(false); t.p:observe(true); t.advance(1); t.p:observe(false); t.advance(10)
eq("off before preset", t.log(), "")

t = setup()
t.p:observe(false); t.p:observe(true); t.advance(1); t.p:observe(false); t.p:observe(true); t.advance(1)
eq("off/on: old timer ignored", t.log(), "")
t.advance(1)
eq("off/on: preset once", t.log(), "preset")

t = setup()
t.p:observe(false); t.p:run(t.cmd("mist1")); t.advance(5)
eq("not confirmed", t.log(), "on warn")
eq("not confirmed: idle again", t.p:is_starting(), false)

t = setup()
t.p:run(t.cmd("mist1")); t.p:observe(true); t.advance(2)
eq("state unknown but was on: no preset", t.log(), "on mist1")

print(string.format("%d passed, %d failed", pass, fail))
os.exit(fail == 0 and 0 or 1)
