-- All the puzzles on one page, each with how it stands today.
local Page = require("tindle/page")
local Puzzle = require("tindle/puzzle")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local px = Page.px

local Puzzles = Page:extend{ place = "puzzles", start = nil }
local GAMES = { { "sudoku", _("Sudoku") }, { "camp", _("Campsite") }, { "sunmoon", _("Day and night") }, { "letters", _("Five letters") }, { "twins", _("Pairs") } }

-- Looked at without loading the puzzles themselves.
local function state(key, today)
    local g, st = Store.file:readSetting(key), Puzzle.stats(key)
    if type(g) == "table" and type(g.level) == "number" and not g.done then return _("In the middle of one") end
    local run = Puzzle.streak(st.days, today)
    local text = (st.days[today] or st.last == today) and _("Done for today") or _("Today's is waiting")
    if run > 0 then text = text .. ", " .. Puzzle.inRow(run) end
    return text
end

-- A small picture of each, s across.
function Puzzles:sketch(key, x, y, s)
    self:rect(x, y, s, s, self.WHITE, 20)
    if key == "sudoku" then
        local c = math.floor((s - px(16)) / 9)
        for k = 0, 80 do
            local filled = (k * 37 + 11) % 81 < 34
            self:rect(x + px(8) + k % 9 * c, y + px(8) + math.floor(k / 9) * c, c - px(3), c - px(3), filled and (k % 7 == 0 and self.GREY or self.PALE) or self.MIST, 3)
        end
    elseif key == "camp" then
        Scene.stand(self.bb, "pine", x + s * 0.3, y + s * 0.86, math.floor(s * 0.74), 0x55, 0xFF)
        Scene.stand(self.bb, "p-tent", x + s * 0.66, y + s * 0.86, math.floor(s * 0.4), 0x11, 0xFF)
    elseif key == "sunmoon" then
        Scene.stand(self.bb, "p-sun", x + s * 0.34, y + s * 0.6, math.floor(s * 0.5), 0x11, 0xFF)
        Scene.stand(self.bb, "p-moon", x + s * 0.67, y + s * 0.88, math.floor(s * 0.46), 0x11, 0xFF)
    elseif key == "letters" then
        local c = math.floor((s - px(32)) / 3)
        for i, tone in ipairs{ 0x44, 0xAA, 0xDD } do
            local cx, cy = x + px(8) + (i - 1) * (c + px(8)), math.floor(y + (s - c) / 2)
            self:rect(cx, cy, c, c, Blitbuffer.Color8(tone), 8)
            self:text(("ABC"):sub(i, i), cx + c / 2, cy + c / 2 + px(12), 34, { face = "display", align = "center", color = i == 1 and self.WHITE })
        end
    else
        local w, h = math.floor((s - px(24)) / 2), math.floor(s * 0.76)
        local top = math.floor(y + (s - h) / 2)
        self:rect(x + px(8), top, w, h, self.DIM, 12)
        self:frame(x + px(16) + w, top, w, h, 3, 12)
        Scene.stand(self.bb, "d-star", x + px(16) + w * 1.5, top + math.floor((h + w * 0.7) / 2), math.floor(w * 0.7), 0x22, 0xFF)
    end
end

function Puzzles:compose()
    local W, M, today = self.W, self.M, Store.today()
    local land = self:header(_("Puzzles"), "puzzles", 151, px(262), self:via(), { moon = { 0.72, 62, 36 } })
    for i, at in ipairs{ 0.6, 0.66, 0.93 } do self:plant(land, Scene.tree("todo", os.date("*t").month), at, 50 + i * 6, 1 + i % 2, 0x66, i == 2) end
    local y, gap = px(282), px(18)
    local h = math.min(px(236), math.floor((self.H - Page.NAV - px(14) - y - (#GAMES - 1) * gap) / #GAMES))
    for _i, game in ipairs(GAMES) do
        self:rect(M, y, W - 2 * M, h, self.MIST, 36)
        local s = math.min(h - px(40), px(168))
        self:sketch(game[1], M + px(32), math.floor(y + (h - s) / 2), s)
        self:text(game[2], M + px(240), y + h / 2 - px(2), 56, { face = "display", width = W - 2 * M - px(340) })
        self:text(state(game[1], today), M + px(240), y + h / 2 + px(52), 34, { color = self.GREY, width = W - 2 * M - px(340) })
        self:icon("i-right", W - M - px(56), y + h / 2, 48, 0x55)
        self:hit(M, y, W - 2 * M, h, "open", game[1])
        y = y + h + gap
    end
end

function Puzzles:tapped(what, arg)
    if what == "open" then self.app:go(arg) end
end

return Puzzles
