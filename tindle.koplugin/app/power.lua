--[[
How long the battery will last, worked out from how this Kindle has really been using it, and who keeps it awake.
How long it's awake decides nearly everything, so there are two numbers to find: what an hour awake costs, and
what a day asleep costs. A battery only speaks in whole percents, and whether one goes by while you read or just
after is chance. Days with a lot of reading set against days with little tell the two apart much better, so that's
what counts most. It begins with what a Paperwhite usually needs, and believes what it sees here more with every
day. Lately counts more than last week.
]]
local Device = require("device")
local Store = require("tindle/store")

local Power = { KEEP = 30, LOOK = 21, HALF = 7 } -- days kept, days the answer goes by, and after how many one counts half
local HOUR, SLEEP = 2.2, 1 -- percent, for an hour awake and a day asleep, before it knows this Kindle

local function count(day, state, seconds, used)
    local days = Store.file:readSetting("power_days") or {}
    local d = days[day] or { up = 0, upuse = 0, down = 0, downuse = 0 }
    if state == "asleep" then d.down, d.downuse = d.down + seconds, d.downuse + used
    else d.up, d.upuse = d.up + seconds, d.upuse + used end
    days[day] = d
    local first = Store.shift(day, -Power.KEEP)
    for name in pairs(days) do if name < first then days[name] = nil end end
    Store.keep("power_days", days)
end

-- How full it is right now. Some Kindles also say how much charge is in the battery, which is finer than whole
-- percents; that's only believed when it agrees with them. The second answer says which of the two it is.
local function level(power)
    local full = tonumber(power.getCapacityHW and power:getCapacityHW() or power:getCapacity()) or 0
    local dir = type(power.batt_capacity_file) == "string" and power.batt_capacity_file:match("^(.*/)[^/]*$")
    if not dir then return full, false end
    local function number(name)
        local f = io.open(dir .. name, "r")
        if not f then return end
        local n = tonumber(f:read("*l"))
        f:close()
        return n
    end
    local ok, now, all = pcall(function() return number("charge_now"), number("charge_full") end)
    local fine = ok and now and all and all > 0 and now / all * 100
    if fine and math.abs(fine - full) <= 2 then return fine, true end
    return full, false
end

-- Written down whenever it wakes, sleeps, comes home or is plugged in: when, how full, charging, what came next.
function Power.note(next_is)
    local power = Device:getPowerDevice()
    local full, fine = level(power)
    local now, charging = os.time(), power:isCharging() and 1 or 0
    local last = Store.file:readSetting("power_last")
    -- It can go up by one without being charged: a battery that rests recovers a little. More than that was a cable.
    if type(last) == "table" and now > last[1] and now - last[1] < 40 * 86400 and last[3] == 0 and charging == 0 and full <= last[2] + 1 and fine == (last[5] == true) then
        count(Store.today(), last[4], now - last[1], last[2] - full)
    end
    Store.keep("power_last", { now, full, charging, next_is, fine })
end
-- The clock was put right by this much.
function Power.shift(by)
    local last = Store.file:readSetting("power_last")
    if type(last) == "table" then last[1] = last[1] + by; Store.keep("power_last", last) end
end

-- Learn it all again from here. The website starts its line anew as well.
function Power.forget()
    for _i, name in ipairs{ "power", "power_days", "power_last" } do Store.keep(name, nil) end
    Store.keep("power_since", os.time())
    Power.note("awake")
