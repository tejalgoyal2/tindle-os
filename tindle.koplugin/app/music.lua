-- What's playing on your phone or computer, and the buttons for it. The Kindle makes no sound itself: it
-- asks your website, and the website asks Spotify. Nothing is looked up unless this page is open.
local UIManager = require("ui/uimanager")
local Live = require("tindle/live")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local _ = require("gettext")
local px = Page.px

local Music = Page:extend{ place = "music" }
local WHY = { wifi = _("Couldn't join Wi-Fi."), offline = _("Couldn't reach your website."), website = _("Connect your website first, from More.") }

function Music:setup()
    self.again = Safe.wrap("music", function() self:ask() end)
    Safe.later(0.3, "music", function() if self.bb then self:ask() end end)
end
function Music:onCloseWidget()
    self.left = true
    UIManager:unschedule(self.again)
    Live.rest()
    Page.onCloseWidget(self)
end

function Music:ask(does)
    if self.asking then return end
    self.asking, self.doing = true, does
    UIManager:unschedule(self.again)
    self:refresh()
    Live.ask(does and "POST" or "GET", "music", does and { ["do"] = does } or nil, function(now, why)
        self.asking, self.doing = false, nil
        if self.left then return end
        if now then
            self.now, self.why, self.when = now, now.error, os.time()
            -- Look again when this song should be over, instead of asking all the time.
            local left = now.playing and tonumber(now.long) and tonumber(now.at) and now.long - now.at or nil
            if left then UIManager:scheduleIn(math.max(20, left + 3), self.again) end
        else self.why = WHY[why] or WHY.offline end
        self:refresh()
    end)
end

local function clock(s) s = math.max(0, math.floor(tonumber(s) or 0)); return string.format("%d:%02d", math.floor(s / 60), s % 60) end

function Music:compose()
    local W, M, now = self.W, self.M, self.now
    self:traveller(self:header(_("Music"), "music", 173, px(262), self:via(), { moon = { 0.56, 62, 36 } }), 0.78)
    local y = px(300)
    self:rect(M, y, W - 2 * M, px(620), self.MIST, 40)
    local playing = now and now.title and now.title ~= ""
    self:icon("i-music", W / 2, y + px(130), 150, 0x55)
    if playing then
        self:text(now.title, W / 2, y + px(320), 62, { face = "display", align = "center", width = W - 2 * M - px(80) })
        self:text(now.artist or "", W / 2, y + px(388), 42, { align = "center", width = W - 2 * M - px(80) })
        self:text(now.album or "", W / 2, y + px(440), 32, { align = "center", color = self.GREY, width = W - 2 * M - px(80) })
        local long, at = tonumber(now.long) or 0, tonumber(now.at) or 0
        if long > 0 then
            local x, w = M + px(60), W - 2 * M - px(120)
            self:rect(x, y + px(500), w, px(10), self.PALE, 5)
            self:rect(x, y + px(500), math.max(px(10), w * math.min(1, at / long)), px(10), self.SLATE, 5)
            self:text(clock(at), x, y + px(560), 30, { color = self.GREY })
            self:text(clock(long), x + w, y + px(560), 30, { align = "right", color = self.GREY })
        end
    else
        local text = self.why or self.asking and _("Asking what's playing") or now and not now.linked and _("Connect Spotify on your website first: the Kindle page, under What's on it.")
            or now and _("Nothing is playing. Start something on your phone or computer, then it can be controlled from here.") or ""
        self:para(text, M + px(70), y + px(270), W - 2 * M - px(140), 42, { align = "center", back = self.MIST, color = self.GREY })
    end
    y = y + px(660)
    -- Big enough to hit without looking.
    local list, w = { { "i-prev", "prev" }, { now and now.playing and "i-pause" or "i-play", now and now.playing and "pause" or "play" }, { "i-next", "next" } }, (W - 2 * M - px(48)) / 3
    for i, b in ipairs(list) do
        local x, dark = M + (i - 1) * (w + px(24)), i == 2
        self:rect(x, y, w, px(210), (dark or self.doing == b[2]) and self.SLATE or self.MIST, 40)
        self:icon(b[1], x + w / 2, y + px(105), 100, (dark or self.doing == b[2]) and 255 or 0x33)
        self:hit(x, y, w, px(210), "do", b[2])
    end
    y = y + px(240)
    local half = (W - 2 * M - px(24)) / 2
    self:button(_("Quieter"), M, y, half, px(100), "do", "quieter", false, "i-minus")
    self:button(_("Louder"), M + half + px(24), y, half, px(100), "do", "louder", false, "i-plus")
    local note = self.asking and _("One moment") or playing and self.why or now and now.device and now.device ~= "" and _("On") .. " " .. now.device .. (tonumber(now.volume) and ", " .. math.floor(now.volume) .. "%" or "") or ""
    self:text(note, M, y + px(156), 32, { color = self.GREY, width = W * 0.6 })
    self:text(_("Look again"), W - M, y + px(156), 32, { align = "right", color = self.GREY })
    self:hit(W * 0.66, y + px(108), W * 0.34, px(80), "look")
end

function Music:tapped(what, arg) if what == "do" then self:ask(arg) else self:ask() end end

return Music
