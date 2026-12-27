-- The light, how warm it is, and white on black. One place for it, used by More and inside books.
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
function Light.set(level)
    local p = power()
    if level <= 0 then if p:isFrontlightOn() then p:toggleFrontlight() end return end
    if p:isFrontlightOff() then p:toggleFrontlight() end
    p:setIntensity(steps()[math.min(10, level)] + (p.fl_min or 0))
end
function Light.warmth() return math.floor(((power().frontlightWarmth and power():frontlightWarmth()) or 0) / 10 + 0.5) end -- in tenths
function Light.setWarmth(v) power():setWarmth(v * 10) end
function Light.night() return G_reader_settings:isTrue("night_mode") end
function Light.toggleNight() UIManager:broadcastEvent(Event:new("ToggleNightMode")) end

return Light
