-- Focus: the walker sets out on the left and arrives when the time is over. He takes one step a minute,
-- and nothing else on the page moves.
local UIManager = require("ui/uimanager")
local Page = require("tindle/page")
local Prefs = require("tindle/prefs")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local Timer = require("tindle/timer")
local _ = require("gettext")
local px = Page.px

local Focus = Page:extend{ place = "focus" }
local SKY = px(860)

function Focus:setup()
    self.tick = Safe.wrap("the focus page", function() self:refresh(0, px(110), self.W, SKY - px(110)); self:wait() end)
    self:wait()
end
-- Once a minute, on the minute, and only while something is running.
function Focus:wait()
    UIManager:unschedule(self.tick)
    local t, left = Timer.now()
    if t and left > 0 then UIManager:scheduleIn((left - 1) % 60 + 1.5, self.tick) end
end
-- The timer is over, or something new began.
function Focus:changed() self:wait(); self:refresh() end
function Focus:onCloseWidget() UIManager:unschedule(self.tick); Page.onCloseWidget(self) end

-- What's still open today, to work on.
local function open()
    local out, today = {}, Store.today()
    for _i, t in ipairs(Store.list(today)) do if t.kind ~= "event" and not Store.isDone(t.id, today) then out[#out + 1] = t.text end end
    return out
end

function Focus:compose()
    local W, M, t, left = self.W, self.M, Timer.now()
    local land = self:land(SKY, "focus", 211, { weeks = 3, low = 330, pitch = 92, tall = 1.1, melt = 60, moon = { 0.78, 190, 52 } })
    local from = self:via()
    if from then self:crumb(from) end
    local work, rest = Timer.plan()
    local resting = t and t.kind == "rest"
    local minutes = t and math.max(0, math.ceil(left / 60)) or work
    self:text(resting and _("Take a break") or t and _("Focus") or _("Ready when you are"), M, px(170), 60, { face = "display", color = self.SKY })
    local w = self:text(tostring(minutes), M - px(10), px(436), 300, { face = "display", color = self.SKY })
    self:text(minutes == 1 and _("minute") or _("minutes"), M + w + px(20), px(436), 54, { color = self.SKY })
    -- The way he still has to go.
    local ridge, done = land.crests[2], t and 1 - math.max(0, left) / t.long or 0
    local x = W * (0.1 + 0.8 * done)
    for i = 0, 40 do
        local at = W * (0.1 + 0.8 * i / 40)
        if at > x + px(40) then Scene.round(self.bb, at, ridge[math.floor(at)] + px(8), px(7), px(7), px(4), 0xEE) end
    end
    Scene.stand(self.bb, "flag", W * 0.92, ridge[math.floor(W * 0.92)] + px(6), px(92), 0x33, 250)
    Scene.stand(self.bb, "walker", x, ridge[math.floor(x)] + px(8), px(128), 0x22, 250)

    local y = SKY + px(14)
    if t then
        self:text(resting and _("Next up") or _("Working on"), M, y + px(40), 34, { color = self.GREY })
        self:text(t.what or _("Whatever you like"), M, y + px(96), 48, { width = W - 2 * M })
        self:button(resting and _("Skip the break") or _("Stop"), M, y + px(130), W - 2 * M, px(110), "stop", nil, false, "i-close")
    else
        local list = open()
        self.choice = math.min(self.choice or 0, #list)
        local what = list[self.choice]
        self:rect(M, y + px(6), W - 2 * M, px(100), self.MIST, 28)
        self:icon("i-check", M + px(50), y + px(56), 44, 0x55)
        self:text(what or _("Whatever you like"), M + px(96), y + px(70), 40, { width = W - 2 * M - px(260), color = not what and self.GREY })
        if #list > 0 then self:text(_("Change"), W - M - px(30), y + px(70), 32, { align = "right", color = self.GREY }); self:hit(M, y, W - 2 * M, px(112), "next", #list) end
        self:button(_("Start"), M, y + px(130), W - 2 * M, px(110), "start", what, true, "i-focus")
    end
    y = y + px(276)
    self:text(_("Focus for"), M, y + px(48), 34, { color = self.GREY })
    self:chips(M + px(230), y, W - 2 * M - px(230), { { "15", 15 }, { "25", 25 }, { "45", 45 }, { "60", 60 } }, work, "work")
    y = y + px(92)
    self:text(_("Then rest"), M, y + px(48), 34, { color = self.GREY })
    self:chips(M + px(230), y, W - 2 * M - px(230), { { "5", 5 }, { "10", 10 }, { "15", 15 } }, rest, "rest")
    y = y + px(108)
    local n, seconds = Timer.today()
    self:text(n == 0 and _("Nothing yet today") or n .. " " .. _("today") .. ", " .. math.floor(seconds / 60 + 0.5) .. " " .. _("minutes"), M, y + px(44), 36)
    for i = 1, math.min(12, n) do self:rect(W - M - i * px(34), y + px(18), px(24), px(24), self.SLATE, 12) end
end

function Focus:tapped(what, arg)
    if what == "start" then Timer.start(arg); self:changed()
    elseif what == "stop" then Timer.stop(); self:changed()
    elseif what == "next" then self.choice = ((self.choice or 0) + 1) % (arg + 1); self:refresh(0, SKY, self.W, px(260))
    else Prefs.share("focus", what, arg); self:refresh() end
end

return Focus