end
-- Until 2.1 it was one long list, of which only the last two or three days fitted.
function Power.move()
    local list = Store.file:readSetting("power")
    if type(list) ~= "table" then return end
    for i = 2, #list do
        local a, b = list[i - 1], list[i]
        if a[3] == 0 and b[3] == 0 and b[2] <= a[2] and b[1] > a[1] then count(Store.day(b[1]), a[4], b[1] - a[1], a[2] - b[2]) end
    end
    if list[#list] then Store.keep("power_last", list[#list]) end
    Store.keep("power", nil)
end

-- How it goes on an ordinary day: hours awake, what an hour awake and a day asleep cost, and percent in all.
-- Nothing until most of a day and two percent have gone by; before that it would only be a guess.
function Power.habits()
    local days, today = Store.file:readSetting("power_days") or {}, Store.today()
    local first = Store.shift(today, -Power.LOOK)
    local list, up, upuse, down, downuse = {}, 0, 0, 0, 0
    for name, d in pairs(days) do
        if name >= first then
            local much = 0.5 ^ (math.max(0, Store.between(name, today)) / Power.HALF)
            local one = { day = name, much = much, up = d.up / 3600, down = d.down / 86400, used = d.upuse + d.downuse }
            list[#list + 1] = one
            up, upuse, down, downuse = up + much * one.up, upuse + much * d.upuse, down + much * one.down, downuse + much * d.downuse
        end
    end
    if up / 24 + down < 0.8 or upuse + downuse < 2 then return end
    -- Each state by itself, leaning on what's usual as long as there's little to go by ...
    local hour, asleep = (upuse + 3 * HOUR) / (up + 3), (downuse + 2 * SLEEP) / (down + 2)
    -- ... and from there the two costs that fit all the days best: least squares, with those as the starting point.
    local a, b, c, p, q = 1.5, 0, 3, 1.5 * hour, 3 * asleep
    for _i, d in ipairs(list) do
        local w = d.much / 0.6
        a, b, c = a + w * d.up * d.up, b + w * d.up * d.down, c + w * d.down * d.down
        p, q = p + w * d.up * d.used, q + w * d.down * d.used
    end
    local det = a * c - b * b
    hour, asleep = math.max(0.1, (p * c - q * b) / det), math.max(0.05, (a * q - b * p) / det)
    -- Whole days only, once there are a few: today still has its evening to come, and the first one began halfway.
    table.sort(list, function(x, y) return x.day < y.day end)
    local read, slept = 0, 0
    for i, d in ipairs(list) do
        if #list < 5 or i > 1 and d.day < today then read, slept = read + d.much * d.up, slept + d.much * d.down end
    end
    local awake = read / (read / 24 + slept) -- hours of an ordinary day
    return { hour = hour, asleep = asleep, up = awake, day = Power.cost(hour, asleep, awake) }
end
-- What a day costs with this many hours awake.
function Power.cost(hour, asleep, up) return hour * up + asleep * (24 - up) / 24 end

-- How full, and what's left in it: days the way you use it, hours of reading, and days the way Amazon
-- counts them for the box, with half an hour of reading a day.
function Power.now()
    local power = Device:getPowerDevice()
    local full, h = tonumber(power:getCapacity()) or 0, Power.habits()
    local out = { full = full, charging = power:isCharging() }
    if not h then return out end
    out.days, out.up, out.hour, out.asleep = full / h.day, h.up, h.hour, h.asleep
    out.reading, out.box = full / h.hour, full / Power.cost(h.hour, h.asleep, 0.5)
    return out
end

-- Staying awake, for as long as anyone needs it: the desk clock, the focus timer. Three have to know:
-- KOReader's own timer for falling asleep, the Kindle's software, and the part of KOReader that now and then
-- tells that software you're still there. Those last two don't go together, and it ended with the Kindle
-- asleep in the middle of a desk clock.
local holders, held = {}, false
local function tell(any)
    held = any
    local share = require("pluginshare")
    share.pause_auto_suspend, share.keepalive = any, any or nil
    if Device:isKindle() then os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (any and 1 or 0)) end
    local timer = Power.ui and Power.ui.autosuspend
    if timer and timer._unschedule_kindle and timer.kindle_task then
        timer:_unschedule_kindle()
        if not any then timer:_start_kindle() end
    end
end
function Power.awake(who, yes)
    holders[who] = yes or nil
    local any = next(holders) ~= nil
    if any ~= held then tell(any) end
end
-- After waking up: say it again, the Kindle may have forgotten.
function Power.again() if held then tell(true) end end
-- KOReader just started. If it went down while something kept the Kindle awake, that still holds, and it
-- would never sleep again.
function Power.fresh() if not held then tell(false) end end

-- Leaving: the Kindle's own software decides again.
function Power.let()
    holders = {}
    if held then tell(false) end
end

return Power
