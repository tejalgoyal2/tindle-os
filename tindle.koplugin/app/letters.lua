-- Five letters: a word in six tries. Any five letters may be tried. The words and what they mean are
-- ours, in data/letters.json, read only while this page is up.
local json = require("json")
local util = require("util")
local on = require("tindle/on")
local Page = require("tindle/page")
local Puzzle = require("tindle/puzzle")
local Store = require("tindle/store")
local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local px = Page.px

local Letters = Puzzle:extend{ key = "letters", title = _("Five letters"), daily = _("Today's word"), hill = 149, seed = 4,
    sizes = { { _("Another one") } },
    rules = _("Guess the word in six tries. A dark tile is in the right place, a thick frame means it belongs somewhere else, and a pale one isn't in the word.") }
local KEYS = { "qwertyuiop", "asdfghjkl", "zxcvbnm" }
local RIGHT, ELSEWHERE, ABSENT = 3, 2, 1
local FIVE = "^%l%l%l%l%l$"

function Letters:setup()
    local ok, data = pcall(json.decode, util.readFromFile(on.dir .. "/data/letters.json") or "")
    self.words = ok and type(data) == "table" and type(data.words) == "table" and data.words or {}
    Puzzle.setup(self)
end

-- How each letter of a try did. Right places are claimed first, so a letter counts no more often
-- than the word has it.
function Letters.marks(word, try)
    local out, left = {}, {}
    for i = 1, 5 do
        local w = word:sub(i, i)
        if w == try:sub(i, i) then out[i] = RIGHT else left[w] = (left[w] or 0) + 1 end
    end
    for i = 1, 5 do
        local t = try:sub(i, i)
        if out[i] ~= RIGHT then
            if (left[t] or 0) > 0 then out[i], left[t] = ELSEWHERE, left[t] - 1 else out[i] = ABSENT end
        end
    end
    return out
end

-- Today's goes by the number of the day, stepping far enough that neighbours aren't alike.
function Letters:pick(daily)
    local n = #self.words
    local y, m, d = Store.parse(Store.today())
    local todays = math.floor(os.time{ year = y, month = m, day = d, hour = 12 } / 86400) * 263 % n + 1
    if daily then return todays end
    local i = math.random(n)
    return i == todays and i % n + 1 or i
end

function Letters:make(_level, daily)
    if #self.words == 0 then return end
    local w = self.words[self:pick(daily)]
    return { word = w[1], means = w[2], tries = {}, typing = "" }
end

