-- What a finger along the edge just did to the light: ten blocks beside it, for a moment. It lies on top of
-- whatever is there and never takes a touch away from it.
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local px = Page.px

local Glow = Page:extend{ toast = true, covers_fullscreen = false, what = "light", level = 0 }
local up -- the one on the screen

function Glow:init()
    Page.init(self)
    self.ges_events = {}
    self.covers_fullscreen = false
    local w, h = px(112), px(790)
    self.at = Geom:new{ x = self.what == "warmth" and self.dimen.w - w - px(150) or px(150), y = math.floor((self.dimen.h - h) / 2), w = w, h = h }
    self.W, self.H = w, h
end
function Glow:compose()
    self:rect(0, 0, self.W, self.H, self.WHITE)
    self:frame(0, 0, self.W, self.H, 4, 34, self.GREY)
    for n = 1, 10 do
        local y = self.H - px(110) - n * px(62)
        self:rect(px(24), y, self.W - px(48), px(50), n <= self.level and self.SLATE or self.PALE, 12)
    end
    self:icon(self.what == "warmth" and "i-warm" or "i-light", self.W / 2, self.H - px(62), 58, self.level > 0 and 0x22 or 0xAA)
end
function Glow:paintTo(bb)
    Safe.call("the light", function()
        if not self.bb then self:draw() end
        bb:blitFrom(self.bb, self.at.x, self.at.y, 0, 0, self.W, self.H)
    end)
end
function Glow:onShow() UIManager:setDirty(self, function() return "ui", self.at end) return true end
function Glow:onCloseWidget()
    if up == self then up = nil end
    if self.job then UIManager:unschedule(self.job); self.job = nil end
    self:wipe()
    UIManager:setDirty(nil, function() return "ui", self.at end)
end
-- It hears of everything that happens, being on top, and has no part in any of it.
function Glow:handleEvent(event)
    if event.handler == "onShow" then return self:onShow() elseif event.handler == "onCloseWidget" then return self:onCloseWidget() end
end

function Glow.show(what, level)
    if up and up.what ~= what then UIManager:close(up) end
    if up then
        up.level = level
        up:wipe()
        UIManager:setDirty(up, function() return "ui", up.at end)
        if up.job then UIManager:unschedule(up.job) end
    else
        up = Glow:new{ what = what, level = level }
        UIManager:show(up)
    end
    local it = up
    it.job = Safe.later(1.6, "the light", function() it.job = nil; if up == it then UIManager:close(it) end end)
end

return Glow
