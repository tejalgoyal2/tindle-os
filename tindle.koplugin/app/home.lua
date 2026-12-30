-- Today: the month as a valley you walk through, and what there is to do.
local InputDialog = require("ui/widget/inputdialog")
local UIManager = require("ui/uimanager")
local Looks = require("tindle/looks")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Home = Page:extend{ place = "home", start = "home", on_day = nil }
local FIRST, ROW = px(376), px(74)

function Home:setup()
    self:goToday()
    if self.on_day then -- a day tapped in the month
        self.picked = self.on_day
        self.year, self.month = Store.parse(self.picked)
    end
end
function Home:goToday()
    self.today = Store.today()
    self.picked, self.first = self.today, 1
    self.year, self.month = Store.parse(self.today)
end

local function stamp(y, m, d) return os.time{ year = y, month = m, day = d, hour = 12 } end

-- The month as a piece of land. Kept apart so it can be drawn ahead of time, for any hour.
function Home.view(W, year, month, hour)
    local lead, days = os.date("*t", stamp(year, month, 1)).wday - 1, os.date("*t", stamp(year, month + 1, 0)).day
    local weeks, look = math.ceil((lead + days) / 7), Looks.get()
    if not look.hours then hour = "day" end -- paper is paper, whatever the time
    local pitch, dark = px(weeks > 5 and 92 or weeks < 5 and 126 or 108), hour == "night" or hour == "dusk"
    local ty, tm, td = Store.parse(Store.today())
    local ahead = year * 12 + month - ty * 12 - tm
    local o = { W = W, M = px(48), H = FIRST + weeks * pitch + px(4), year = year, month = month, weeks = weeks, first = FIRST, pitch = pitch, tall = 0.56, hour = hour, lead = lead, days = days, look = look.name,
        upto = look.paper and (ahead < 0 and days or ahead > 0 and 0 or td - 1) or nil, now = ahead == 0, -- how many days are behind you
        cold = month > 10 or month < 4, moon = dark and Scene.moon(os.time()) or nil, moon_x = math.floor(W * 0.7), moon_y = px(dark and 152 or 142), moon_r = px(dark and 52 or 42) }
    if look.view then look.view(o) end
    return o
end

function Home:compose()
    self.plot = Home.view(self.W, self.year, self.month, Scene.hour(tonumber(os.date("%H"))))
    self.plot.clean = (Store.settings.calendar or {}).trees ~= true
    self.col, self.under = (self.W - 2 * self.M) / 7, self.plot.H
    self.plot.crests = Scene.paint(self.bb, self.plot, "today")
    self.look, self.hour = Looks.get(self.plot.look), self.plot.hour
    if self.look.page then self.look.page(self, self.plot)
    else for d = 1, self.plot.days do self:day(string.format("%04d-%02d-%02d", self.year, self.month, d), d) end end
    self:sky()
    self:list(self.under, self.H - Page.NAV - px(6))
end

function Home:day(day, d)
    local o = self.plot
    self.look.day(self, o, d, day == self.today, day == self.picked)
    local x, y, _cx, _cy, w, h = self.look.cell(o, d)
    self:hit(x, y, w or self.col, h or o.pitch, "day", day)
end

-- The arrows, and the way to the whole month on one page.
function Home:arrows(x, y)
    self:icon("i-left", x - px(98), y, 44, self.SKY.a)
    self:icon("i-right", x, y, 44, self.SKY.a)
    self:hit(x - px(160), y - px(52), px(110), px(110), "step", -1)
    self:hit(x - px(50), y - px(52), px(70) + self.M, px(110), "step", 1)
end
function Home:grid(x, y)
    self:icon("i-grid", x, y, 48, self.SKY.a)
    self:hit(x - px(50), y - px(50), px(100), px(100), "month")
end

function Home:sky()
    local W, M, look = self.W, self.M, self.look
    self.SKY = Scene.ink(self.hour, self.plot.look)
    self:corner()
    if look.sky then return look.sky(self, self.plot) end
    self:text(os.date("%A ") .. tonumber(os.date("%d")), M, px(66), 36, { color = self.SKY })
    local w = self:text(os.date("%b %Y", stamp(self.year, self.month, 1)):upper(), M - px(4), px(186), 104, { face = "display", color = self.SKY })
    self:hit(0, px(100), M + w, px(110), "month")
    self:grid(M + w + px(50), px(152))
    self:arrows(W - M - px(20), px(152))
    if look.names == false then return end
    for i = 1, 7 do self:text(os.date("%a", stamp(2023, 1, i)), M + (i - 1 + (look.lean or 0.5)) * self.col, px(look.names or 316), 27, { align = "center", color = self.SKY }) end
