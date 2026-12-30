-- What the small puzzles share: the game that waits where you left it, its clock and undo, what you've
-- solved, and the page they're started from. A puzzle says how to make one, check one and draw one.
local Page = require("tindle/page")
local Store = require("tindle/store")
local Scene = require("tindle/scene")
local _ = require("gettext")
local px = Page.px

local Puzzle = Page:extend{ place = "puzzles", deep = true }

-- Saved numbers are never trusted: these say whether a list is what it should be.
function Puzzle.grid(t, n, low, high)
    if type(t) ~= "table" or #t ~= n then return false end
    for i = 1, n do
        local v = t[i]
        if type(v) ~= "number" or v < low or v > high or v % 1 ~= 0 then return false end
    end
    return true
end

function Puzzle.stats(key)
    local st = Store.file:readSetting(key .. "_stats")
    if type(st) ~= "table" then st = {} end
    for _i, k in ipairs{ "solved", "best", "days" } do if type(st[k]) ~= "table" then st[k] = {} end end
    return st
end

-- Daily puzzles in a row. Today isn't lost yet.
function Puzzle.streak(days, today)
    local n, d = 0, days[today] and today or Store.shift(today, -1)
    while days[d] and n < 999 do n, d = n + 1, Store.shift(d, -1) end
    return n
end
function Puzzle.inRow(n) return n .. " " .. (n == 1 and _("day in a row") or _("days in a row")) end

function Puzzle.took(s) return string.format("%d:%02d", math.floor(s / 60), s % 60) end

function Puzzle.shuffle(list)
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

function Puzzle:setup()
    local g = Store.file:readSetting(self.key)
    local ok, sound = pcall(function()
        return type(g) == "table" and self.sizes[g.level] ~= nil and type(g.spent) == "number" and type(g.last) == "number" and type(g.past) == "table" and self:valid(g)
    end)
    self.game = ok and sound and g or nil
end

function Puzzle:keep() Store.keep(self.key, self.game) end

-- Time only runs while you're playing: a pause longer than two minutes doesn't count.
function Puzzle:beat()
    local g, now = self.game, os.time()
    local gap = now - g.last
    if gap > 0 and gap <= 120 then g.spent = g.spent + gap end
    g.last = now
end

