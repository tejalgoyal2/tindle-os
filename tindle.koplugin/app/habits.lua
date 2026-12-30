-- Your habits, two ways: the last two weeks as boxes you can tick, or a year of small squares, a column per
-- week, ending with this one. Your reading comes first in both.
local Blitbuffer = require("ffi/blitbuffer")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Habits = Page:extend{ place = "habits", first = 1 }
local DAYS = 14
local function view() return Store.file:readSetting("habits_view") == "year" and "year" or "weeks" end
local TONES = { Blitbuffer.Color8(0xBB), Blitbuffer.Color8(0x88), Blitbuffer.Color8(0x55), Blitbuffer.Color8(0x22) }

function Habits:setup()
    local today = Store.today()
    local y, m, d = Store.parse(today)
    self.today, self.days = today, {}
    local n = 52 * 7 + os.date("*t", os.time{ year = y, month = m, day = d, hour = 12 }).wday
    for i = 1, n do self.days[i] = Store.day(os.time{ year = y, month = m, day = d - n + i, hour = 12 }) end
end

function Habits:grid(y, shade)
    local cell = (self.W - 2 * self.M) / 53
    local size = math.floor(cell) - math.max(2, px(4))
    for i, day in ipairs(self.days) do
        local tone, x, top = shade(day), self.M + math.floor((i - 1) / 7) * cell, y + ((i - 1) % 7) * cell
        if tone then self:rect(x, top, size, size, tone, 5)
        else self:rect(x + size / 2 - px(2), top + size / 2 - px(2), px(4), px(4), self.PALE) end -- not asked for that day
    end
    return math.floor(cell * 7)
end

-- The longest run of days in a row, and the one still going.
local function runs(days, on)
    local best, now = 0, 0
    for i, day in ipairs(days) do
        if on(day) then now = now + 1; best = math.max(best, now) elseif i < #days then now = 0 end
    end
    return best, now
end

