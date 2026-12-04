-- One word, from the list of all of them.
local Page = require("tindle/page")
local Words = require("tindle/words")
local px = Page.px

local Card = Page:extend{ word = nil }

function Card:init() self.tall = px(700); Page.init(self) end
function Card:compose()
    local w, M, room = self.word, self.M, self.W - 2 * self.M
    self:text(w.w, M - px(3), px(150), 100, { face = "display", width = room })
    local y = px(240)
    if w.say then
        self:icon("i-sound", M + px(26), y - px(18), 50, 0x44)
        Words.said(self, w.say, M + px(76), y, 58, room - px(76))
        self:text(w.ipa or "", M + px(76), y + px(48), 34, { color = self.GREY })
        y = y + px(104)
    end
    if w.means then y = y + self:para(w.means:gsub("^%l", string.upper) .. ".", M, y, room, 42, { line = 0.25 }) + px(20) end
    if w.like then y = y + self:para("“" .. w.like .. "”", M, y, room, 42, { face = "read", line = 0.25 }) + px(20) end
    if w.tip and y < px(600) then self:para(w.tip, M, y, room, 36, { color = self.GREY, line = 0.25 }) end
end
function Card:tapped() end

return Card