function Letters:valid(g)
    if not (type(g.word) == "string" and g.word:match(FIVE) and type(g.means) == "string" and type(g.typing) == "string" and g.typing:match("^%l*$") and #g.typing <= 5) then return false end
    if type(g.tries) ~= "table" or #g.tries > (g.done and 6 or 5) then return false end
    for _i, t in ipairs(g.tries) do if type(t) ~= "string" or not t:match(FIVE) then return false end end
    return true
end

function Letters:score() return #self.game.tries end
local function tries(n) return n .. " " .. (n == 1 and _("try") or _("tries")) end
function Letters:shown(best) return tries(best) end

-- One word a day: once it's found, or missed, today's is over.
function Letters:choices(st, today)
    local run, over = Puzzle.streak(st.days, today), st.last == today
    local many, best = tonumber(st.solved[1]), tonumber(st.best[1])
    return {
        { 0, self.daily, over and (st.days[today] and _("Done for today") or _("A new one tomorrow")) or run > 0 and Puzzle.inRow(run) or _("A new one every day"), over },
        { 1, _("Another one"), many and best and many .. " " .. _("solved") .. ", " .. _("best") .. " " .. tries(best) or _("As many as you like") },
    }
end

-- Drawing ------------------------------------------------------------------------------------

-- A square with a letter, in the tone of how it did.
function Letters:tile(x, y, s, letter, mark)
    local r, k = 18, s / px(150)
    if mark == RIGHT then self:rect(x, y, s, s, self.SLATE, r)
    elseif mark == ELSEWHERE then
        self:rect(x, y, s, s, Blitbuffer.Color8(0xAA), r)
        self:frame(x, y, s, s, math.max(3, math.floor(11 * k)), r)
    elseif mark == ABSENT then self:rect(x, y, s, s, Blitbuffer.Color8(0xDD), r)
    elseif letter then self:frame(x, y, s, s, 5, r)
    else self:frame(x, y, s, s, 3, r, self.PALE) end
    if letter then
        self:text(letter:upper(), x + s / 2, y + s / 2 + px(30) * k, math.floor(84 * k), { face = "display", align = "center", color = mark == RIGHT and self.WHITE or mark == ABSENT and self.GREY })
    end
end

function Letters:measure()
    local kh, gap = px(118), px(12)
    local keys = self.H - Page.NAV - 3 * kh - 2 * gap - px(14)
    local tile = math.floor(math.min(px(150), (keys - px(150) - px(64) - 5 * px(14)) / 6))
    return tile, math.floor((self.W - 5 * tile - 4 * px(14)) / 2), px(146), keys, kh, gap
end

function Letters:keycap(x, y, w, h, label, size, mark)
    if mark == RIGHT then self:rect(x, y, w, h, self.SLATE, 16)
    elseif mark == ELSEWHERE then
        self:rect(x, y, w, h, Blitbuffer.Color8(0xAA), 16)
        self:frame(x, y, w, h, 9, 16)
    elseif mark == ABSENT then self:rect(x, y, w, h, Blitbuffer.Color8(0xDD), 16)
    else self:frame(x, y, w, h, 3, 16) end
    self:text(label, x + w / 2, y + h / 2 + px(17), size, { align = "center", bold = true, color = mark == RIGHT and self.WHITE or mark == ABSENT and self.GREY })
end

function Letters:board()
    local g, W = self.game, self.W
    local tile, x0, y0, top, kh, gap = self:measure()
    self:top(#g.tries .. " " .. _("of") .. " " .. 6)
    local best = {}
    for row = 1, 6 do
        local try = g.tries[row]
        local marks = try and Letters.marks(g.word, try)
        local word = try or row == #g.tries + 1 and g.typing or ""
        for i = 1, 5 do
            local ch = i <= #word and word:sub(i, i) or nil
            self:tile(x0 + (i - 1) * (tile + px(14)), y0 + (row - 1) * (tile + px(14)), tile, ch, marks and marks[i])
            if marks then best[ch] = math.max(best[ch] or 0, marks[i]) end
        end
    end
    if self.said then self:text(self.said, W / 2, top - px(22), 34, { align = "center", color = self.GREY }) end
    local edge, between = px(16), px(10)
    local kw = math.floor((W - 2 * edge - 9 * between) / 10)
    for row, letters in ipairs(KEYS) do
        local n, y = #letters, top + (row - 1) * (kh + gap)
        local x = math.floor((W - n * kw - (n - 1) * between) / 2)
        for i = 1, n do
            local ch = letters:sub(i, i)
            local kx = x + (i - 1) * (kw + between)
            self:keycap(kx, y, kw, kh, ch:upper(), 48, best[ch])
            self:hit(kx - between / 2, y - gap / 2, kw + between, kh + gap, "type", ch)
        end
        if row == 3 then
            local wide = x - between - edge
            self:keycap(edge, y, wide, kh, _("Enter"), 36)
            self:hit(0, y - gap / 2, x - between / 2, kh + gap, "enter")
            self:keycap(W - edge - wide, y, wide, kh, _("Erase"), 36)
            self:hit(W - x + between / 2, y - gap / 2, x - between / 2, kh + gap, "erase")
        end
    end
end

-- The word spelled out with its meaning, won or not.
function Letters:result(y)
    local W, M, g = self.W, self.M, self.game
    local right = g.tries[#g.tries] == g.word
    self:frame(M, y, W - 2 * M, px(300), 3, 36, self.PALE)
    self:text(right and _("Solved in") .. " " .. tries(#g.tries) or _("The word was"), W / 2, y + px(68), 48, { face = "display", align = "center" })
    local s = px(108)
    local x = math.floor((W - 5 * s - 4 * px(12)) / 2)
    for i = 1, 5 do self:tile(x + (i - 1) * (s + px(12)), y + px(98), s, g.word:sub(i, i), RIGHT) end
    self:para((g.means:gsub("^%l", string.upper)) .. ".", M + px(24), y + px(226), W - 2 * M - px(48), 36, { align = "center", height = px(60) })
    return y + px(324)
end

function Letters:mini(level, x, y, s)
    local w = math.floor((s - px(16)) / 3)
    local text = level == 0 and "day" or "abc"
    for row = 0, 1 do
        for i = 0, 2 do
            local ch = row == 0 and text:sub(i + 1, i + 1) or nil
            self:tile(x + i * (w + px(8)), y + px(24) + row * (w + px(8)), w, ch, ch and 3 - (i + level) % 3 or nil)
        end
    end
end

-- Playing ------------------------------------------------------------------------------------

function Letters:act(what, arg)
    local g = self.game
    local tile, x0, y0, top = self:measure()
    local y = y0 + #g.tries * (tile + px(14))
    local function box(i) self:refresh(x0 + (i - 1) * (tile + px(14)), y, tile, tile) end
    local function hush()
        if not self.said then return end
        self.said = nil
        self:refresh(0, top - px(62), self.W, px(54))
    end
    if what == "type" and #g.typing < 5 then
        g.typing = g.typing .. arg
        hush()
        box(#g.typing)
    elseif what == "erase" and #g.typing > 0 then
        hush()
        box(#g.typing)
        g.typing = g.typing:sub(1, -2)
    elseif what == "enter" and #g.typing < 5 then
        self.said = _("Five letters first.")
        self:refresh(0, top - px(62), self.W, px(54))
    elseif what == "enter" then
        g.tries[#g.tries + 1] = g.typing
        local right = g.typing == g.word
        g.typing, self.said = "", nil
        if right or #g.tries == 6 then
            self:finish(right)
            self:refresh()
            return
        end
        self:freshTop()
        self:refresh(0, y, self.W, tile)
        self:refresh(0, top - px(62), self.W, self.H - Page.NAV - top + px(62))
    end
    self:keep()
end

function Letters:finish(right)
    local g, today = self.game, Store.today()
    if right then self:won()
    else
        g.done = true
        self:keep()
    end
    if g.daily ~= today then return end
    local st = Puzzle.stats(self.key)
    st.last = today
    Store.keep(self.key .. "_stats", st)
end

return Letters
