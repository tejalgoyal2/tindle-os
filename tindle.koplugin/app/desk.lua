-- Desk clock: propped up, the Kindle stays awake with the time in the sky over your month. The sky changes with
-- the hours; only the time itself is redrawn each minute. It stands upright or on either long side: the drawing
-- in the corner turns it. On the battery it goes on until that is nearly empty.
local Device = require("device")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Clock = require("tindle/clock")
local Light = require("tindle/light")
local Page = require("tindle/page")
local Power = require("tindle/power")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Sleep = require("tindle/sleep")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Desk = Page:extend{}
local LOW = 12 -- percent: from here on it may fall asleep like any other page

function Desk:setup()
    self:stand(math.floor(tonumber(Store.file:readSetting("desk_side")) or 0) % 3)
    self.tick = Safe.wrap("desk clock", function()
        Clock.set()
        self:hold()
        local hour = os.date("%d %H")
        if hour ~= self.hour then
            -- A whole, flashing redraw each hour clears what e-ink leaves behind. The sky moves on with it, and at
            -- midnight the day does. Standing here for days, this is also when it looks for news.
            self.hour = hour
            Light.evening()
            self:again(0, 0, self.W, self.H, "full")
            self.app:daily()
        else self:again(0, px(90), self.W, self.side == 0 and px(560) or px(470)) end
        self:minute()
    end)
    self.hour = os.date("%d %H")
    self:hold()
end
-- Awake while it's plugged in, or as long as there's enough left.
function Desk:hold()
    local power = Device:getPowerDevice()
    self.full = not power:isCharging() and (tonumber(power:getCapacity()) or 0) or nil
    Power.awake("desk", not self.full or self.full > LOW)
end
-- The next whole minute, by the clock and not by counting: after a nap it's right again at once.
function Desk:minute()
    UIManager:unschedule(self.tick)
    UIManager:scheduleIn(60.5 - os.time() % 60, self.tick)
end
function Desk:still() if self.tick then UIManager:unschedule(self.tick) end end

function Desk:compose()
    local wide = self.side ~= 0
    -- The mountains stay below what's written.
    local land = Sleep.valley(self, "desk", px(wide and 700 or 850), nil, { tall = wide and 0.55 or 1, quiet = px(600), moon_x = math.floor(self.W * (wide and 0.85 or 0.76)), moon_y = px(wide and 330 or 690), moon_r = px(wide and 72 or 58) })
    local ink = Scene.ink(land.hour, land.look)
    self:text((Page.clock(os.date("%H:%M")):gsub(" .M$", "")), self.M - px(14), px(wide and 340 or 400), wide and 330 or 380, { face = "display", color = ink })
    self:text((os.date("%A %d %B"):gsub(" 0", " ")), self.M, px(wide and 430 or 500), 54, { color = ink })
    local today, now, next_up, left = Store.today(), os.date("%H:%M"), nil, 0
    for _i, t in ipairs(Store.list(today)) do
        if t.time and t.time >= now and not next_up and (t.kind == "event" or not Store.isDone(t.id, today)) then next_up = t end
        if t.kind ~= "event" and not Store.isDone(t.id, today) then left = left + 1 end
    end
    local line = next_up and Page.clock(next_up.time) .. "  " .. next_up.text or left == 0 and _("Nothing left for today.") or left .. " " .. _("left today")
    self:text(line, self.M, px(wide and 500 or 580), 44, { color = ink, width = self.W - 2 * self.M })
    self:icon("i-turn", self.W - px(70), px(66), 56, ink.a)
    if self.full then self:text(self.full > LOW and self.full .. "%, " .. _("on the battery") or self.full .. "%, " .. _("so it may fall asleep now"), self.M, px(76), 32, { color = ink }) end
end

-- Draw again; of the screen, only where this part of the page ended up.
function Desk:again(x, y, w, h, how)
    x, y, w, h = self:where(x, y, w, h)
    if self.bb then self.bb:free(); self.bb = nil end
    local part = Geom:new{ x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
    UIManager:setDirty(self, function() return how or "ui", part end)
end
function Desk:refresh() self:again(0, 0, self.W, self.H) end
function Desk:onShow()
    UIManager:setDirty(self, function() return "full", self.dimen end)
    self:minute()
    return true
end

function Desk:onTap(_arg, ges)
    Safe.call("the desk clock", function()
        local x, y = self:finger(ges.pos.x, ges.pos.y)
        if x < self.W - px(190) or y > px(190) then return self.app:go("more") end
        self:stand((self.side + 1) % 3)
        Store.keep("desk_side", self.side)
        self:refresh()
    end)
    return true
end
function Desk:onSwipe(_arg, ges)
    local what = self.side == 0 and Light.edge(ges)
    if what then Light.along(what, ges.direction == "north", ges.distance) else self.app:go("more") end
    return true
end
function Desk:onCloseWidget()
    Power.awake("desk", false)
    Page.onCloseWidget(self)
end

return Desk
