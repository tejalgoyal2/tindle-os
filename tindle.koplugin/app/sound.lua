-- One sound: where the tongue goes, words to say, and the pairs people mix up.
local Page = require("tindle/page")
local Words = require("tindle/words")
local _ = require("gettext")
local px = Page.px

local Sound = Page:extend{ place = "words", deep = true, id = nil, from = 1 }

function Sound:setup()
    self.list = Words.data("sounds")
    for i, s in ipairs(self.list) do if s.id == self.id then self.at = i end end
    self.at = self.at or 1
end

function Sound:compose()
    local s, W, M = self.list[self.at], self.W, self.M
    if not s then return end
    self:header(s.name, "words", 113, px(262), _("Sounds"), {})
    local y = px(286)
    self:rect(M, y, px(380), px(380), self.MIST, 40)
    self:icon("m-" .. s.mouth, M + px(190), y + px(190), 320, 0x22)
    self:para(s.how, M + px(420), y, W - 2 * M - px(420), 38, { line = 0.3, height = px(390) })
    y = y + px(430)
    local cols, h = 2, px(108)
    local w = (W - 2 * M - px(20)) / cols
    for i, x in ipairs(s.words) do
        local cx, cy = M + (i - 1) % cols * (w + px(20)), y + math.floor((i - 1) / cols) * h
        self:text(x.w, cx, cy + px(46), 46, { face = "display", width = w })
        Words.said(self, x.say, cx, cy + px(86), 34, w)
    end
    y = y + math.ceil(#s.words / cols) * h + px(14)
    if s.pairs then
        self:text(_("Not the same"), M, y + px(34), 32, { color = self.GREY })
        y = y + px(52)
        local x = M
        for _i, p in ipairs(s.pairs) do
            local text = p[1] .. " / " .. p[2]
            local pw = self:text(text, 0, 0, 36, { measure = true }) + px(48)
            if x + pw > W - M then x, y = M, y + px(80) end
            self:rect(x, y, pw, px(68), self.MIST, 34)
            self:text(text, x + px(24), y + px(46), 36)
            x = x + pw + px(14)
        end
        y = y + px(92)
    end
    local bottom = self.H - Page.NAV - px(76)
    if s.note and y < bottom - px(80) then
        self:icon("i-bulb", M + px(26), y + px(40), 52, 0x44)
        self:para(s.note, M + px(76), y + px(10), W - 2 * M - px(76), 36, { color = self.GREY, line = 0.25, height = bottom - y - px(10) })
    end
    self:icon("i-left", M + px(20), bottom + px(40), 44, self.at > 1 and 0x33 or 0xCC); self:hit(0, bottom, W / 3, px(80), "turn", -1)
    self:text(self.at .. " " .. _("of") .. " " .. #self.list, W / 2, bottom + px(52), 34, { align = "center", color = self.GREY })
    self:icon("i-right", W - M - px(20), bottom + px(40), 44, self.at < #self.list and 0x33 or 0xCC); self:hit(W * 2 / 3, bottom, W / 3, px(80), "turn", 1)
end

function Sound:tapped(_what, by)
    if not self.list[self.at + by] then return end
    self.at = self.at + by
    self:refresh()
end
function Sound:swiped(way) if way == "west" then self:tapped("turn", 1) elseif way == "east" then self:tapped("turn", -1) end end
function Sound:back() self.app:go("words", { tab = "sounds", from = self.from }) end

return Sound