end

function Home:list(y, bottom)
    local W, M = self.W, self.M
    local py, pm, pd = Store.parse(self.picked)
    local items = Store.list(self.picked)
    local room = math.max(1, math.floor((bottom - y - px(80)) / ROW))
    if self.first > #items then self.first = 1 end
    local last = math.min(#items, self.first + room - 1)
    self:text(self.picked == self.today and _("Today") or os.date("%A ", stamp(py, pm, pd)) .. pd, M - px(2), y + px(56), 50, { face = "display" })
    self:icon("i-plus", W - M - px(20), y + px(40), 52)
    self:hit(W - M - px(76), y - px(6), px(76) + M, px(90), "add")
    if #items > room then
        local w = self:text(last < #items and (#items - last) .. " " .. _("more") or _("Back to top"), W - M - px(76), y + px(54), 34, { align = "right", color = self.GREY })
        self:hit(W - M - px(96) - w, y, w + px(24), px(84), "more", room)
    end
    y = y + px(80)
    if #items == 0 then self:text(self.picked < self.today and _("Nothing was planned.") or _("Nothing planned."), M, y + px(46), 38, { color = self.GREY }) end
    for i = self.first, last do
        local t = items[i]
        local base, right, cy = y + px(50), W - M, y + px(37)
        local done = t.kind ~= "event" and Store.isDone(t.id, self.picked)
        if t.kind == "event" then self:icon("i-clock", M + px(23), cy, 46, 0x55)
        else
            if done then
                self:rect(M, cy - px(23), px(46), px(46), self.GREY, 23)
                self:icon("i-check", M + px(23), cy, 36, 255)
            else self:frame(M, cy - px(23), px(46), px(46), 4, 23, self.GREY) end
            self:hit(0, y, W, ROW, "tick", t.id)
        end
        local note = t.time and Page.clock(t.time)
        if t.kind == "habit" then
            local n = Store.streak(t.id, self.picked)
            note = n > 1 and n .. " " .. _("in a row") or t.auto and _("ticks itself")
        end
        if note then right = right - self:text(note, right, base, 32, { align = "right", color = self.GREY }) - px(30) end
        self:text(t.text, M + px(72), base, 43, { width = right - M - px(72), color = done and self.GREY })
        y = y + ROW
    end
end

-- The hill the picked day is on and everything below it.
function Home:refreshList()
    local from = self.look.whole and px(100) or px(256)
    self:refresh(0, from, self.W, self.H - Page.NAV - from)
end
function Home:refreshStatus() self:refresh(self.W / 3, 0, self.W * 2 / 3, px(110)) end

function Home:tapped(what, arg)
    if what == "tick" then
        if self.picked > self.today then return end
        Store.setDone(arg, self.picked, not Store.isDone(arg, self.picked))
        self:refreshList()
    elseif what == "day" then
        self.picked, self.first = arg, 1
        self.year, self.month = Store.parse(arg)
        self:refreshList()
    elseif what == "step" then self:turn(arg)
    elseif what == "more" then
        self.first = self.first + arg
        self:refreshList()
    elseif what == "add" then self:ask()
    elseif what == "month" then self.app:go("month", { year = self.year, month = self.month }) end
end

function Home:held(what, arg)
    if what ~= "tick" then return end
    UIManager:show(require("ui/widget/confirmbox"):new{ text = Store.things[arg].text, ok_text = _("Remove"),
        ok_callback = function() Store.remove(arg); self:refreshList() end })
end

function Home:turn(step)
    if self.look.step then
        self.picked, self.first = self.look.step(self, step), 1
        self.year, self.month = Store.parse(self.picked)
        return self:refresh()
    end
    local t = os.date("*t", stamp(self.year, self.month + step, 1))
    self.year, self.month, self.first = t.year, t.month, 1
    local ty, tm = Store.parse(self.today)
    self.picked = (t.year == ty and t.month == tm) and self.today or string.format("%04d-%02d-01", t.year, t.month)
    self:refresh()
end
function Home:swiped(way) if way == "west" then self:turn(1) elseif way == "east" then self:turn(-1) end end

function Home:ask()
    local dialog
    local function add(kind)
        local text = dialog:getInputText():gsub("^%s+", ""):gsub("%s+$", "")
        UIManager:close(dialog)
        if text ~= "" then Store.add(text, kind, kind == "habit" and self.today or self.picked) end
        self:refreshList()
    end
    dialog = InputDialog:new{ title = _("Add"), buttons = { {
        { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
        { text = _("Every day"), callback = function() add("habit") end },
        { text = _("Once"), is_enter_default = true, callback = function() add("todo") end },
    } } }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return Home
