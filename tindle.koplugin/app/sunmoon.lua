-- Day and night: as many suns as moons in every row and column, and never three alike in a line.
-- Made on the Kindle so that it can be worked out line by line, which also means one answer only.
local bit = require("bit")
local Page = require("tindle/page")
local Puzzle = require("tindle/puzzle")
local Scene = require("tindle/scene")
local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local px = Page.px
local band, bor, bxor, lshift, rshift = bit.band, bit.bor, bit.bxor, bit.lshift, bit.rshift

-- sizes: name, note, cells across, how many more are given than need be
local Sunmoon = Puzzle:extend{ key = "sunmoon", title = _("Day and night"), daily = _("Today's puzzle"), hill = 137, seed = 2,
    sizes = { { _("Easy"), _("6 by 6, a warm-up"), 6, 4 }, { _("Medium"), _("8 by 8, takes some thought"), 8, 4 }, { _("Hard"), _("10 by 10, bring patience"), 10, 0 } },
    rules = _("Fill every cell with a sun or a moon, as many of each in every row and column. Never three alike next to each other.") }
local SUN, MOON = 1, 2
local NAME, MANY = { _("sun"), _("moon") }, { _("suns"), _("moons") }

-- For a board n across: every way one line can go, the lines themselves, and what was worked out.
local sizes = {}
local function shape(n)
    if sizes[n] then return sizes[n] end
    local s = { ways = {}, lines = {}, memo = {} }
    for p = 0, lshift(1, n) - 1 do
        local suns, fine = 0, true
        for k = 0, n - 1 do
            suns = suns + band(rshift(p, k), 1)
            local three = band(rshift(p, k), 7)
            if k <= n - 3 and (three == 0 or three == 7) then fine = false end
        end
        if fine and suns == n / 2 then s.ways[#s.ways + 1] = p end
    end
    for k = 1, n do
        local row, col = {}, {}
        for j = 1, n do row[j], col[j] = (k - 1) * n + j, (j - 1) * n + k end
        s.lines[k], s.lines[n + k] = row, col
    end
    sizes[n] = s
    return s
end

-- What every way of finishing a line agrees on: where the suns go and where the moons go. Nothing
-- when it can't be finished. `suns` and `moons` are what's there already, a bit for each cell.
local function agree(n, suns, moons)
    local geo, key = shape(n), suns * 1024 + moons
    local hit = geo.memo[key]
    if hit == nil then
        local full = lshift(1, n) - 1
        local both, any, found = full, 0, false
        for _i, p in ipairs(geo.ways) do
            if band(p, suns) == suns and band(p, moons) == 0 then both, any, found = band(both, p), bor(any, p), true end
        end
        hit = found and { both, bxor(any, full) } or false
        geo.memo[key] = hit
    end
    return hit
end

local function held(g, at)
    local suns, moons = 0, 0
    for k, i in ipairs(at) do
        if g[i] == SUN then suns = bor(suns, lshift(1, k - 1)) elseif g[i] == MOON then moons = bor(moons, lshift(1, k - 1)) end
    end
    return suns, moons
end

-- Fill in all that follows, a line at a time, until nothing moves or cell `want` is known.
local function settle(n, g, want)
    local lines, moved = shape(n).lines, true
    while moved do
        moved = false
        for l = 1, 2 * n do
            local at = lines[l]
            local suns, moons = held(g, at)
            local a = agree(n, suns, moons)
            if not a then return false end
            if a[1] ~= suns or a[2] ~= moons then
                for k = 1, n do
                    if g[at[k]] == 0 then
                        if band(a[1], lshift(1, k - 1)) ~= 0 then g[at[k]], moved = SUN, true
                        elseif band(a[2], lshift(1, k - 1)) ~= 0 then g[at[k]], moved = MOON, true end
                    end
                end
                if want and g[want] ~= 0 then return true end
            end
        end
    end
    return true
end

-- A full board, at random.
local function fill(n, g)
    if not settle(n, g) then return end
    local empty = {}
    for i = 1, n * n do if g[i] == 0 then empty[#empty + 1] = i end end
    if #empty == 0 then return g end
    local i, v = empty[math.random(#empty)], math.random(2)
    for t = 0, 1 do
        local try = { unpack(g) }
        try[i] = (v + t) % 2 + 1
        local done = fill(n, try)
        if done then return done end
    end
end

-- Take cells away while each one still follows from what's left, then give a few back.
function Sunmoon.build(n, extra)
    local empty, order = {}, {}
    for i = 1, n * n do empty[i], order[i] = 0, i end
    local full = fill(n, empty)
    local given, gone = { unpack(full) }, {}
    for _i, i in ipairs(Puzzle.shuffle(order)) do
        given[i] = 0
        local try = { unpack(given) }
        settle(n, try, i)
        if try[i] == 0 then given[i] = full[i] else gone[#gone + 1] = i end
    end
    Puzzle.shuffle(gone)
    for k = 1, math.min(extra, #gone) do given[gone[k]] = full[gone[k]] end
    return given, full
end

function Sunmoon:make(level)
    local given, answer = Sunmoon.build(self.sizes[level][3], self.sizes[level][4])
    return { given = given, answer = answer, cells = { unpack(given) } }
end

function Sunmoon:valid(g)
    local n = self.sizes[g.level][3]
    for _i, p in ipairs(g.past) do if not Puzzle.grid(p, n * n, 0, 2) then return false end end
    return Puzzle.grid(g.given, n * n, 0, 2) and Puzzle.grid(g.answer, n * n, 1, 2) and Puzzle.grid(g.cells, n * n, 0, 2)
end

function Sunmoon:praise() return _("Every row and column is in balance.") end

-- Too many of one kind, or three alike in a row.
local function broken(n, g, at)
    local count, run, last = { 0, 0 }, 0, 0
    for _i, i in ipairs(at) do
        local v = g[i]
        run = v == last and run + 1 or 1
        last = v
        if v ~= 0 then
            count[v] = count[v] + 1
            if run >= 3 or count[v] > n / 2 then return true end
        end
    end
    return false
end

-- A hint that shows its reasoning: a mistake first, then the simplest next step there is.
function Sunmoon:think()
    local g = self.game
    local n = self.sizes[g.level][3]
    local c, lines = g.cells, shape(n).lines
    for i = 1, n * n do
        if c[i] ~= 0 and c[i] ~= g.answer[i] then return { at = i, wrong = true, text = _("Look at this one again. A") .. " " .. NAME[c[i]] .. " " .. _("can't stay here.") } end
    end
    local function say(i, v, text) return { at = i, value = v, text = text } end
    for l = 1, 2 * n do
        local at = lines[l]
        for k = 1, n do
            if c[at[k]] == 0 then
                for _i, d in ipairs{ -1, 1 } do
                    local a, b = at[k + d], at[k + 2 * d]
                    if a and b and c[a] ~= 0 and c[a] == c[b] then
                        return say(at[k], 3 - c[a], _("Two") .. " " .. MANY[c[a]] .. " " .. _("sit side by side here, so this one is a") .. " " .. NAME[3 - c[a]] .. ".")
                    end
                end
            end
        end
    end
    for l = 1, 2 * n do
        local at = lines[l]
        for k = 2, n - 1 do
            local a, b = c[at[k - 1]], c[at[k + 1]]
            if c[at[k]] == 0 and a ~= 0 and a == b then return say(at[k], 3 - a, _("Between two") .. " " .. MANY[a] .. " " .. _("there can only be a") .. " " .. NAME[3 - a] .. ".") end
        end
    end
    for l = 1, 2 * n do
        local count, spot = { 0, 0 }, nil
        for _i, i in ipairs(lines[l]) do
            if c[i] == 0 then spot = spot or i else count[c[i]] = count[c[i]] + 1 end
        end
        for v = SUN, MOON do
            if spot and count[v] == n / 2 then return say(spot, 3 - v, _("This") .. " " .. (l <= n and _("row") or _("column")) .. " " .. _("already has all its") .. " " .. MANY[v] .. ", " .. _("so this one is a") .. " " .. NAME[3 - v] .. ".") end
        end
    end
    for l = 1, 2 * n do
        local at = lines[l]
        local a = agree(n, held(c, at))
        for k = 1, n do
            if a and c[at[k]] == 0 then
                for v = SUN, MOON do
                    if band(a[v], lshift(1, k - 1)) ~= 0 then return say(at[k], v, _("Every way of finishing this") .. " " .. (l <= n and _("row") or _("column")) .. " " .. _("puts a") .. " " .. NAME[v] .. " " .. _("here.")) end
                end
            end
        end
    end
    for i = 1, n * n do if c[i] == 0 then return say(i, g.answer[i], _("This one takes some looking ahead, so here it is for free.")) end end
end

-- Drawing ------------------------------------------------------------------------------------

function Sunmoon:measure()
    local n = self.sizes[self.game.level][3]
    local cell = math.floor(math.min((self.W - px(112)) / n, px(180)))
    return n, cell, math.floor((self.W - cell * n) / 2), px(172)
end

function Sunmoon:piece(v, x, y, s)
    if v == SUN then Scene.stand(self.bb, "p-sun", x + s / 2, y + math.floor(s * 0.87), math.floor(s * 0.74), 0x11, 0xFF)
    elseif v == MOON then Scene.stand(self.bb, "p-moon", x + s / 2, y + math.floor(s * 0.82), math.floor(s * 0.64), 0x11, 0xFF) end
end

function Sunmoon:board()
    local g, h = self.game, self.hint
    local n, cell, x0, y0 = self:measure()
    local lines, empty, gap = shape(n).lines, 0, px(4)
    for i = 1, n * n do if g.cells[i] == 0 then empty = empty + 1 end end
    self:top(empty .. " " .. _("to go"))
    for i = 1, n * n do
        local x, y = x0 + (i - 1) % n * cell, y0 + math.floor((i - 1) / n) * cell
        local fixed = g.given[i] ~= 0
        self:rect(x + gap, y + gap, cell - 2 * gap, cell - 2 * gap, fixed and Blitbuffer.Color8(0xBB) or self.MIST, 16)
        self:piece(g.cells[i], x, y, cell)
        if not fixed then self:hit(x, y, cell, cell, "cell", i) end
    end
    for k = 1, n do
        if broken(n, g.cells, lines[k]) then self:rect(x0 - px(26), y0 + (k - 1) * cell + cell * 0.2, px(14), cell * 0.6, self.DIM, 7) end
        if broken(n, g.cells, lines[n + k]) then self:rect(x0 + (k - 1) * cell + cell * 0.2, y0 - px(24), cell * 0.6, px(14), self.DIM, 7) end
    end
    if h then self:frame(x0 + (h.at - 1) % n * cell + gap, y0 + math.floor((h.at - 1) / n) * cell + gap, cell - 2 * gap, cell - 2 * gap, 8, 16) end
    local y = y0 + cell * n + px(16)
    if h then self:explain(y)
    else self:tools(y, { { "i-undo", _("Undo"), "undo", #g.past == 0 }, { "i-bulb", _("Hint"), "hint" } }) end
end

-- A card in the lobby: a sun and a moon, or a small board of them.
function Sunmoon:mini(level, x, y, s)
    self:rect(x, y, s, s, self.WHITE, 18)
    local k = level == 0 and 2 or level + 1
    local c = math.floor((s - px(8)) / k)
    for i = 0, k * k - 1 do
        local cx, cy = x + px(4) + i % k * c, y + px(4) + math.floor(i / k) * c
        self:rect(cx + px(3), cy + px(3), c - px(6), c - px(6), self.MIST, 8)
        self:piece((i % k + math.floor(i / k)) % 2 + 1, cx, cy, c)
    end
end

-- Playing ------------------------------------------------------------------------------------

function Sunmoon:act(what, arg)
    local g, h = self.game, self.hint
    local n, cell, x0, y0 = self:measure()
    local had, at = #g.past > 0, nil
    local lines = shape(n).lines
    local was = {}
    for l = 1, 2 * n do was[l] = broken(n, g.cells, lines[l]) end
    self.hint = nil
    if what == "cell" and g.given[arg] == 0 then
        self:remember()
        g.cells[arg], at = (g.cells[arg] + 1) % 3, arg
    elseif what == "undo" then
        local last = table.remove(g.past)
        if last then
            for i = 1, n * n do if last[i] ~= g.cells[i] then at = i end end
            g.cells = last
        end
    elseif what == "hint" then
        if not h then self.hint = self:think() end
    elseif what == "apply" and h then
        self:remember()
        g.cells[h.at], at = h.wrong and 0 or h.value, h.at
    end
    local won = true
    for i = 1, n * n do if g.cells[i] ~= g.answer[i] then won = false break end end
    if won then
        self:won()
        self:refresh()
        return
    end
    self:keep()
    self:freshTop()
    if h or self.hint then self:refresh(0, y0 - px(26), self.W, self.H - Page.NAV - y0 + px(26)) return end
    if at then
        local r, c = math.floor((at - 1) / n), (at - 1) % n
        self:refresh(x0 + c * cell, y0 + r * cell, cell, cell)
        if was[r + 1] ~= broken(n, g.cells, lines[r + 1]) then self:refresh(x0 - px(26), y0 + r * cell, px(14), cell) end
        if was[n + c + 1] ~= broken(n, g.cells, lines[n + c + 1]) then self:refresh(x0 + c * cell, y0 - px(24), cell, px(14)) end
    end
    if had ~= (#g.past > 0) then self:refresh(0, y0 + cell * n + px(16), self.W, px(136)) end
end

return Sunmoon
