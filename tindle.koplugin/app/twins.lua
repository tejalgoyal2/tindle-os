-- Pairs: turn two cards, find the ones that match. Nothing moves by itself: two that differ stay
-- open until you tap again. (The file isn't called pairs, which is a word Lua has already taken.)
local Page = require("tindle/page")
local Puzzle = require("tindle/puzzle")
local Scene = require("tindle/scene")
local _ = require("gettext")
local px = Page.px

-- sizes: name, note, cards across, cards down
local Twins = Puzzle:extend{ key = "twins", title = _("Pairs"), daily = _("Today's puzzle"), hill = 139, seed = 3,
    sizes = { { _("Easy"), _("16 cards"), 4, 4 }, { _("Medium"), _("20 cards"), 4, 5 }, { _("Hard"), _("30 cards"), 5, 6 } },
    rules = _("Turn over two cards at a time and find the ones that match. The fewer turns you need, the better.") }
-- Our drawings, and how wide each is for its height.
local FACES = { { "d-box", 1.2 }, { "d-cat", 1.2 }, { "d-clock", 0.94 }, { "d-globe", 0.83 }, { "d-lamp", 0.77 }, { "d-leaf", 0.91 }, { "d-light", 0.54 }, { "d-mug", 1.02 },
    { "d-plane", 1.2 }, { "d-plant", 0.75 }, { "d-star", 1 }, { "birds", 2.4 }, { "cabin", 1.33 }, { "flag", 0.5 }, { "walker", 0.64 } }

function Twins:make(level)
    local cards, kinds = self.sizes[level][3] * self.sizes[level][4], {}
    for i = 1, #FACES do kinds[i] = i end
    Puzzle.shuffle(kinds)
    local face, found = {}, {}
    for i = 1, cards do face[i], found[i] = kinds[math.floor((i + 1) / 2)], 0 end
    return { face = Puzzle.shuffle(face), found = found, up = {}, turns = 0 }
end

function Twins:valid(g)
    local cards = self.sizes[g.level][3] * self.sizes[g.level][4]
    if not (Puzzle.grid(g.face, cards, 1, #FACES) and Puzzle.grid(g.found, cards, 0, 1)) then return false end
    local count, found = {}, {}
    for i = 1, cards do
        local f = g.face[i]
        count[f], found[f] = (count[f] or 0) + 1, (found[f] or 0) + g.found[i]
    end
    for f, n in pairs(count) do if n ~= 2 or found[f] == 1 then return false end end
    local up = g.up
    if type(up) ~= "table" or #up > 2 or not Puzzle.grid(up, #up, 1, cards) or #up == 2 and up[1] == up[2] then return false end
    for _i, i in ipairs(up) do if g.found[i] == 1 then return false end end
    return type(g.turns) == "number" and g.turns >= 0
end

local function turns(n) return n .. " " .. (n == 1 and _("turn") or _("turns")) end
function Twins:score() return self.game.turns end
function Twins:shown(best) return turns(best) end
function Twins:praise() return _("All pairs found in") .. " " .. turns(self.game.turns) .. "." end

function Twins:measure()
    local cols, rows = self.sizes[self.game.level][3], self.sizes[self.game.level][4]
    local gap, top, low = px(18), px(148), self.H - Page.NAV - px(22)
    local w = math.floor(math.min((self.W - 2 * self.M - (cols - 1) * gap) / cols, px(280)))
    local h = math.floor(math.min((low - top - (rows - 1) * gap) / rows, w * 1.3))
    local x0 = math.floor((self.W - cols * w - (cols - 1) * gap) / 2)
    local y0 = math.floor(top + (low - top - rows * h - (rows - 1) * gap) / 2)
    return cols, w, h, x0, y0, gap
end

-- Where card i lies.
function Twins:spot(i)
    local cols, w, h, x0, y0, gap = self:measure()
    return x0 + (i - 1) % cols * (w + gap), y0 + math.floor((i - 1) / cols) * (h + gap), w, h
end

function Twins:picture(f, x, y, w, h, tone)
    local tall = math.floor(math.min(h * 0.66, w * 0.76 / FACES[f][2]))
    Scene.stand(self.bb, FACES[f][1], x + w / 2, y + math.floor((h + tall) / 2), tall, tone, 0xFF)
end

function Twins:facedown(x, y, w, h)
    self:rect(x, y, w, h, self.DIM, 24)
    local inset = math.floor(w * 0.08)
    self:frame(x + inset, y + inset, w - 2 * inset, h - 2 * inset, 3, 14, self.PALE)
    Scene.stand(self.bb, "birds", x + w / 2, y + math.floor(h / 2 + w * 0.09), math.floor(w * 0.18), 0xDD, 0xDD)
end

function Twins:board()
    local g = self.game
    self:top(turns(g.turns))
    -- A tap anywhere puts two that differ face down again. Everything drawn later goes before this.
    self:hit(0, 0, self.W, self.H - Page.NAV, "away")
    table.insert(self.hits, 1, table.remove(self.hits))
    for i = 1, #g.face do
        local x, y, w, h = self:spot(i)
        if g.found[i] == 1 then
            self:frame(x, y, w, h, 3, 24, self.PALE)
            self:picture(g.face[i], x, y, w, h, 0x99)
        elseif g.up[1] == i or g.up[2] == i then
            self:frame(x, y, w, h, 6, 24)
            self:picture(g.face[i], x, y, w, h, 0x11)
        else self:facedown(x, y, w, h) end
        self:hit(x, y, w, h, "card", i)
    end
end

-- A card in the lobby: a few little cards, one of them face up.
function Twins:mini(level, x, y, s)
    local cols, rows = level < 2 and 2 or 3, level == 3 and 3 or 2
    local gap = px(8)
    local w = math.floor((s - (cols - 1) * gap) / cols)
    local h = math.floor((s - (rows - 1) * gap) / rows)
    for i = 0, cols * rows - 1 do
        local cx, cy = x + i % cols * (w + gap), y + math.floor(i / cols) * (h + gap)
        if i == 1 then
            self:rect(cx, cy, w, h, self.WHITE, 12)
            self:frame(cx, cy, w, h, 3, 12)
            self:picture(11, cx, cy, w, h, 0x22)
        else self:rect(cx, cy, w, h, self.DIM, 12) end
    end
end

function Twins:touch(i)
    if i then self:refresh(self:spot(i)) end
end

function Twins:act(what, arg)
    local g = self.game
    local up = g.up
    local closed = what == "card" and g.found[arg] == 0 and up[1] ~= arg and up[2] ~= arg
    if #up == 2 then
        g.up = closed and { arg } or {}
        self:touch(up[1])
        self:touch(up[2])
    elseif closed then
        up[#up + 1] = arg
        if #up == 2 then
            g.turns = g.turns + 1
            if g.face[up[1]] == g.face[up[2]] then
                g.found[up[1]], g.found[up[2]], g.up = 1, 1, {}
                self:touch(up[1])
            end
        end
    else return end
    if closed then self:touch(arg) end
    for i = 1, #g.found do
        if g.found[i] == 0 then
            self:keep()
            self:freshTop()
            return
        end
    end
    self:won()
    self:refresh()
end

return Twins
