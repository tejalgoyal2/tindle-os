--[[ A robot that uses Tindle badly, on purpose, inside real KOReader. Copied into the test home's
patches folder by dev/monkey.sh. It taps, holds and swipes at random (mostly on things that can be
tapped), sleeps, wakes, turns the clock, and opens and closes books. It writes down every error
Tindle swallowed, and beats once a second so a freeze shows too. ]]
local UIManager = require("ui/uimanager")
local Event, Geom, time = require("ui/event"), require("ui/geometry"), require("ui/time")
local Screen = require("device").screen
local seed = tonumber(os.getenv("MONKEY") or "1")
-- Its own dice: Sudoku resets the shared ones.
local dice = seed * 7919 + 13
local function random(a, b)
    dice = (dice * 48271) % 2147483647
    local r = dice / 2147483647
    if not a then return r end
    if not b then a, b = 1, a end
    return a + math.floor(r * (b - a + 1))
end
local out = io.open("/ko/out/monkey.txt", "w")
local steps = io.open("/ko/out/steps.txt", "w")
local n, seen, started = 0, {}, os.time()
-- Doors out of the building stay shut.
UIManager.restartKOReader = function() out:write("PROBLEM restart: too many errors\n"); out:flush() end
UIManager.askForPowerOff = function() end
UIManager.suspend = function() UIManager:broadcastEvent(Event:new("Suspend")); UIManager:broadcastEvent(Event:new("Resume")) end
local trail = {}
local revived = 0
UIManager:scheduleIn(2.5, function()
    local ours = UIManager._gated_quit
    UIManager._gated_quit = function(self)
        revived = revived + 1
        out:write("REVIVED after ", table.concat(trail, " > "), "\n"); out:flush()
        local r = ours(self)
        if r ~= false then out:write("PROBLEM KOReader quit\n"); out:flush() end
        return r
    end
end)
UIManager.quit = function(self, code) out:write("quit asked for\n"); out:flush() return 0 end
local cast = UIManager.broadcastEvent
UIManager.broadcastEvent = function(self, e) if e.handler == "onExit" or e.handler == "onRestart" then return end return cast(self, e) end

-- Who closed the last window, for when that shouldn't have happened.
local close = UIManager.close
UIManager.close = function(self, w, ...)
    local had = #self._window_stack
    local r = close(self, w, ...)
    if had > 0 and #self._window_stack == 0 then steps:write(n, " EMPTY ", (debug.traceback("", 2):gsub("%s*\n%s*", " < "):sub(1, 700)), "\n"); steps:flush() end
    return r
end
local function top() for i = #UIManager._window_stack, 1, -1 do return UIManager._window_stack[i].widget end end
-- KOReader's two main windows. Closing those is quitting, and that isn't what this is about.
local function main(w)
    local FM, RUI = package.loaded["apps/filemanager/filemanager"], package.loaded["apps/reader/readerui"]
    return (FM and FM.instance == w) or (RUI and RUI.instance == w)
end
local count = {}
local function send(ges, x, y, more)
    local g = { ges = ges, pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, time = time.now() }
    for k, v in pairs(more or {}) do g[k] = v end
    UIManager:sendEvent(Event:new("Gesture", g))
