-- The light, how warm it is, and white on black. One place for it, used by More and inside books.
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")

local Light = {}
local function power() return Device:getPowerDevice() end

function Light.has() return Device:hasFrontlight() end
function Light.warms() return Device:hasNaturalLight() end
function Light.max() return math.max(1, (power().fl_max or 24) - (power().fl_min or 0)) end
function Light.get() return power():isFrontlightOn() and power():frontlightIntensity() - (power().fl_min or 0) or 0 end
function Light.set(v)
    local p = power()
    if v <= 0 then if p:isFrontlightOn() then p:toggleFrontlight() end return end
    if p:isFrontlightOff() then p:toggleFrontlight() end
    p:setIntensity(v + (p.fl_min or 0))
end
function Light.warmth() return math.floor(((power().frontlightWarmth and power():frontlightWarmth()) or 0) / 10 + 0.5) end -- in tenths
function Light.setWarmth(v) power():setWarmth(v * 10) end
function Light.night() return G_reader_settings:isTrue("night_mode") end
function Light.toggleNight() UIManager:broadcastEvent(Event:new("ToggleNightMode")) end

return Light
