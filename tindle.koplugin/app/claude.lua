-- How much of your Claude plan is used up. The numbers come from your computer by way of your website;
-- what's shown is the last that arrived, and it only looks for newer ones when you ask or are online.
local Live = require("tindle/live")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Claude = Page:extend{ place = "claude" }

function Claude:setup()
    self.data = Store.file:readSetting("claude")
    if Live.ready() and Live.online() then Safe.later(0.3, "Claude", function() if self.bb then self:ask() end end) end
end
function Claude:onCloseWidget() self.left = true; Live.rest(); Page.onCloseWidget(self) end

function Claude:ask()
    if self.asking then return end
    self.asking = true
    self:refresh(0, self.foot or 0, self.W, px(110))
    Live.ask("GET", "claude", nil, function(data, why)
        Live.rest()
        self.asking = false
        if data and not data.error then self.data, self.why = data, nil; Store.keep("claude", data)
        else self.why = why == "website" and _("Connect your website first, from More.") or why == "wifi" and _("Couldn't join Wi-Fi.") or data and data.error or _("Couldn't reach your website.") end
        if not self.left then self:refresh() end
    end)
end

local function short(n)
    n = tonumber(n) or 0
    return n >= 1e6 and string.format("%.1f M", n / 1e6) or n >= 1000 and math.floor(n / 1000 + 0.5) .. " K" or tostring(math.floor(n))
end
local function ago(t)
    local s = math.max(0, os.time() - (tonumber(t) or 0))
    if s < 5400 then return math.max(1, math.floor(s / 60 + 0.5)) .. " " .. _("min ago") end
    return s < 129600 and math.floor(s / 3600 + 0.5) .. " " .. _("h ago") or math.floor(s / 86400 + 0.5) .. " " .. _("days ago")
end
local function starts(t)
    if not tonumber(t) then return "" end
    local day = Store.day(t) == Store.today() and "" or os.date("%A", t) .. " "
    return _("Starts over") .. " " .. day .. Page.clock(os.date("%H:%M", t))
end

function Claude:window(title, w, y)
    local W, M = self.W, self.M
    self:text(title, M, y + px(50), 42, { face = "display" })
    -- A window that has started over since is empty again.
    local over = w and tonumber(w.resets) and w.resets <= os.time()
    local used = w and tonumber(w.used) and (over and 0 or math.max(0, math.min(100, w.used)))
    self:text(used and math.floor(used + 0.5) .. "%" or _("Not known"), W - M, y + px(50), 42, { face = "display", align = "right", color = not used and self.GREY })
    self:rect(M, y + px(74), W - 2 * M, px(44), self.MIST, 22)
    if used and used > 0 then self:rect(M, y + px(74), math.max(px(44), (W - 2 * M) * used / 100), px(44), used >= 80 and self.INK or self.GREY, 22) end
    self:text(over and _("It has started over since") or starts(w and w.resets), M, y + px(160), 30, { color = self.GREY })
    return y + px(196)
end

function Claude:compose()
    local W, M, d = self.W, self.M, self.data
    self:traveller(self:header(_("Claude"), "claude", 191, px(262), self:via(), { moon = { 0.56, 62, 36 } }), 0.78)
    local y = px(286)
    self.foot = self.H - Page.NAV - px(104)
    if type(d) ~= "table" or not d.at then
        self:icon("i-claude", W / 2, px(520), 180, 0x66)
        self:para(_("Nothing has arrived yet. On your website, the Kindle page under What's on it shows how to connect your computer. After that, tap Look now."), M + px(80), px(680), W - 2 * M - px(160), 42, { align = "center", color = self.GREY })
    else
        y = self:window(_("This session"), type(d.five) == "table" and d.five or nil, y)
        y = self:window(_("This week"), type(d.week) == "table" and d.week or nil, y)
        -- A bar for each of the last seven days.
        local days, most = {}, 0
        for _i, one in ipairs(type(d.days) == "table" and d.days or {}) do days[one.day or ""] = tonumber(one.tokens) or 0 end
        for i = 0, 6 do most = math.max(most, days[Store.shift(Store.today(), -i)] or 0) end
        self:text(_("Tokens a day"), M, y + px(50), 42, { face = "display" })
        local w, floor = (W - 2 * M - 6 * px(16)) / 7, y + px(420)
        for i = 0, 6 do
            local day = Store.shift(Store.today(), i - 6)
            local n, x = days[day] or 0, M + i * (w + px(16))
            local h = most > 0 and n > 0 and math.max(px(10), px(250) * n / most) or px(6)
            self:rect(x, floor - h, w, h, n > 0 and (i == 6 and self.SLATE or self.PALE) or self.MIST, 10)
            if n > 0 then self:text(short(n), x + w / 2, floor - h - px(12), 26, { align = "center", color = self.GREY }) end
            local py, pm, pd = Store.parse(day)
            self:text(os.date("%a", os.time{ year = py, month = pm, day = pd, hour = 12 }), x + w / 2, floor + px(40), 28, { align = "center", color = self.GREY })
        end
        y = floor + px(84)
        for i, m in ipairs(type(d.models) == "table" and d.models or {}) do
            if i <= 3 and y + px(56) < self.foot then
                self:text(tostring(m.name or ""), M, y + px(36), 34, { width = W * 0.6 })
                self:text(short(m.tokens), W - M, y + px(36), 34, { align = "right", color = self.GREY })
                y = y + px(56)
            end
        end
    end
    self:text(self.asking and _("Looking") or self.why or d and d.at and _("From your computer") .. ", " .. ago(d.at) or "", M, self.foot + px(60), 32, { color = self.GREY, width = W * 0.62 })
    self:text(_("Look now"), W - M, self.foot + px(60), 36, { align = "right" })
    self:hit(W * 0.66, self.foot, W * 0.34, px(100), "look")
end
function Claude:tapped() self:ask() end

return Claude
