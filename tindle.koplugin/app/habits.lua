-- A year of small squares for your reading and for every habit, a column per week, ending with this one.
local Blitbuffer = require("ffi/blitbuffer")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Habits = Page:extend{ place = "habits", first = 1 }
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
    y = y + px(196)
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
        self:para(_("Anything you want to do again and again gets a year of its own here. Add one from Today and choose Every day, or type “gym every mon wed fri” on your website.\n\nHabits with read, sudoku or words in the name tick themselves."), M, y - px(30), W - 2 * M, 40, { color = self.GREY })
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

function Habits:tapped(_what, room) self.first = self.first + room; self:refresh(0, px(300), self.W, self.H - Page.NAV - px(300)) end

return Habits
