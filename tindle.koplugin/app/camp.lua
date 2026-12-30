-- Campsite: every tree has a tent of its own, and the numbers say how many stand in each line.
-- Made on the Kindle, one answer guaranteed.
local Page = require("tindle/page")
local Puzzle = require("tindle/puzzle")
local Scene = require("tindle/scene")
local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local px = Page.px

-- sizes: name, note, cells across, tents
local Camp = Puzzle:extend{ key = "camp", title = _("Campsite"), daily = _("Today's puzzle"), hill = 131, seed = 1,
    sizes = { { _("Easy"), _("7 by 7, a warm-up"), 7, 10 }, { _("Medium"), _("9 by 9, takes some thought"), 9, 16 }, { _("Hard"), _("10 by 10, bring patience"), 10, 20 } },
    rules = _("Give every tree its own tent, right beside it. Tents never touch, not even at the corners. The numbers say how many tents are in each row and column.") }
-- A cell is empty, a tent, or grass.
local TENT, GRASS = 1, 2

-- For a board n across: who is beside each cell, who is around it, and the rows then the columns.
local shapes = {}
local function shape(n)
    if shapes[n] then return shapes[n] end
    local s = { by = {}, around = {}, lines = {} }
    for i = 1, n * n do
        local r, c = math.floor((i - 1) / n), (i - 1) % n
        local by, around = {}, {}
        for dr = -1, 1 do for dc = -1, 1 do
            local y, x = r + dr, c + dc
            if (dr ~= 0 or dc ~= 0) and y >= 0 and y < n and x >= 0 and x < n then
                local j = y * n + x + 1
                around[#around + 1] = j
                if dr == 0 or dc == 0 then by[#by + 1] = j end
            end
        end end
        s.by[i], s.around[i] = by, around
    end
    for k = 1, n do
        local row, col = {}, {}
        for j = 1, n do row[j], col[j] = (k - 1) * n + j, (j - 1) * n + k end
        s.lines[k], s.lines[n + k] = row, col
    end
    shapes[n] = s
    return s
end

-- How many ways the tents can stand, counting no further than `limit`. `need` is the rows' numbers,
-- then the columns'.
local function solve(n, trees, need, limit)
    local geo = shape(n)
    local s, trail, top, planted = {}, {}, 0, {}
    for i = 1, n * n do s[i] = GRASS end
    for i = 1, n * n do
        if trees[i] == 1 then
            planted[#planted + 1] = i
            for _i, j in ipairs(geo.by[i]) do
                if trees[j] ~= 1 and need[math.floor((j - 1) / n) + 1] > 0 and need[n + (j - 1) % n + 1] > 0 then s[j] = 0 end
            end
        end
    end
    local function put(i, v)
        if s[i] ~= 0 then return s[i] == v end
        top = top + 1
        s[i], trail[top] = v, i
        if v == TENT then
            local a = geo.around[i]
            for k = 1, #a do if not put(a[k], GRASS) then return false end end
        end
        return true
    end
    -- Fill in whatever has only one way to be.
    local function settle()
        local before
        repeat
            before = top
            for l = 1, 2 * n do
                local line, want = geo.lines[l], need[l]
                local have, open, room, run = 0, 0, 0, 0
                for k = 1, n do
                    local v = s[line[k]]
                    if v == 0 then open, run = open + 1, run + 1
                    else
                        if v == TENT then have = have + 1 end
                        room, run = room + math.floor((run + 1) / 2), 0
                    end
                end
                room = room + math.floor((run + 1) / 2) -- tents can't touch, so a gap holds every other one
                if have > want or have + room < want then return false end
                if open > 0 and have == want then
                    for k = 1, n do if s[line[k]] == 0 then put(line[k], GRASS) end end
                elseif open > 0 and have + room == want then
                    local from = 1
                    for k = 1, n + 1 do
                        if k > n or s[line[k]] ~= 0 then
                            if (k - from) % 2 == 1 then for m = from, k - 1, 2 do if not put(line[m], TENT) then return false end end end
                            from = k + 1
                        end
                    end
                end
            end
            for _i, t in ipairs(planted) do
                local spot, spots = nil, 0
                for _j, j in ipairs(geo.by[t]) do if s[j] ~= GRASS then spot, spots = j, spots + 1 end end
                if spots == 0 or spots == 1 and not put(spot, TENT) then return false end
            end
        until top == before
        return true
    end
    -- Can every tree still have a tent to itself?
    local function paired()
        local owner = {}
        for _i, t in ipairs(planted) do
            local seen = {}
            local function give(a)
                for _j, j in ipairs(geo.by[a]) do
                    if s[j] == TENT and not seen[j] then
                        seen[j] = true
                        if not owner[j] or give(owner[j]) then owner[j] = a; return true end
                    end
                end
                return false
            end
            if not give(t) then return false end
        end
        return true
    end
    local found = 0
    local function step()
        if not settle() then return false end
        local pick, least = nil, 9
        for _i, t in ipairs(planted) do
            local spot, spots, held = nil, 0, false
            for _j, j in ipairs(geo.by[t]) do
                if s[j] == TENT then held = true elseif s[j] == 0 then spot, spots = j, spots + 1 end
            end
            if not held and spots < least then pick, least = spot, spots end
        end
        if not pick then for i = 1, n * n do if s[i] == 0 then pick = i break end end end
        if not pick then
            if paired() then found = found + 1 end
            return found >= limit
        end
        local mark = top
        for v = TENT, GRASS do
            if put(pick, v) and step() then return true end
            while top > mark do s[trail[top]] = 0; top = top - 1 end
        end
        return false
    end
    step()
    return found
end

-- Pitch the tents first and plant a tree beside each.
local function scatter(n, tents)
    local geo, camp, trees, order = shape(n), {}, {}, {}
    for i = 1, n * n do camp[i], trees[i], order[i] = 0, 0, i end
    Puzzle.shuffle(order)
    local placed = 0
    for _i, i in ipairs(order) do
        if placed == tents then break end
        local free = trees[i] == 0
        for _j, j in ipairs(geo.around[i]) do if camp[j] == 1 then free = false end end
        if free then
            local spots = {}
            for _j, j in ipairs(geo.by[i]) do if trees[j] == 0 and camp[j] == 0 then spots[#spots + 1] = j end end
            if #spots > 0 then
                trees[spots[math.random(#spots)]] = 1
                camp[i], placed = 1, placed + 1
            end
        end
    end
    if placed == tents then return camp, trees end
end

-- Try again until there is exactly one answer; if that takes too long, pitch one tent fewer.
function Camp.build(n, tents)
    local tries = 0
    while true do
        tries = tries + 1
        if tries > 40 then tries, tents = 1, tents - 1 end
        local camp, trees = scatter(n, tents)
        if camp then
            local need = {}
            for l, line in ipairs(shape(n).lines) do
                need[l] = 0
                for _i, i in ipairs(line) do need[l] = need[l] + camp[i] end
            end
            if solve(n, trees, need, 2) == 1 then return camp, trees, need end
        end
    end
end

function Camp:make(level)
    local n = self.sizes[level][3]
    local answer, trees, need = Camp.build(n, self.sizes[level][4])
    local cells = {}
    for i = 1, n * n do cells[i] = 0 end
    return { answer = answer, trees = trees, need = need, cells = cells }
end

function Camp:valid(g)
    local n = self.sizes[g.level][3]
    for _i, p in ipairs(g.past) do if not Puzzle.grid(p, n * n, 0, 2) then return false end end
    return Puzzle.grid(g.trees, n * n, 0, 1) and Puzzle.grid(g.answer, n * n, 0, 1) and Puzzle.grid(g.cells, n * n, 0, 2) and Puzzle.grid(g.need, 2 * n, 0, n)
end

function Camp:praise() return _("Every tree has its tent.") end

local function tents(g, line)
    local n = 0
    for _i, i in ipairs(line) do if g.cells[i] == TENT then n = n + 1 end end
    return n
end

-- A hint that shows its reasoning: a mistake first, then the simplest next step there is.
function Camp:think()
    local g = self.game
    local n = self.sizes[g.level][3]
    local geo, c = shape(n), g.cells
    for i = 1, n * n do
        if c[i] == TENT and g.answer[i] == 0 then return { at = i, wrong = true, text = _("Look at this one again. A tent can't stay here.") } end
        if c[i] == GRASS and g.answer[i] == 1 then return { at = i, wrong = true, text = _("Look at this one again. It is more than grass.") } end
    end
    -- Why each cell can't take a tent, if it can't.
    local touching, full, beside = {}, {}, {}
    for i = 1, n * n do
        for _i, j in ipairs(geo.around[i]) do if c[j] == TENT then touching[i] = true end end
        for _i, j in ipairs(geo.by[i]) do if g.trees[j] == 1 then beside[i] = true end end
    end
    for l = 1, 2 * n do
        if tents(g, geo.lines[l]) >= g.need[l] then for _i, i in ipairs(geo.lines[l]) do full[i] = full[i] or (l <= n and 1 or 2) end end
    end
    local function free(i) return c[i] == 0 and g.trees[i] == 0 and beside[i] and not touching[i] and not full[i] end
    for i = 1, n * n do
        if g.trees[i] == 1 then
            local spot, spots, held = nil, 0, false
            for _i, j in ipairs(geo.by[i]) do
                if c[j] == TENT then held = true elseif free(j) then spot, spots = j, spots + 1 end
            end
            if not held and spots == 1 then return { at = spot, value = TENT, text = _("A tree beside this cell has only this one place left for its tent.") } end
        end
    end
    for l = 1, 2 * n do
        local line, left = geo.lines[l], g.need[l] - tents(g, geo.lines[l])
        local word = l <= n and _("row") or _("column")
        if left > 0 then
            local open, room, run, odd = {}, 0, 0, nil
            for k = 1, n + 1 do
                if k <= n and free(line[k]) then
                    open[#open + 1], run = line[k], run + 1
                else
                    if run % 2 == 1 then odd = odd or line[k - run] end
                    room, run = room + math.floor((run + 1) / 2), 0
                end
            end
            if #open == left then return { at = open[1], value = TENT, text = _("Count the free cells in this") .. " " .. word .. ". " .. _("There are just enough for its number, so this is a tent.") } end
            if room == left and odd then return { at = odd, value = TENT, text = _("Tents can't touch, so this") .. " " .. word .. " " .. _("only reaches its number with a tent here.") } end
        end
    end
    for i = 1, n * n do
        if c[i] == 0 and g.trees[i] == 0 then
            local why = touching[i] and _("Tents never touch, not even at the corners, so this is grass.")
                or full[i] and _("This") .. " " .. (full[i] == 1 and _("row") or _("column")) .. " " .. _("already has all its tents, so this is grass.")
                or not beside[i] and _("No tree is right beside this cell, so it is only grass.")
            if why then return { at = i, value = GRASS, text = why } end
        end
    end
    for i = 1, n * n do
        if g.answer[i] == 1 and c[i] ~= TENT then return { at = i, value = TENT, text = _("This one takes some looking ahead, so here is a tent for free.") } end
    end
end

-- Drawing ------------------------------------------------------------------------------------

function Camp:measure()
    local n = self.sizes[self.game.level][3]
    local cell = math.floor(math.min((self.W - px(170)) / n, px(150)))
    return n, cell, math.floor((self.W - cell * n + px(76)) / 2), px(228)
end

function Camp:board()
    local g, h = self.game, self.hint
    local n, cell, x0, y0 = self:measure()
    local geo, placed, all = shape(n), 0, 0
    for i = 1, n * n do
        if g.cells[i] == TENT then placed = placed + 1 end
        all = all + g.answer[i]
    end
    self:top(placed .. " " .. _("of") .. " " .. all .. " " .. _("tents"))
    for k = 1, n do
        local row, col = tents(g, geo.lines[k]) == g.need[k], tents(g, geo.lines[n + k]) == g.need[n + k]
        self:text(tostring(g.need[k]), x0 - px(40), y0 + (k - 0.5) * cell + px(17), 48, { face = "display", align = "center", color = row and self.PALE })
        self:text(tostring(g.need[n + k]), x0 + (k - 0.5) * cell, y0 - px(24), 48, { face = "display", align = "center", color = col and self.PALE })
    end
    self:rect(x0, y0, cell * n, cell * n, Blitbuffer.Color8(0xAA))
    for i = 1, n * n do
        local x, y = x0 + (i - 1) % n * cell, y0 + math.floor((i - 1) / n) * cell
        local tree = g.trees[i] == 1
        self:rect(x + 1, y + 1, cell - 2, cell - 2, tree and self.MIST or self.WHITE)
        if tree then Scene.stand(self.bb, i * 7 % 3 == 0 and "pine" or "round", x + cell / 2, y + cell - px(7), math.floor(cell * 0.84), 0x55, 0xFF)
        else
            if g.cells[i] == TENT then Scene.stand(self.bb, "p-tent", x + cell / 2, y + math.floor(cell * 0.84), math.floor(cell * 0.68), 0x11, 0xFF)
            elseif g.cells[i] == GRASS then
                local d = px(16)
                self:rect(x + (cell - d) / 2, y + (cell - d) / 2, d, d, Blitbuffer.Color8(0x88), 8)
            end
            self:hit(x, y, cell, cell, "cell", i)
        end
    end
    self:frame(x0 - px(3), y0 - px(3), cell * n + px(6), cell * n + px(6), 5, 8)
    if h then self:frame(x0 + (h.at - 1) % n * cell + px(3), y0 + math.floor((h.at - 1) / n) * cell + px(3), cell - px(6), cell - px(6), 8, 10) end
    local y = y0 + cell * n + px(16)
    if h then self:explain(y)
    else self:tools(y, { { "i-undo", _("Undo"), "undo", #g.past == 0 }, { "i-wand", _("Grass"), "grass" }, { "i-bulb", _("Hint"), "hint" } }) end
end

-- A card in the lobby: a tree and its tent, or a few of them on a small ground.
function Camp:mini(level, x, y, s)
    self:rect(x, y, s, s, self.WHITE, 18)
    if level == 0 then
        Scene.stand(self.bb, "pine", x + s * 0.3, y + s * 0.86, math.floor(s * 0.74), 0x55, 0xFF)
        Scene.stand(self.bb, "p-tent", x + s * 0.66, y + s * 0.86, math.floor(s * 0.4), 0x11, 0xFF)
        return
    end
    local ground = ({ "rt.t", "r.tt..r.t", ".r.tt.......r.tr" })[level]
    local k = level + 1
    local c = math.floor((s - px(16)) / k)
    for i = 0, k * k - 1 do
        local cx, cy = x + px(8) + i % k * c + c / 2, y + px(8) + math.floor(i / k) * c
        local what = ground:sub(i + 1, i + 1)
        if what == "r" then Scene.stand(self.bb, "round", cx, cy + c - px(2), c - px(4), 0x66, 0xFF)
        elseif what == "t" then Scene.stand(self.bb, "p-tent", cx, cy + c - px(6), math.floor(c * 0.7), 0x22, 0xFF)
        else self:rect(cx - px(4), cy + c / 2 - px(4), px(8), px(8), self.PALE, 4) end
    end
end

-- Playing ------------------------------------------------------------------------------------

-- Only the cell and the two numbers it counts for.
function Camp:touch(i)
    local n, cell, x0, y0 = self:measure()
    local x, y = x0 + (i - 1) % n * cell, y0 + math.floor((i - 1) / n) * cell
    self:refresh(x, y, cell, cell)
    self:refresh(x0 - px(76), y, px(72), cell)
    self:refresh(x, y0 - px(76), cell, px(72))
end

function Camp:act(what, arg)
    local g, h = self.game, self.hint
    local n, cell, x0, y0 = self:measure()
    local had, at, many = #g.past > 0, nil, false
    self.hint = nil
    if what == "cell" then
        self:remember()
        g.cells[arg], at = (g.cells[arg] + 1) % 3, arg
    elseif what == "undo" then
        local last = table.remove(g.past)
        if last then g.cells, many = last, true end
    elseif what == "grass" then
        local add = {}
        for l, line in ipairs(shape(n).lines) do
            if tents(g, line) == g.need[l] then
                for _i, i in ipairs(line) do if g.cells[i] == 0 and g.trees[i] == 0 then add[#add + 1] = i end end
            end
        end
        if #add > 0 then
            many = true
            self:remember()
            for _i, i in ipairs(add) do g.cells[i] = GRASS end
        end
    elseif what == "hint" then
        if not h then self.hint = self:think() end
    elseif what == "apply" and h then
        self:remember()
        g.cells[h.at], at = h.wrong and 0 or h.value, h.at
    end
    local won = true
    for i = 1, n * n do if (g.cells[i] == TENT) ~= (g.answer[i] == 1) then won = false break end end
    if won then
        self:won()
        self:refresh()
        return
    end
    self:keep()
    self:freshTop()
    if h or self.hint then self:refresh(0, y0 - px(76), self.W, self.H - Page.NAV - y0 + px(76))
    else
        if at then self:touch(at) elseif many then self:refresh(0, y0 - px(76), self.W, cell * n + px(80)) end
        if had ~= (#g.past > 0) then self:refresh(0, y0 + cell * n + px(16), self.W, px(136)) end
    end
end

return Camp
