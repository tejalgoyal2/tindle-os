-- How long the battery will last, worked out from how fast this Kindle has really been using it.
local Device = require("device")
local Store = require("tindle/store")

local Power = {}

-- Written down whenever it wakes, sleeps or comes home: when, how full, charging, what came next.
function Power.note(next_is)
    local power = Device:getPowerDevice()
    local list = Store.file:readSetting("power") or {}
    local now, full, charging = os.time(), tonumber(power:getCapacity()) or 0, power:isCharging() and 1 or 0
    local last = list[#list]
    if last and now < last[1] then list, last = {}, nil end -- the clock was turned back
    if last and now - last[1] < 300 and last[2] == full and last[3] == charging then last[4] = next_is
    else list[#list + 1] = { now, full, charging, next_is } end
    while #list > 160 do table.remove(list, 1) end
    Store.keep("power", list)
end

-- Learn it all again from here. The website starts its line anew as well.
function Power.forget()
    Store.keep("power", nil)
    Store.keep("power_since", os.time())
    Power.note("awake")
end

-- Percent used per day. Nothing until there's enough to go on.
function Power.rate(list)
    list = list or Store.file:readSetting("power") or {}
    local since, all, used = os.time() - 14 * 86400, 0, 0
    for i = 2, #list do
        local a, b = list[i - 1], list[i]
        if a[1] > since and a[3] == 0 and b[3] == 0 and b[2] <= a[2] and b[1] > a[1] then
            all, used = all + b[1] - a[1], used + a[2] - b[2]
        end
    end
    return all >= 12 * 3600 and used >= 2 and used / all * 86400 or nil
end

function Power.now()
    local power = Device:getPowerDevice()
    local full = tonumber(power:getCapacity()) or 0
    local day = Power.rate()
    return { full = full, charging = power:isCharging(), days = day and full / day }
end

-- Staying awake, for as long as anyone needs it: the desk clock, the focus timer.
local holders = {}
function Power.awake(who, yes)
    holders[who] = yes or nil
    local any = next(holders) ~= nil
    require("pluginshare").pause_auto_suspend = any -- KOReader's own timer for falling asleep
    if Device:isKindle() then os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (any and 1 or 0)) end
end

-- Leaving: the Kindle's own software decides again.
function Power.let()
    if next(holders) == nil then return end
    holders = {}
    Power.awake("nobody", false)
end

return Power
