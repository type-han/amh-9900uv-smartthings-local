-- 전원이 꺼짐 → 켜짐으로 바뀔 때의 순서를 맡는다 (허브 API 없음, 허브 밖에서 테스트 가능).
--   켜짐 확인 → DELAY초 → 기본값(on_preset) → 켜지는 동안 들어온 명령
-- 가습기를 누가 켰는지(SmartThings, Tuya 앱, 본체 버튼)는 상관없다.
-- 드라이버가 처음 연결했을 때 이미 켜져 있으면 "켜진 것"으로 보지 않는다 (허브 재시작 때 쓰던 설정을 덮어쓰지 않도록).

local M = {}
M.__index = M

M.DELAY = 1.5           -- 초. 켜진 뒤 다음 명령까지
M.CONFIRM_TIMEOUT = 5   -- 초. 켜기 명령 뒤 켜짐 보고를 기다리는 시간

--- opts: after(초, fn), power_on() 켜기 명령 전송, on_preset() 기본값 전송, warn(msg)
function M.new(opts)
  return setmetatable({
    after = assert(opts.after), power_on = assert(opts.power_on), on_preset = assert(opts.on_preset),
    warn = opts.warn or function() end,
    last = nil,      -- 마지막으로 보고된 전원 상태
    starting = nil,  -- 켜지는 중이면 { queue = {fn...}, scheduled = bool }
  }, M)
end

function M:_schedule(preset)
  local s = self.starting or { queue = {} }
  self.starting = s
  s.scheduled = true
  self.after(M.DELAY, function()
    if self.starting ~= s then return end -- 그 사이 꺼짐
    self.starting = nil
    if preset then self.on_preset() end
    for _, fn in ipairs(s.queue) do fn() end
  end)
end

--- 가습기가 보고한 전원 상태 (true/false). 보고가 올 때마다 부른다.
function M:observe(on)
  if type(on) ~= "boolean" then return end
  local prev = self.last
  self.last = on
  if on then
    if prev == false then
      self:_schedule(true)
    elseif self.starting and not self.starting.scheduled then
      self:_schedule(false) -- 원래 켜져 있었음
    end
  elseif prev then
    self.starting = nil
  end
end

--- 켜기 명령을 보내고 켜지는 중으로 표시
function M:start()
  if self.last ~= true and not self.starting then
    local s = { queue = {} }
    self.starting = s
    self.after(M.CONFIRM_TIMEOUT, function()
      if self.starting == s and not s.scheduled then
        self.starting = nil
        self.warn("power on not confirmed; dropping " .. #s.queue .. " queued command(s)")
      end
    end)
  end
  self.power_on()
end

--- fn을 켜진 상태에서 실행. 꺼져 있으면 먼저 켜고, 켜지는 중이면 기본값 뒤로 미룬다.
function M:run(fn)
  if not self.starting then
    if self.last == true then return fn() end
    self:start()
  end
  table.insert(self.starting.queue, fn)
end

function M:is_starting() return self.starting ~= nil end

function M:cancel() self.starting = nil end

return M
