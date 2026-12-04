-- Today: the month as a valley you walk through, what there is to do, and the book you're in.
local Device = require("device")
local Geom = require("ui/geometry")
local InputDialog = require("ui/widget/inputdialog")
local UIManager = require("ui/uimanager")
local ffiutil = require("ffi/util")
local Looks = require("tindle/looks")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Home = Page:extend{ place = "home" }
local FIRST, ROW = px(420), px(74)

function Home:setup() self:goToday() end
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
    if look.paper then hour = "day" end -- paper is paper, whatever the time
    local pitch, dark = px(weeks > 5 and 106 or weeks < 5 and 146 or 124), hour == "night" or hour == "dusk"
    local ty, tm, td = Store.parse(Store.today())
    local ahead = year * 12 + month - ty * 12 - tm
    return { W = W, M = px(48), H = FIRST + weeks * pitch + px(4), year = year, month = month, weeks = weeks, first = FIRST, pitch = pitch, hour = hour, lead = lead, days = days, look = look.name,
        upto = look.paper and (ahead < 0 and days or ahead > 0 and 0 or td - 1) or nil, now = ahead == 0, -- how many days are behind you
        cold = month > 10 or month < 4, moon = dark and Scene.moon(os.time()) or nil, moon_x = math.floor(W * 0.7), moon_y = px(dark and 160 or 150), moon_r = px(dark and 52 or 42) }
end

function Home:compose()
    self.plot = Home.view(self.W, self.year, self.month, Scene.hour(tonumber(os.date("%H"))))
    self.plot.clean = (Store.settings.calendar or {}).trees ~= true
    self.col, self.under = (self.W - 2 * self.M) / 7, self.plot.H
    self.plot.crests = Scene.paint(self.bb, self.plot, "today")
    self.look, self.hour = Looks.get(self.plot.look), self.plot.hour
    for d = 1, self.plot.days do self:day(string.format("%04d-%02d-%02d", self.year, self.month, d), d) end
    self:sky()
    self:list(self.under, self:reading())
end

-- Where a day is: its left edge, how wide it is, and which hill it's on.
function Home:spot(d)
    local slot = self.plot.lead + d - 1
    return self.M + slot % 7 * self.col, self.col, math.floor(slot / 7) + 1
end

function Home:day(day, d)
    local now, picked = day == self.today, day == self.picked
    if self.look.paper then
        self.look.day(self, self.plot, d, now, picked)
        local x, y = self.look.cell(self.plot, d)
        self:hit(x, y, self.col, self.plot.pitch, "day", day)
        return
    end
    local x, w, week = self:spot(d)
    self.plot.hold = self.growing == day
    local last = Scene.day(self.bb, self.plot, day, x, w, week)
    if self.growing == day then self.sapling = last end
    -- The number rides on its hill.
    local nx = x + w * 0.24
    local ny = self.plot.crests[week][math.floor(nx)] + px(62)
    if now then self:rect(nx - px(31), ny - px(43), px(62), px(62), self.INK, 31)
    elseif picked then self:frame(nx - px(31), ny - px(43), px(62), px(62), 3, 31, self.INK) end
    self:text(tostring(d), nx, ny, 36, { face = "display", align = "center", color = now and self.WHITE or self.INK })
    self:hit(x, FIRST + (week - 1) * self.plot.pitch - px(30), w, self.plot.pitch, "day", day)
end

