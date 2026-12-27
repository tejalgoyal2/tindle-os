-- The whole month on one page, like a calendar on the wall: a box for every day, with what's on that day
-- written in it. Tap a day to open it on Today.
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Month = Page:extend{ place = "home", deep = true, start = "month", year = nil, month = nil }
local TOP, LINE, HEAD, SIDE = px(284), px(33), px(60), px(28)

function Month:setup() if self.year then self.today = Store.today() else self:goToday() end end
function Month:goToday()
    self.today = Store.today()
    self.year, self.month = Store.parse(self.today)
end

local function noon(y, m, d) return os.time{ year = y, month = m, day = d, hour = 12 } end

function Month:compose()
    local W, M = self.W, self.M
    self:header(os.date("%b %Y", noon(self.year, self.month, 1)):upper(), "month", 29, px(236), _("Today"))
    self:icon("i-left", W - M - px(118), px(130), 44, self.SKY.a)
    self:icon("i-right", W - M - px(20), px(130), 44, self.SKY.a)
    self:hit(W - M - px(180), px(92), px(110), px(100), "step", -1)
    self:hit(W - M - px(70), px(92), px(70) + M, px(100), "step", 1)

    local lead, days = os.date("*t", noon(self.year, self.month, 1)).wday - 1, os.date("*t", noon(self.year, self.month + 1, 0)).day
    local weeks, seed = math.ceil((lead + days) / 7), self.year * 12 + self.month
    local w, h = (W - 2 * SIDE) / 7, math.floor((self.H - Page.NAV - px(22) - TOP) / weeks)
    for i = 1, 7 do self:text(os.date("%a", noon(2023, 1, i)), SIDE + (i - 0.5) * w, TOP - px(16), 28, { align = "center", color = self.GREY }) end

    -- Lines drawn by hand, a little past each other at the ends.
    for r = 0, weeks do
        local y = TOP + r * h
        Scene.stroke(self.bb, { { SIDE - px(8), y }, { W / 2, y + px(r % 2 == 0 and 2 or -1) }, { W - SIDE + px(8), y } }, px((r == 0 or r == weeks) and 5 or 3), 0x55, seed + r, px(1.6))
    end
    for c = 0, 7 do
        local x = SIDE + c * w
        Scene.stroke(self.bb, { { x, TOP - px(8) }, { x + px(c % 2 == 0 and 2 or -1), TOP + weeks * h / 2 }, { x, TOP + weeks * h + px(8) } }, px((c == 0 or c == 7) and 5 or 3), 0x55, seed + 20 + c, px(1.6))
    end

    -- The boxes nobody lives in get a drawing.
    local doodles, n = { "d-cat", "d-plant", "d-mug", "d-star", "d-plane", "d-leaf" }, 0
    for slot = 0, weeks * 7 - 1 do
        if (slot < lead or slot >= lead + days) and (slot + seed) % 2 == 0 then
            n = n + 1
            Scene.stand(self.bb, doodles[(n + seed) % #doodles + 1], SIDE + (slot % 7 + 0.5) * w, TOP + (math.floor(slot / 7) + 1) * h - px(26), px(118), 0x77, 255)
        end
    end
    for d = 1, days do
        local slot = lead + d - 1
        self:box(string.format("%04d-%02d-%02d", self.year, self.month, d), d, SIDE + slot % 7 * w, TOP + math.floor(slot / 7) * h, w, h)
    end
end

function Month:box(day, d, x, y, w, h)
    local now, gone = day == self.today, day < self.today
    if now then self:rect(x + px(8), y + px(8), px(50), px(50), self.INK, 25) end
    self:text(tostring(d), x + px(33), y + px(45), 34, { face = "display", align = "center", color = now and self.WHITE or gone and self.GREY })
    self:hit(x, y, w, h, "day", day)
    -- Habits are there every day, so they'd only fill the page.
    local list = {}
    for _i, t in ipairs(Store.list(day)) do if t.kind ~= "habit" then list[#list + 1] = t end end
    if #list == 0 then return end
    local fits = math.floor((h - HEAD - px(8)) / LINE)
    local spare = fits - #list -- lines nobody needs yet: a long name may run on over them
    local at, left, room = y + HEAD, x + px(26), w - px(34)
    for i, t in ipairs(list) do
        if i == fits and #list > fits then
            self:text("+" .. (#list - fits + 1), left, at + px(25), 25, { bold = true, color = self.GREY })
            return
        end
        local done = t.kind ~= "event" and Store.isDone(t.id, day)
        local tone, words = (done or gone) and self.GREY or self.INK, t.text
        local high = LINE
        if spare > 0 and self:text(words, 0, 0, 25, { measure = true }) > room then
            high = self:para(words, left, at, room, 25, { color = tone, height = math.min(3, 1 + spare) * LINE + px(2), line = 0.3 })
            spare = spare - math.floor(high / LINE + 0.5) + 1
        else self:text(words, left, at + px(25), 25, { color = tone, width = room }) end
        -- An appointment has a bar beside it, something to do has a box.
        if t.kind == "event" then self:rect(x + px(12), at + px(4), px(6), math.max(px(24), high - px(8)), tone, 3)
        elseif done then self:rect(x + px(8), at + px(9), px(14), px(14), tone, 4)
        else self:frame(x + px(8), at + px(9), px(14), px(14), 2, 4, tone) end
        at = at + math.max(LINE, high)
    end
end

function Month:turn(by)
    local t = os.date("*t", noon(self.year, self.month + by, 1))
    self.year, self.month = t.year, t.month
    self:refresh()
end
function Month:swiped(way) if way == "west" or way == "north" then self:turn(1) elseif way == "east" or way == "south" then self:turn(-1) end end
function Month:tapped(what, arg)
    if what == "step" then self:turn(arg) else self.app:go("home", { on_day = arg }) end
end
function Month:back() self.app:go("home") end

return Month