function Habits:compose()
    local W, M, year = self.W, self.M, self.today:sub(1, 4)
    local land = self:header(_("Habits"), "habits", 97, px(300), self:via(), { low = 150, moon = { 0.72, 62, 38 } })
    local function read(day) local r = Store.reading[day]; return r and (r.seconds or 0) >= 60 end
    local days, seconds = 0, 0
    for day, r in pairs(Store.reading) do if day:sub(1, 4) == year and read(day) then days, seconds = days + 1, seconds + r.seconds end end
    local habits, best = Store.habits(), runs(self.days, read)
    -- A little wood for the header: a tree for every ten days you read, a pine for every habit.
    local month = os.date("*t").month
    for i = 1, math.min(9, math.ceil(days / 10)) do self:plant(land, Scene.tree("read", month), 0.36 + (i * 0.37) % 0.6, 58 + i * 7 % 22, 1 + i % 2, i % 2 == 0 and 0x55 or 0x88, i % 3 == 0) end
    for i = 1, math.min(6, #habits) do self:plant(land, Scene.tree("habit", month), 0.42 + (i * 0.29) % 0.52, 46, 2, 0x44) end

    local y, w = px(322), (W - 2 * M) / 3
    for i, f in ipairs{ { "i-book", days, _("days read in") .. " " .. year }, { "i-clock", math.floor(seconds / 3600 + 0.5), _("hours of reading") }, { "i-flame", best, _("days in a row, at best") } } do
        local x = M + (i - 1) * w
        self:icon(f[1], x + px(28), y + px(32), 56, 0x44)
        self:text(tostring(f[2]), x + px(70), y + px(56), 74, { face = "display" })
        self:text(f[3], x, y + px(112), 29, { color = self.GREY, width = w - px(16) })
    end
    y = y + px(140)
    self:chips(M, y, W / 2, { { _("Two weeks"), "weeks" }, { _("The year"), "year" } }, view(), "view")
    local rw = self:text(_("Your reading"), W - M - px(44), y + px(47), 36, { align = "right" })
    self:icon("i-right", W - M - px(16), y + px(36), 34)
    self:hit(W - M - rw - px(70), y - px(8), rw + px(70) + M, px(88), "pace")
    y = y + px(98)
    if view() == "weeks" then return self:weeks(y, habits) end
    y = y + px(42)
    self:text(_("Reading"), M, y, 44)
    y = y + px(28)
    y = y + self:grid(y, function(day)
        local min = Store.reading[day] and (Store.reading[day].seconds or 0) / 60 or 0
        return min < 1 and self.MIST or TONES[min < 10 and 1 or min < 25 and 2 or min < 50 and 3 or 4]
    end)
    local last
    for i, day in ipairs(self.days) do -- the months, under the week each one begins in
        local m = day:sub(6, 7)
        if i % 7 == 1 and m ~= last then
            if last then self:text(os.date("%b", os.time{ year = tonumber(day:sub(1, 4)), month = tonumber(m), day = 1, hour = 12 }), M + math.floor(i / 7) * (W - 2 * M) / 53, y + px(28), 24, { color = self.GREY }) end
            last = m
        end
    end
    y = y + px(106)
    if #habits == 0 then
        self:para(_("Anything you want to do again and again gets a year of its own here. Add one from Today and choose Every day, or type “gym every mon wed fri” on your website.\n\nHabits with read, puzzle, sudoku or words in the name tick themselves."), M, y - px(30), W - 2 * M, 40, { color = self.GREY })
        return
    end
    local block = px(56) + math.floor((W - 2 * M) / 53 * 7) + px(40)
    local bottom = self.H - Page.NAV
    local room = math.max(1, math.floor((bottom - y + px(50)) / block))
    if #habits > room then room = math.max(1, math.floor((bottom - y - px(10)) / block)) end
    if self.first > #habits then self.first = 1 end
    local to = math.min(#habits, self.first + room - 1)
    for i = self.first, to do
        local t = habits[i]
        local run = Store.streak(t.id, self.today)
        local nw = run > 0 and self:text(run .. " " .. _("in a row"), W - M, y, 34, { align = "right", color = self.GREY }) or 0
        self:text(t.text, M, y, 44, { width = W - 2 * M - nw - px(30) })
        self:grid(y + px(28), function(day)
            if Store.isDone(t.id, day) then return TONES[4] end
            return Store.due(t, day) and self.MIST or nil
        end)
        y = y + block
    end
    if #habits > room then
        self:text(to < #habits and (#habits - to) .. " " .. _("more") or _("Back to the first"), W - M, bottom - px(22), 36, { align = "right", color = self.GREY })
        self:hit(W / 2, bottom - px(80), W / 2, px(80), "more", room)
    end
end

-- Two weeks: a box for each day, today on the right. Tap one to tick it, or to take that back.
function Habits:weeks(y, habits)
    local W, M = self.W, self.M
    local w, short = (W - 2 * M) / DAYS, px(74)
    local days = { unpack(self.days, #self.days - DAYS + 1) }
    for i, day in ipairs(days) do
        local yy, mm, dd = Store.parse(day)
        local x, here = M + (i - 0.5) * w, i == DAYS
        self:text(os.date("%a", os.time{ year = yy, month = mm, day = dd, hour = 12 }):sub(1, 2), x, y + px(26), 26, { align = "center", color = self.GREY })
        self:text(tostring(dd), x, y + px(58), 30, { align = "center", bold = here, color = not here and self.GREY })
    end
    y = y + px(78)
    local function boxes(top, draw) for i, day in ipairs(days) do draw(day, M + (i - 1) * w + (w - short) / 2, top, i == DAYS) end end
    local function name(text, says, top)
        local right = W - M
        if says then right = right - self:text(says, right, top + px(42), 30, { align = "right", color = self.GREY }) - px(30) end
        self:text(text, M, top + px(42), 40, { width = right - M })
        return top + px(60)
    end
    local high, bottom = px(60) + short + px(22), self.H - Page.NAV - px(10)
    -- Reading ticks itself; its boxes say how many minutes.
    boxes(name(_("Reading"), _("minutes"), y), function(day, x, top, here)
        local min = Store.reading[day] and math.floor((Store.reading[day].seconds or 0) / 60 + 0.5) or 0
        local tone = min < 1 and self.MIST or TONES[min < 10 and 1 or min < 25 and 2 or min < 50 and 3 or 4]
        self:rect(x, top, short, short, tone, 14)
        if min > 0 then self:text(tostring(min), x + short / 2, top + px(47), min > 99 and 24 or 30, { align = "center", bold = here, color = min >= 10 and self.WHITE }) end
    end)
    y = y + high
    if #habits == 0 then
        self:para(_("Anything you want to do again and again gets a row here. Add one from Today and choose Every day, or type “gym every mon wed fri” on your website.\n\nHabits with read, puzzle, sudoku or words in the name tick themselves."), M, y + px(20), W - 2 * M, 40, { color = self.GREY })
        return
    end
    local room = math.max(1, math.floor((bottom - y) / high))
    if #habits > room then room = math.max(1, math.floor((bottom - y - px(60)) / high)) end
    if self.first > #habits then self.first = 1 end
    local to = math.min(#habits, self.first + room - 1)
    for i = self.first, to do
        local t = habits[i]
        local did, due, run = 0, 0, Store.streak(t.id, self.today)
        for n = #self.days - 29, #self.days do -- the last thirty days, today only once it's done
            local day = self.days[n]
            local yes = Store.isDone(t.id, day)
            if yes then did = did + 1 end
            if yes or (Store.due(t, day) and day ~= self.today) then due = due + 1 end
        end
        local says = (run > 1 and run .. " " .. _("in a row") .. ", " or "") .. did .. " " .. _("of the last") .. " " .. due
        boxes(name(t.text, due > 0 and says or nil, y), function(day, x, top, here)
            if Store.isDone(t.id, day) then
                self:rect(x, top, short, short, self.SLATE, 14)
                self:icon("i-check", x + short / 2, top + short / 2, 46, 255)
            elseif Store.due(t, day) then self:frame(x, top, short, short, here and 5 or 2, 14, here and self.INK or self.PALE)
            else self:rect(x + short / 2 - px(4), top + short / 2 - px(4), px(8), px(8), self.PALE, 4) return end -- not asked for that day
            self:hit(x - (w - short) / 2, top - px(8), w, short + px(16), "tick", { t.id, day })
        end)
        y = y + high
    end
    if #habits > room then
        self:text(to < #habits and (#habits - to) .. " " .. _("more") or _("Back to the first"), W - M, bottom - px(10), 36, { align = "right", color = self.GREY })
        self:hit(W / 2, bottom - px(64), W / 2, px(72), "more", room)
    end
end

function Habits:tapped(what, arg)
    if what == "pace" then return self.app:go("pace") end
    if what == "view" then Store.keep("habits_view", arg); self.first = 1
    elseif what == "tick" then Store.setDone(arg[1], arg[2], not Store.isDone(arg[1], arg[2]))
    else self.first = self.first + arg end
    self:refresh(0, px(300), self.W, self.H - Page.NAV - px(300))
end

return Habits
