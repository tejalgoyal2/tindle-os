--[[
The focus timer. It only notes when it began, so it's right after a nap or a restart, and it wakes up
once, when the time is over. While it runs the Kindle doesn't fall asleep by itself.
]]
local UIManager = require("ui/uimanager")
local Power = require("tindle/power")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local _ = require("gettext")

local Timer = {}
local job

local function minutes(name, otherwise)
    local n = tonumber((Store.settings.focus or {})[name])
    return n and n >= 1 and n <= 180 and math.floor(n) or otherwise
end
function Timer.plan() return minutes("work", 25), minutes("rest", 5) end

-- What's running and how many seconds are left, or nothing.
function Timer.now()
    local t = Store.file:readSetting("timer")
    if type(t) ~= "table" or not t.from or not t.long then return end
    return t, math.min(t.long, t.from + t.long - os.time()) -- never more than all of it, should the clock be turned back
end

local function forget() if job then UIManager:unschedule(job); job = nil end end
-- Wait for the end of what's running. Fine to call again at any moment.
function Timer.arm()
    forget()
    local t, left = Timer.now()
    if not t then return end
    if left <= 0 then return Timer.over() end
    Power.awake("focus", true)
    job = Safe.later(left + 1, "the focus timer", Timer.over)
end
-- Another version is taking over, and picks it up from the note.
function Timer.disarm() forget(); Power.awake("focus", false) end

local function run(kind, long, what, from)
    Store.file:saveSetting("timer", { kind = kind, from = from or os.time(), long = long, what = what })
    Store.file:flush()
    Timer.arm()
end
function Timer.start(what) run("work", Timer.plan() * 60, what) end
-- The clock was put right by this much; what's running goes on for as long as it was going to.
function Timer.shift(by)
    local t = Store.file:readSetting("timer")
    if type(t) ~= "table" or not t.from then return end
    t.from = t.from + by
    Store.file:saveSetting("timer", t)
    Store.file:flush()
    if job then Timer.arm() end
end
function Timer.stop()
    Store.file:delSetting("timer")
    Store.file:flush()
    Timer.disarm()
end

function Timer.today() local f = Store.focus[Store.today()] or {} return f.n or 0, f.seconds or 0 end

-- Time's up. Work is written down and followed by a break; after the break it waits for you.
function Timer.over()
    local t, left = Timer.now()
    if not t then return end
    if left > 0 then return Timer.arm() end
    local ended, worked, resting = t.from + t.long, t.kind == "work", false
    Timer.stop()
    if worked then
        local day = Store.day(ended)
        local had = Store.focus[day] or {}
        Store.put("f", day, { n = (had.n or 0) + 1, seconds = (had.seconds or 0) + t.long })
        Store.save()
        local _work, rest = Timer.plan()
        resting = os.time() < ended + rest * 60 -- not when it rang in your sleep, hours ago
        if resting then run("rest", rest * 60, t.what, ended) end
    end
    if Timer.heard then Safe.call("the focus timer", Timer.heard, worked, resting) end
end

return Timer