end
-- BOOKS=1: only manga, opened, zoomed, turned and closed as fast as it goes.
local BOOKS = os.getenv("BOOKS") == "1"
local function inBooks(w)
    local RUI = package.loaded["apps/reader/readerui"]
    if w and w.app and w.place and not (RUI and RUI.instance) then
        local all = require("tindle/library").scan().manga
        local s = all[random(#all)]
        local item = s.items[random(#s.items)]
        steps:write(n, " open ", item.name, "\n"); steps:flush()
        w.app:openBook(item.file)
        return true
    end
    if w and w.whole ~= nil and w.hits and #w.hits > 0 then -- its menu: the zoom, other chapters, both sizes, sometimes home
        for _ = 1, 30 do
            local h = w.hits[random(#w.hits)]
            if h.what == "zoom" or h.what == "whole" or h.what == "chapter" or h.what == "way" or h.what == "home" and random(6) == 1 or h.what == "series" and random(6) == 1 or h.what == "goto" then
                steps:write(n, " menu ", tostring(h.what), " ", tostring(h.arg), "\n"); steps:flush()
                send("tap", math.floor(h.x + random() * h.w), math.floor(h.y + h.h / 2 + (w.lift or 0)))
                return true
            end
        end
    elseif main(w) then
        local r = random(10)
        steps:write(n, " page ", r, "\n"); steps:flush()
        send("tap", math.floor(Screen:getWidth() * (r <= 3 and 0.5 or r <= 8 and 0.1 or 0.9)), math.floor(Screen:getHeight() * (r <= 3 and 0.97 or 0.5)))
        return true
    end
end
local WAYS = { "north", "south", "east", "west" }
local function act()
    if require("device").input._abs_ev_handler then UIManager:scheduleIn(0.03, act) return end
    local P = require("device"):getPowerDevice(); P.fl_intensity, P.fl_warmth = P.fl_intensity or 5, P.fl_warmth or 5
    n = n + 1
    local on = package.loaded["tindle/on"]
    if on and on.problem and not seen[on.problem] then seen[on.problem] = true; out:write(n, " PROBLEM ", on.problem, "\n"); out:flush() end
    local w, r = top(), random(100)
    local kind = w and (w.place and w.place .. (w.what and ":" .. w.what or w.tab and ":" .. w.tab or type(w.look) == "string" and ":" .. w.look or "") or w.whole ~= nil and "book menu" or w.thing and "tag card" or w.item and "book card" or main(w) and "KOReader" or "dialog") or "nothing"
    count[kind] = (count[kind] or 0) + 1
    trail[#trail + 1] = kind; if #trail > 9 then table.remove(trail, 1) end
    if BOOKS and random(20) > 1 and inBooks(w) then
        if n % 50 == 0 then out:write(n, " ", os.time() - started, "s windows ", #UIManager._window_stack, " lua ", math.floor(collectgarbage("count")), "\n"); out:flush() end
        UIManager:scheduleIn(0.012, act) return
    end
    local x, y = random(0, Screen:getWidth() - 1), random(0, Screen:getHeight() - 1)
    if w and w.hits and #w.hits > 0 and r <= 74 then -- aim for something
        local h = w.hits[random(#w.hits)]
        trail[#trail] = kind .. "/" .. tostring(h.what)
        x, y = math.floor(h.x + random() * h.w), math.floor(h.y + random() * h.h + (w.lift or 0))
    end
    -- The last steps on paper, for when KOReader itself falls over and can't say anything.
    steps:write(n, " ", trail[#trail], " ", r <= 82 and "tap" or r <= 88 and "hold" or r <= 95 and "swipe" or "other", " ", math.floor(x), " ", math.floor(y), "\n"); steps:flush()
    if r <= 82 then send("tap", x, y)
    elseif r <= 88 then send("hold", x, y); send("hold_release", x, y)
    elseif r <= 95 then send("swipe", x, y, { direction = WAYS[random(4)], distance = 400 })
    elseif r <= 97 then cast(UIManager, Event:new("Suspend")); cast(UIManager, Event:new("Resume"))
    elseif r == 98 and random(2) == 1 then -- another look, as if it came with a sync
        local ok, Store = pcall(require, "tindle/store")
        if ok and Store.file then Store.put("s", "calendar", { look = ({ "valley", "notebook", "rooftops", "tearoff", "week", "shelf", "playbook", "crossword", "manga", "gone" })[random(10)], trees = random(2) == 1 }); if w and w.place and w.refresh then w:refresh() end end
    elseif r == 98 and random(3) == 1 then -- a timer that's over now
        local Timer, Store = require("tindle/timer"), require("tindle/store")
        local t = Timer.now()
        if t then t.from = os.time() - t.long - random(0, 900); Store.file:saveSetting("timer", t); Timer.arm() else Timer.start(random(2) == 1 and "Water the cat" or nil) end
    elseif r == 98 and random(2) == 1 then -- pages come and go
        local at = { "bar", "more", "off" }
        require("tindle/store").put("s", "features", { habits = at[random(3)], words = at[random(3)], sudoku = at[random(3)], focus = at[random(3)], music = at[random(3)], claude = at[random(3)] })
    elseif r == 98 then cast(UIManager, Event:new("FlushSettings"))
    elseif r == 99 then -- a dialog of KOReader's own on top: put it away
        if w and not w.hits and not main(w) then UIManager:close(w) end
    elseif not w then out:write(n, " PROBLEM no window left\n"); out:flush(); return
    else -- wherever it is, home should work
        local Dispatcher = Event:new("TindleHome"); cast(UIManager, Dispatcher)
    end
    if n % 500 == 0 then local t = {}; for k, v in pairs(count) do t[#t + 1] = k .. " " .. v end; table.sort(t); out:write("SEEN ", table.concat(t, ", "), "\n") end
    if n % 50 == 0 then out:write(n, " ", os.time() - started, "s windows ", #UIManager._window_stack, " lua ", math.floor(collectgarbage("count")), "\n"); out:flush() end
    -- Dialogs that wait for typing or a choice would keep it busy for ever.
    if #UIManager._window_stack > 6 then for i = #UIManager._window_stack, 3, -1 do local q = UIManager._window_stack[i]; if q and not main(q.widget) then UIManager:close(q.widget) end end end
    UIManager:scheduleIn(0.012, act)
end
UIManager:scheduleIn(3, act)
UIManager:scheduleIn(20, function() if n == 0 then out:write("PROBLEM the robot never moved\n"); out:flush() end end)