function Home:sky()
    local W, M, ink = self.W, self.M, Scene.ink(self.hour, self.plot.look)
    local tone = ink.a
    self:text(os.date("%A ") .. tonumber(os.date("%d")), M, px(66), 36, { color = ink })
    -- Up here is only what a glance is for: how full it is, or what it's busy with.
    local power, busy = Device:getPowerDevice(), self.app:busy()
    local full = tonumber(power:getCapacity()) or 0
    if busy then self:text(busy, W - M, px(66), 34, { align = "right", color = ink })
    else
        self:frame(W - M - px(52), px(38), px(46), px(28), 3, 6, ink)
        self:rect(W - M - px(4), px(46), px(5), px(12), ink)
        self:rect(W - M - px(46), px(44), px(34) * full / 100, px(16), ink)
        self:text(full .. "%", W - M - px(66), px(66), 34, { align = "right", color = ink })
    end
    self:hit(W - px(300), 0, px(300), px(100), "power")
    self:text(os.date("%b %Y", stamp(self.year, self.month, 1)):upper(), M - px(4), px(196), 112, { face = "display", color = ink })
    self:icon("i-left", W - M - px(118), px(168), 44, tone)
    self:icon("i-right", W - M - px(20), px(168), 44, tone)
    self:hit(W - M - px(180), px(112), px(110), px(120), "step", -1)
    self:hit(W - M - px(70), px(112), px(70) + M, px(120), "step", 1)
    for i = 1, 7 do self:text(os.date("%a", stamp(2023, 1, i)), M + (i - 1) * self.col + self.col * (self.look.paper and 0.5 or 0.24), px(self.look.paper and 356 or 258), 27, { align = "center", color = ink }) end
end

-- The book you're in: one quiet line above the places.
function Home:reading()
    local W, M, book = self.W, self.M, self.app:currentBook()
    local h = px(104)
    local y = self.H - Page.NAV - h - px(18)
    self:rect(M, y, W - 2 * M, h, self.MIST, 26)
    self:icon("i-book", M + px(56), y + h / 2, 50)
    local x, right = M + px(108), W - M - px(36)
    if not book then
        self:text(_("Choose something to read"), x, y + px(66), 40)
        self:hit(M, y, W - 2 * M, h, "go", "shelves")
        return y - px(6)
    end
    local pw = self:text(book.note, right, y + px(66), 38, { align = "right" })
    local title = book.title:match("^(.-):%s") or book.title
    self:text(title, x, y + px(52), 40, { face = "display", width = right - pw - px(30) - x })
    self:rect(x, y + px(74), right - pw - px(30) - x, px(7), self.PALE, 3)
    self:rect(x, y + px(74), (right - pw - px(30) - x) * (book.read or 0), px(7), self.INK, 3)
    self:hit(M, y, W - 2 * M, h, "read", book.file)
    return y - px(6)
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
        local note = t.time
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
function Home:refreshList() self:refresh(0, px(300), self.W, self.H - Page.NAV - px(300)) end
function Home:refreshStatus() self:refresh(self.W / 2, 0, self.W / 2, px(110)) end

-- Something got done, so a tree comes up. E-ink can't glide, but it can take three quick steps.
function Home:grow()
    self.growing, self.sapling = self.picked, nil
    self:refreshList()
    UIManager:forceRePaint()
    local t = self.sapling
    self.growing = nil
    if t then
        local full = t[4]
        local r = Geom:new{ x = math.floor(t[2] - full / 2), y = math.floor(t[3] - full), w = math.floor(full), h = math.floor(full) }
        for i, part in ipairs{ 0.35, 0.7, 1 } do
            t[4] = full * part
            Scene.stand(self.bb, unpack(t))
            UIManager:setDirty(self, function() return i < 3 and "fast" or "ui", r end)
            UIManager:forceRePaint()
            if i < 3 then ffiutil.usleep(110000) end
        end
    end
    self.bb:free() -- the next time it's needed it is drawn whole again
    self.bb = nil
end

function Home:tapped(what, arg)
    if what == "tick" then
        if self.picked > self.today then return end
        local done = not Store.isDone(arg, self.picked)
        Store.setDone(arg, self.picked, done)
        if done and self.picked:sub(1, 7) == string.format("%04d-%02d", self.year, self.month) and not self.plot.clean and not self.look.paper then self:grow() else self:refreshList() end
    elseif what == "day" then
        self.picked, self.first = arg, 1
        self:refreshList()
    elseif what == "step" then self:turn(arg)
    elseif what == "more" then
        self.first = self.first + arg
        self:refreshList()
    elseif what == "add" then self:ask()
    elseif what == "read" then self.app:openBook(arg)
    elseif what == "power" then self.app:go("setup", { what = "system" }) end
end

function Home:held(what, arg)
    if what ~= "tick" then return end
    UIManager:show(require("ui/widget/confirmbox"):new{ text = Store.things[arg].text, ok_text = _("Remove"),
        ok_callback = function() Store.remove(arg); self:refreshList() end })
end

function Home:turn(step)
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
