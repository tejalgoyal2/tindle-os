--[[
The right time. A Kindle knows the world's time zones as they were when its software was made, and countries
change their minds: since 2026 British Columbia no longer turns its clocks back, and an older Kindle still
does, so it's an hour behind all winter. Your browser does know. With every sync it tells how far your clock is
from the world's and when that changes next, and this makes it so for everything KOReader shows.
  - Only what's shown changes. The Kindle's own setting stays as it is.
  - Should the clock itself run wrong, not by whole hours but by a minute or more, it's put right too.
]]
local ffi = require("ffi")
local Safe = require("tindle/safe")
local Store = require("tindle/store")

local Clock = {}
pcall(ffi.cdef, "int setenv(const char *, const char *, int);")
pcall(ffi.cdef, "int unsetenv(const char *);")
pcall(ffi.cdef, "void tzset(void);")

-- Minutes ahead of the world's clock right now, as os.date sees it.
function Clock.ahead()
    local now = os.time()
    local here, there = os.date("*t", now), os.date("!*t", now)
    local days = here.yday - there.yday
    if days > 1 then days = -1 elseif days < -1 then days = 1 end -- around New Year
    return (days * 24 + here.hour - there.hour) * 60 + here.min - there.min
end

-- What the website said: a list of { from this second on, this many minutes ahead }.
local function told(now)
    local zone, ahead = Store.file:readSetting("zone"), nil
    for _i, turn in ipairs(type(zone) == "table" and type(zone.turns) == "table" and zone.turns or {}) do
        if type(turn) == "table" and (tonumber(turn[1]) or math.huge) <= now then ahead = tonumber(turn[2]) or ahead end
    end
    return ahead and ahead >= -900 and ahead <= 900 and ahead or nil
end

-- Hours you moved it by hand, for a Kindle without a website, or on a journey.
function Clock.moved() return tonumber(Store.file:readSetting("clock_moved")) or 0 end
function Clock.move(minutes)
    Store.keep("clock_moved", minutes ~= 0 and minutes or nil)
    Clock.set()
end

local set -- what we last made of it
local function tell(ahead)
    if set == ahead then return end
    if ahead then
        local far = math.abs(ahead)
        -- Written the old way round: a zone behind the world's clock gets a plus.
        ffi.C.setenv("TZ", string.format("TIN%s%d:%02d", ahead > 0 and "-" or "+", math.floor(far / 60), far % 60), 1)
    else ffi.C.unsetenv("TZ") end
    ffi.C.tzset()
    set = ahead
end
-- Make it so. Cheap, and fine to call at any moment: it only does something when there's a difference.
function Clock.set()
    Safe.call("the clock", function()
        local right, moved = told(os.time()), Clock.moved()
        if not right and moved == 0 then return tell(nil) end
        if not right then tell(nil); right = Clock.ahead() end -- what the Kindle itself thinks
        tell(math.max(-900, math.min(900, right + moved)))
    end)
end

-- After a sync. `off` is how many seconds this clock was behind the website's, measured as it answered.
function Clock.learn(zone, off)
    if type(zone) == "table" and type(zone.turns) == "table" and #zone.turns > 0 then
        local before = Store.file:readSetting("zone")
        if type(before) ~= "table" or before.name ~= zone.name then Store.keep("clock_moved", nil) end -- somewhere else now, and the website knows
        Store.keep("zone", { name = tostring(zone.name or ""), turns = zone.turns })
        Clock.set()
    end
    off = tonumber(off)
    if not off or math.abs(off) < 45 then return end
    local Device = require("device")
    if not Device:isKindle() then return end
    local before, t = os.time(), os.date("*t", os.time() + off)
    if Safe.call("setting the clock", function() return Device:setDateTime(t.year, t.month, t.day, t.hour, t.min, t.sec) end) then
        local by = os.time() - before
        require("tindle/timer").shift(by)
        require("tindle/power").shift(by)
    end
end

return Clock
