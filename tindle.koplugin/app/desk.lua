-- Desk clock: plugged in and propped up, the Kindle stays awake with the time in the sky over your
-- month. The sky changes with the hours; only the time itself is redrawn each minute.
local Device = require("device")
local UIManager = require("ui/uimanager")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Sleep = require("tindle/sleep")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Desk = Page:extend{}

local function awake(yes)
    if Device:isKindle() then os.execute("lipc-set-prop com.lab126.powerd preventScreenSaver " .. (yes and 1 or 0)) end
end

function Desk:setup()
    awake(true)
    self.tick = function()
        self.minutes = (self.minutes or 0) + 1
        -- A full redraw each hour clears what e-ink leaves behind, and lets the sky move on.
        if self.minutes % 60 == 0 then self:refresh() else self:refresh(0, px(90), self.W, px(560)) end
        UIManager:scheduleIn(61 - tonumber(os.date("%S")), self.tick)
    end
    self.tick = Safe.wrap("desk clock", self.tick)
    UIManager:scheduleIn(61 - tonumber(os.date("%S")), self.tick)
end

function Desk:compose()
    local land = Sleep.valley(self, "desk", px(850))
    local ink = Scene.ink(land.hour, land.look)
    self:text((os.date("%I:%M"):gsub("^0", "")), self.M - px(14), px(400), 380, { face = "display", color = ink })
    self:text((os.date("%A %d %B"):gsub(" 0", " ")), self.M, px(500), 54, { color = ink })
    local today, now, next_up, left = Store.today(), os.date("%H:%M"), nil, 0
    for _i, t in ipairs(Store.list(today)) do
        if t.time and t.time >= now and not next_up and (t.kind == "event" or not Store.isDone(t.id, today)) then next_up = t end
        if t.kind ~= "event" and not Store.isDone(t.id, today) then left = left + 1 end
    end
    local line = next_up and next_up.time .. "  " .. next_up.text or left == 0 and _("Nothing left for today.") or left .. " " .. _("left today")
    self:text(line, self.M, px(580), 44, { color = ink, width = self.W - 2 * self.M })
end

function Desk:onTap() self.app:go("more") return true end
function Desk:onSwipe() self.app:go("more") return true end
function Desk:onCloseWidget()
    UIManager:unschedule(self.tick)
    awake(false)
    Page.onCloseWidget(self)
end

return Desk
