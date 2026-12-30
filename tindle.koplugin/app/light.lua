-- The light, how warm it is, and white on black. One place for it: More, the reading bar and a finger along
-- the edge of the screen all come here, and KOReader is told each time, so nobody remembers something old.
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")

local Light = {}
local function power() return Device:getPowerDevice() end

function Light.has() return Device:hasFrontlight() end
function Light.warms() return Device:hasNaturalLight() end
-- Levels 0 to 10, spread over the device's own steps on a curve, so the dim end stays fine.
local function steps()
    local max, out = math.max(1, (power().fl_max or 24) - (power().fl_min or 0)), {}
    for l = 1, 10 do
        out[l] = math.max(1, math.floor(max * (l / 10) ^ 1.6 + 0.5))
        if max >= 10 and l > 1 then out[l] = math.max(out[l], out[l - 1] + 1) end -- never two levels alike
    end
    return out
end
-- The nearest level to how bright it really is; only off reads as 0.
function Light.get()
    if not power():isFrontlightOn() then return 0 end
    local v = power():frontlightIntensity() - (power().fl_min or 0)
    if v <= 0 then return 0 end
    local best, far = 1, nil
    for l, step in ipairs(steps()) do
        if not far or math.abs(step - v) < far then best, far = l, math.abs(step - v) end
    end
    return best
end
-- KOReader keeps a note of whether the light was on, and goes by it when the Kindle wakes up. Without telling
-- it, a light turned off here came back on in the morning, and one turned on here stayed off.
local function noted() local p = power(); if p.updateResumeFrontlightState then p:updateResumeFrontlightState() end end
function Light.set(level)
    local p = power()
    if level <= 0 then
        if p:isFrontlightOn() then p:turnOffFrontlight() end
    else p:setIntensity(steps()[math.min(10, level)] + (p.fl_min or 0)) end -- turns it on as well, straight at this level
    noted()
end
function Light.warmth() return math.floor(((power().frontlightWarmth and power():frontlightWarmth()) or 0) / 10 + 0.5) end -- in tenths
function Light.setWarmth(v) power():setWarmth(v * 10) end
-- Off, and on again the way it was.
function Light.flip(what)
    local Store, warm = require("tindle/store"), what == "warmth"
    local now, key = warm and Light.warmth() or not warm and Light.get() or 0, "was_" .. what
    local set = warm and Light.setWarmth or Light.set
    if now > 0 then Store.keep(key, now); set(0)
    else set(math.max(1, math.min(10, tonumber(Store.file:readSetting(key)) or 4))) end
end
function Light.night() return G_reader_settings:isTrue("night_mode") end
function Light.toggleNight() UIManager:broadcastEvent(Event:new("ToggleNightMode")) end

-- A finger along the edge: the left one is the light, the right one its warmth, up is more. The same ten
-- levels as the blocks, a tenth of the screen for each, and the blocks show where you are.
function Light.along(what, up, far)
    local warm = what == "warmth"
    if warm and not Light.warms() or not warm and not Light.has() then return false end
    local by = math.max(1, math.min(10, math.floor((far or 0) / Device.screen:getHeight() * 10 + 0.5)))
    local now = warm and Light.warmth() or Light.get()
    local to = math.max(0, math.min(10, now + (up and by or -by)))
    if to ~= now then (warm and Light.setWarmth or Light.set)(to) end
    require("tindle/glow").show(what, to)
    return true
end
-- Which of the two a swipe is about, if it is: it has to begin close to an edge and go up or down.
function Light.edge(ges)
    local way, x, w = ges.direction, ges.pos and ges.pos.x, Device.screen:getWidth()
    if not x or way ~= "north" and way ~= "south" then return end
    return x < w / 8 and "light" or x > w * 7 / 8 and "warmth" or nil -- as wide as KOReader's own
end

-- Warmer in the evening, if you asked for that. It happens once at each end of the evening, so what
-- you set by hand in between stays, and in the morning it goes back to how it was.
function Light.evening()
    if not Light.warms() then return end
    local Store = require("tindle/store")
    local s, kept, h = Store.settings.light or {}, Store.file:readSetting("evening"), tonumber(os.date("%H"))
    local much = math.max(0, math.min(10, math.floor(tonumber(s.evening) or 0)))
    local late = much > 0 and (h >= (tonumber(s.from) or 20) or h < (tonumber(s.till) or 7))
    if late and not kept then
        Store.keep("evening", { before = Light.warmth(), set = much })
        Light.setWarmth(much)
    elseif late and kept.set ~= much then
        Store.keep("evening", { before = kept.before, set = much })
        Light.setWarmth(much)
    elseif not late and kept then
        if Light.warmth() == kept.set then Light.setWarmth(kept.before or 0) end
        Store.keep("evening", nil)
    end
end

return Light