function Puzzle:remember()
    local past = self.game.past
    past[#past + 1] = { unpack(self.game.cells) }
    if #past > 40 then table.remove(past, 1) end
end

-- Level 0 is today's: seeded with the date, so it's the same all day.
function Puzzle:start(level)
    local today = Store.today()
    local daily = level == 0
    local real = daily and 1 + tonumber(today:sub(9, 10)) % #self.sizes or level
    math.randomseed(daily and tonumber((today:gsub("-", ""))) * 10 + self.seed or os.time())
    local g = self:make(real, daily)
    math.randomseed(os.time())
    if not g then return end
    g.level, g.daily, g.past, g.spent, g.last = real, daily and today or nil, {}, 0, os.time()
    self.game, self.hint = g, nil
    self:keep()
end

-- What counts for your best: the time, unless a puzzle says otherwise.
function Puzzle:score() return self.game.spent end
function Puzzle:shown(best) return Puzzle.took(best) end

function Puzzle:won()
    local g, today = self.game, Store.today()
    g.done, g.past = true, {}
    local st = Puzzle.stats(self.key)
    st.solved[g.level] = (tonumber(st.solved[g.level]) or 0) + 1
    st.best[g.level] = math.min(tonumber(st.best[g.level]) or 1e9, self:score())
    if g.daily == today then st.days[today] = true end
    Store.keep(self.key .. "_stats", st)
    Store.autoDone("puzzle", today)
    self.hint = nil
    self:keep()
end

-- A running game -----------------------------------------------------------------------------

function Puzzle:top(info)
    local W, M, g = self.W, self.M, self.game
    self:text(g.daily == Store.today() and self.daily or self.sizes[g.level][1], M, px(94), 56, { face = "display", width = px(500) })
    self:text(Puzzle.took(g.spent), W / 2 + px(60), px(92), 44, { align = "center", color = self.GREY })
    self:text(info, W - M - px(76), px(90), 34, { align = "right", color = self.GREY, width = px(300) })
    self:icon("i-close", W - M - px(18), px(78), 40, 0x55)
    self:hit(W - px(130), 0, px(130), px(130), "leave")
end
function Puzzle:freshTop() self:refresh(0, px(30), self.W, px(90)) end

-- The row of things to press under a board: { drawing, name, what, greyed }.
function Puzzle:tools(y, list)
    local w = (self.W - 2 * self.M) / #list
    for i, t in ipairs(list) do
        local x = self.M + (i - 0.5) * w
        self:icon(t[1], x, y + px(50), 54, t[4] and 0xBB or 0x33)
        self:text(t[2], x, y + px(114), 30, { align = "center", color = t[4] and self.PALE })
        self:hit(x - w / 2, y, w, px(136), t[3])
    end
end

-- A hint in words, in the place of the tools.
function Puzzle:explain(y)
    local W, M, h = self.W, self.M, self.hint
    self:icon("i-bulb", M + px(24), y + px(44), 58, 0x33)
    self:para(h.text, M + px(76), y + px(10), W - 2 * M - px(76), 36, { height = px(104), line = 0.2 })
    local w = (W - 2 * M - px(24)) / 2
    self:button(_("I see it"), M, y + px(122), w, px(92), "hint")
    self:button(h.wrong and _("Clear it") or _("Put it in"), M + w + px(24), y + px(122), w, px(92), "apply", nil, true)
end

-- Before and after a game --------------------------------------------------------------------

function Puzzle:praise() return "" end

-- How the last one went, above the next ones. Gives back where the page goes on.
function Puzzle:result(y)
    local W, M, g = self.W, self.M, self.game
    self:frame(M, y, W - 2 * M, px(164), 3, 36, self.PALE)
    self:icon("d-star", M + px(84), y + px(82), 96, 0x33)
    self:text(_("Solved in") .. " " .. Puzzle.took(g.spent), M + px(166), y + px(78), 54, { face = "display", width = W - 2 * M - px(196) })
    self:text(self:praise(), M + px(166), y + px(128), 32, { color = self.GREY, width = W - 2 * M - px(196) })
    return y + px(188)
end

-- What can be started: { level, name, a line about it, not today }.
function Puzzle:choices(st, today)
    local n = Puzzle.streak(st.days, today)
    local list = { { 0, self.daily, st.days[today] and _("Done for today") or n > 0 and Puzzle.inRow(n) or _("A new one every day") } }
    for i, s in ipairs(self.sizes) do
        local many, best = tonumber(st.solved[i]), tonumber(st.best[i])
        list[i + 1] = { i, s[1], many and best and many .. " " .. _("solved") .. ", " .. _("best") .. " " .. self:shown(best) or s[2] }
    end
    return list
end

function Puzzle:lobby()
    local W, M, g = self.W, self.M, self.game
    local land = self:header(self.title, self.key, self.hill, px(262), _("Puzzles"), { moon = { 0.72, 62, 36 } })
    for i, at in ipairs{ 0.7, 0.76, 0.93 } do self:plant(land, Scene.tree("todo", os.date("*t").month), at, 44 + i * 6, 1 + i % 2, 0x66, i == 2) end
    local y = px(282)
    y = y + self:para(self.rules, M, y, W - 2 * M, 34, { line = 0.25 }) + px(28)
    if g and g.done then y = self:result(y) end
    local list, gap = self:choices(Puzzle.stats(self.key), Store.today()), px(18)
    local h = math.min(px(216), math.floor((self.H - Page.NAV - px(14) - y - (#list - 1) * gap) / #list))
    for i, c in ipairs(list) do
        self:rect(M, y, W - 2 * M, h, self.MIST, 36)
        local s = math.min(h - px(36), px(152))
        self:mini(c[1], M + px(34), math.floor(y + (h - s) / 2), s)
        self:text(c[2], M + px(230), y + h / 2 - px(2), 52, { face = "display", width = W - 2 * M - px(330) })
        self:text(c[3], M + px(230), y + h / 2 + px(48), 32, { color = self.GREY, width = W - 2 * M - px(330) })
        if not c[4] then
            self:icon("i-right", W - M - px(56), y + h / 2, 48, 0x55)
            self:hit(M, y, W - 2 * M, h, "start", c[1])
        end
        y = y + h + gap
    end
end

function Puzzle:compose()
    if not self.game or self.game.done then return self:lobby() end
    self:beat()
    self:board()
end

function Puzzle:tapped(what, arg)
    if what == "start" then self:start(arg) self:refresh() return end
    local g = self.game
    if not g or g.done then return end
    if what == "leave" then
        self.app:sure(_("Stop here? This puzzle will be thrown away."), _("Stop"), function()
            self.game, self.hint = nil, nil
            self:keep()
            self:refresh()
        end)
        return
    end
    self:beat()
    self:act(what, arg)
end

function Puzzle:back() self.app:go("puzzles") end

return Puzzle
