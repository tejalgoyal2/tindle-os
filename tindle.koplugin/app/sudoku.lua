-- Sudoku, made on the Kindle, one answer guaranteed. The game waits where you left it.
local bit = require("bit")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local px = Page.px
local band, bor, bnot, lshift = bit.band, bit.bor, bit.bnot, bit.lshift

local Sudoku = Page:extend{ place = "puzzles", deep = true }
local LEVELS = { { _("Easy"), 38 }, { _("Medium"), 31 }, { _("Hard"), 26 } }
-- Dark, so every number is easy to read on e-ink: black ink on white, and soft greys only behind.
local BLACK, LINE, NEAR, SAME, HERE = Blitbuffer.COLOR_BLACK, Blitbuffer.Color8(0x66), 0xDD, 0xBB, 0xAA
-- A quarter further round each time: upright, a long side, upside down, the other long side.
local NEXT = { [0] = 1, [1] = 3, [3] = 2, [2] = 0 }

local ROW, COL, BOX = {}, {}, {}
for i = 1, 81 do
    ROW[i], COL[i] = math.floor((i - 1) / 9) + 1, (i - 1) % 9 + 1
    BOX[i] = math.floor((ROW[i] - 1) / 3) * 3 + math.floor((COL[i] - 1) / 3) + 1
end
local COUNT = { [0] = 0 }
for i = 1, 511 do COUNT[i] = COUNT[bit.rshift(i, 1)] + band(i, 1) end

-- Fill the emptiest-choice cell first. Counts answers up to `limit`; leaves the last one in g.
local function solve(g, limit, shuffle)
    local r, c, b = {}, {}, {}
    for i = 1, 9 do r[i], c[i], b[i] = 0, 0, 0 end
    for i = 1, 81 do
        if g[i] > 0 then
            local v = lshift(1, g[i] - 1)
            r[ROW[i]], c[COL[i]], b[BOX[i]] = bor(r[ROW[i]], v), bor(c[COL[i]], v), bor(b[BOX[i]], v)
        end
    end
    local found, answer = 0, nil
    local function step()
        local best, options, least = nil, 0, 10
        for i = 1, 81 do
            if g[i] == 0 then
                local free = band(bnot(bor(r[ROW[i]], c[COL[i]], b[BOX[i]])), 511)
                if COUNT[free] < least then
                    best, options, least = i, free, COUNT[free]
                    if least <= 1 then break end
                end
            end
        end
        if not best then
            found = found + 1
            answer = { unpack(g) }
            return found >= limit
        end
        local from = shuffle and math.random(0, 8) or 0
        for k = 0, 8 do
            local n = (k + from) % 9
            local v = lshift(1, n)
            if band(options, v) ~= 0 then
                local R, C, B = ROW[best], COL[best], BOX[best]
                g[best], r[R], c[C], b[B] = n + 1, bor(r[R], v), bor(c[C], v), bor(b[B], v)
                local stop = step()
                g[best], r[R], c[C], b[B] = 0, band(r[R], bnot(v)), band(c[C], bnot(v)), band(b[B], bnot(v))
                if stop then return true end
            end
        end
    end
    step()
    return found, answer
end

function Sudoku.make(givens)
    local g = {}
    for i = 1, 81 do g[i] = 0 end
    local _n, full = solve(g, 1, true)
    local puzzle, order, left = { unpack(full) }, {}, 81
    for i = 1, 41 do order[i] = i end
    for i = 41, 2, -1 do local j = math.random(i); order[i], order[j] = order[j], order[i] end
    -- Take cells away in mirrored pairs while there's still exactly one answer.
    for _i, i in ipairs(order) do
        if left <= givens then break end
        local j = 82 - i
        local a, b = puzzle[i], puzzle[j]
        puzzle[i], puzzle[j] = 0, 0
        if solve({ unpack(puzzle) }, 2) == 1 then left = left - (i == j and 1 or 2)
        else puzzle[i], puzzle[j] = a, b end
    end
    return puzzle, full, left
end

-- Game -------------------------------------------------------------------------------------

function Sudoku:setup()
    self.game = Store.file:readSetting("sudoku")
    local g = self.game
    if g and not (type(g.given) == "table" and #g.given == 81 and type(g.answer) == "table" and #g.answer == 81 and type(g.cells) == "table" and #g.cells == 81) then g = nil; self.game = nil end
    if g then g.notes, g.past, g.slips, g.spent, g.level = g.notes or {}, g.past or {}, g.slips or 0, g.spent or 0, g.level or 1 end
    local side = math.floor(tonumber(Store.file:readSetting("sudoku_side")) or 0) % 4
    if side ~= 0 then self:stand(side) end
end

local function stats() return Store.file:readSetting("sudoku_stats") or { best = {}, solved = {}, days = {} } end

function Sudoku:start(level)
    local today = Store.today()
    local daily = level == 0
    math.randomseed(daily and tonumber((today:gsub("-", ""))) or os.time())
    local real = daily and 1 + tonumber(today:sub(9, 10)) % 3 or level
    local given, answer = Sudoku.make(LEVELS[real][2])
    self.game = { given = given, answer = answer, cells = { unpack(given) }, notes = {}, past = {}, level = real, daily = daily and today or nil, slips = 0, spent = 0, last = os.time() }
    self.at, self.pencil, self.lock, self.hint, self.asking = nil, false, nil, nil, nil
    math.randomseed(os.time())
    self:keep()
end

function Sudoku:keep() Store.keep("sudoku", self.game) end

local function clock(s) return string.format("%d:%02d", math.floor(s / 60), s % 60) end

-- Time only runs while you're playing: a pause longer than two minutes doesn't count.
function Sudoku:beat()
    local g, now = self.game, os.time()
    local gap = now - (g.last or now)
    if gap > 0 and gap <= 120 then g.spent = (g.spent or 0) + gap end
    g.last = now
end

local function sees(a, b) return ROW[a] == ROW[b] or COL[a] == COL[b] or BOX[a] == BOX[b] end

function Sudoku:remember()
    local g = self.game
    local notes = {}
    for i = 1, 81 do notes[i] = g.notes[i] or 0 end
    g.past[#g.past + 1] = { cells = { unpack(g.cells) }, notes = notes }
    if #g.past > 40 then table.remove(g.past, 1) end
end

function Sudoku:possible(i)
    local c, used = self.game.cells, 0
    for j = 1, 81 do if c[j] > 0 and j ~= i and sees(i, j) then used = bor(used, lshift(1, c[j] - 1)) end end
    return band(bnot(used), 511)
end

local function where(i) return _("row") .. " " .. ROW[i] .. ", " .. _("column") .. " " .. COL[i] end

-- A hint that shows its reasoning: a mistake first, then the simplest next step there is.
function Sudoku:think()
    local g = self.game
    for i = 1, 81 do
        if g.given[i] == 0 and g.cells[i] > 0 and g.cells[i] ~= g.answer[i] then
            return { at = i, wrong = true, text = _("Look again at") .. " " .. where(i) .. ". " .. g.cells[i] .. " " .. _("can't stay there.") }
        end
    end
    for i = 1, 81 do
        if g.cells[i] == 0 then
            local can = self:possible(i)
            if COUNT[can] == 1 then return { at = i, digit = g.answer[i], text = _("Every other number is already in this cell's row, column or box. Only") .. " " .. g.answer[i] .. " " .. _("is left.") } end
        end
    end
    for _u, unit in ipairs{ { BOX, _("box") }, { ROW, _("row") }, { COL, _("column") } } do
        for u = 1, 9 do for d = 1, 9 do
            local spot, n = nil, 0
            for i = 1, 81 do
                if unit[1][i] == u then
                    if g.cells[i] == d then n = 9 elseif g.cells[i] == 0 and band(self:possible(i), lshift(1, d - 1)) ~= 0 then spot, n = i, n + 1 end
                end
            end
            if n == 1 then return { at = spot, digit = d, unit = unit[1], number = u, text = _("In this") .. " " .. unit[2] .. ", " .. d .. " " .. _("fits in just one cell: this one.") } end
        end end
    end
    for i = 1, 81 do if g.cells[i] == 0 then return { at = i, digit = g.answer[i], text = _("This one needs a long chain of what-ifs, so here is one cell for free:") .. " " .. g.answer[i] .. "." } end end
end

-- Drawing ----------------------------------------------------------------------------------

-- Upright, the board is nearly as wide as the screen, with the name above it and the numbers under it. On its
-- side it is nearly as tall, with everything else beside it. The places stay along the bottom, so you can go and
-- read and come back to the same game.
function Sudoku:compose()
    if not self.game or self.game.done then return self:lobby() end
    self:beat()
    local W, H = self.W, self.H
    local wide, foot = W > H, H - Page.NAV
    local cell = math.floor((wide and foot - px(16) or math.min(W - px(62), foot - px(366))) / 9)
    local long = cell * 9
    local x0 = math.floor(((wide and foot or W) - long) / 2)
    local y0 = wide and x0 or px(126)
    -- Where everything that isn't the board goes: from where, and how wide
    local left = wide and x0 + long + px(24) or self.M
    local room = wide and W - left - px(22) or W - 2 * self.M
    self:top(left, room, wide)
    self:board(x0, y0, cell)

    local y = wide and px(210) or y0 + long + px(10)
    local bottom = wide and y0 + long or foot
    if self.asking then
        self:say("i-close", _("Stop here? This puzzle will be thrown away."), left, y, room, bottom, wide, { _("Keep playing"), "stay" }, { _("Stop"), "stop" })
    elseif self.hint then
        self:say("i-bulb", self.hint.text, left, y, room, bottom, wide, { _("I see it"), "hint" }, { self.hint.wrong and _("Clear it") or _("Put it in"), "apply" })
    elseif wide then
        -- Four buttons two by two, and the numbers like a telephone's, ending where the board ends
        local gap = px(12)
        local w, h = (room - gap) / 2, px(100)
        for i, t in ipairs(self:buttons()) do self:tool(t, left + (i - 1) % 2 * (w + gap), y + math.floor((i - 1) / 2) * (h + gap), w, h, true) end
        local from = px(460)
        local kw, high = (room - 2 * gap) / 3, math.floor((bottom - from - 2 * gap) / 3)
        for v = 1, 9 do self:key(v, left + (v - 1) % 3 * (kw + gap), from + math.floor((v - 1) / 3) * (high + gap), kw, high) end
    else
        local tools, high = self:buttons(), px(78)
        local w = long / #tools
        for i, t in ipairs(tools) do self:tool(t, x0 + (i - 1) * w, y, w, high) end
        y = y + high + px(8)
        for v = 1, 9 do self:key(v, x0 + (v - 1) * cell + px(4), y, cell - px(8), bottom - px(6) - y) end
    end
end

-- The name, the time and the mistakes, then turning the screen and throwing the game away. On its side the name has a
-- line of its own.
function Sudoku:top(left, room, wide)
    local g, W, right = self.game, self.W, left + room
    local name, time = g.daily and _("Today's puzzle") or LEVELS[g.level][1], clock(g.spent or 0)
    local slips = g.slips == 0 and _("No mistakes") or g.slips .. " " .. (g.slips == 1 and _("mistake") or _("mistakes"))
    self:icon("i-turn", right - px(112), px(62), 50, 0x11)
    self:hit(right - px(160), 0, px(95), px(110), "turn")
    self:icon("i-close", right - px(18), px(62), 42, 0x11)
    self:hit(right - px(65), 0, W - right + px(65), px(110), "leave")
    if wide then
        local tw = self:text(time, left, px(80), 48, { color = self.DIM })
        self:text(slips, left + tw + px(30), px(78), 34, { color = self.DIM })
        self:text(name, left, px(168), 56, { face = "display", color = BLACK, width = room })
    else
        self:text(name, left, px(90), 56, { face = "display", color = BLACK, width = px(500) })
        self:text(time, W / 2 + px(60), px(88), 46, { align = "center", color = self.DIM })
        self:text(slips, right - px(170), px(86), 34, { align = "right", color = self.DIM })
    end
end

function Sudoku:board(x0, y0, cell)
    local g, h, at = self.game, self.hint, self.at
    local long = cell * 9
    local digit = self.lock or at and g.cells[at] > 0 and g.cells[at] or nil
    for i = 1, 81 do
        local x, y, n = x0 + (COL[i] - 1) * cell, y0 + (ROW[i] - 1) * cell, g.cells[i]
        local tone = 0xFF
        if h and not h.wrong then if h.unit and h.unit[i] == h.number or not h.unit and sees(i, h.at) then tone = NEAR end
        elseif at and sees(i, at) then tone = NEAR end
        if digit and n == digit then tone = SAME end
        if h and i == h.at or not h and i == at then tone = HERE end
        self.bb:paintRect(x, y, cell, cell, Blitbuffer.Color8(tone))
        if n > 0 then
            local fixed = g.given[i] > 0
            local wrong = not fixed and n ~= g.answer[i]
            self:text(tostring(n), x + cell / 2, y + cell / 2 + px(32), 90, { align = "center", bold = true, color = wrong and self.DIM or BLACK }) -- every number alike, the puzzle's and yours
            if wrong then Scene.stroke(self.bb, { { x + px(26), y + cell - px(26) }, { x + cell - px(26), y + px(26) } }, px(6), 0x00, i, px(1.5)) end
        else
            local notes = g.notes[i] or 0
            if notes > 0 then
                for v = 1, 9 do
                    if band(notes, lshift(1, v - 1)) ~= 0 then
                        self:text(tostring(v), x + ((v - 1) % 3 + 0.5) * cell / 3, y + (math.floor((v - 1) / 3) + 0.82) * cell / 3 - px(2), 35, { align = "center", bold = true, color = v == digit and BLACK or self.SLATE })
                    end
                end
            end
        end
        self:hit(x, y, cell, cell, "cell", i)
    end
    for _p, thick in ipairs{ false, true } do -- the thick lines last, so nothing crosses them
        local w, tone = px(thick and 7 or 3), thick and BLACK or LINE
        for i = 1, 8 do if (i % 3 == 0) == thick then
            self:rect(x0 + i * cell - w / 2, y0, w, long, tone)
            self:rect(x0, y0 + i * cell - w / 2, long, w, tone)
        end end
    end
    -- The board's round edge: what sticks out past the corners is wiped away, then the line goes on.
    local r = px(20)
    for dy = 0, r do for dx = 0, r do
        if (r - dx) ^ 2 + (r - dy) ^ 2 > r * r then
            for _i, p in ipairs{ { x0 + dx, y0 + dy }, { x0 + long - 1 - dx, y0 + dy }, { x0 + dx, y0 + long - 1 - dy }, { x0 + long - 1 - dx, y0 + long - 1 - dy } } do self.bb:setPixel(p[1], p[2], Blitbuffer.COLOR_WHITE) end
        end
    end end
    self:frame(x0 - px(3), y0 - px(3), long + px(6), long + px(6), 7, 23, BLACK)
    local cursor = h and h.at or at
    if cursor then self:frame(x0 + (COL[cursor] - 1) * cell + px(3), y0 + (ROW[cursor] - 1) * cell + px(3), cell - px(6), cell - px(6), 7, 12, BLACK) end
end

-- { drawing, name, what, greyed, switched on }
function Sudoku:buttons()
    return { { "i-undo", _("Undo"), "undo", #self.game.past == 0 }, { "i-erase", _("Erase"), "number" }, { "i-pencil", _("Notes"), "pencil", nil, self.pencil }, { "i-bulb", _("Hint"), "hint" } }
end

-- The drawing and its name side by side, so the row stays low
function Sudoku:tool(t, x, y, w, h, boxed)
    if t[5] then self:rect(x + (boxed and 0 or px(14)), y, w - (boxed and 0 or px(28)), h, self.SLATE, 28)
    elseif boxed then self:rect(x, y, w, h, self.MIST, 28) end
    local left = x + (w - px(60) - self:text(t[2], 0, 0, 34, { measure = true })) / 2
    self:icon(t[1], left + px(22), y + h / 2, 46, t[5] and 255 or t[4] and 0x99 or 0x11)
    self:text(t[2], left + px(60), y + h / 2 + px(12), 34, { color = t[5] and self.WHITE or t[4] and Blitbuffer.Color8(0x99) or BLACK })
    self:hit(x, y, w, h, t[3], 0)
end

-- A number to put in, with a dot under it for each one of it that is still to come: three to a row, filled from
-- the top left.
function Sudoku:key(v, x, y, w, h)
    local g, at, n = self.game, self.at, 9
    for i = 1, 81 do if g.cells[i] == v then n = n - 1 end end
    local digit = self.lock or at and g.cells[at] > 0 and g.cells[at] or nil
    local locked = self.lock == v
    if n > 0 or locked then self:rect(x, y, w, h, locked and self.SLATE or digit == v and self.PALE or self.MIST, 22) end
    local base = y + math.floor(h * 0.43)
    self:text(tostring(v), x + w / 2, base, 68, { align = "center", bold = true, color = locked and self.WHITE or n <= 0 and self.PALE or BLACK })
    local d, gap = px(15), px(7)
    local from = x + (w - 3 * d - 2 * gap) / 2
    for k = 0, n - 1 do self:rect(from + k % 3 * (d + gap), base + px(14) + math.floor(k / 3) * (d + gap), d, d, locked and self.WHITE or self.INK, 8) end
    self:hit(x, y, w, h, "number", v)
end

-- Something to say and two answers to it, where the buttons and numbers were.
function Sudoku:say(icon, text, x, y, w, bottom, wide, no, yes)
    local gap, high = px(wide and 14 or 24), px(wide and 96 or 90)
    if wide then
        self:icon(icon, x + px(30), y + px(80), 60, 0x11)
        self:para(text, x, y + px(150), w, 40, { height = px(420), line = 0.25, color = BLACK })
        self:button(no[1], x, bottom - 2 * high - gap, w, high, no[2])
        self:button(yes[1], x, bottom - high, w, high, yes[2], nil, true)
    else
        self:icon(icon, x + px(24), y + px(44), 58, 0x11)
        self:para(text, x + px(76), y + px(8), w - px(76), 38, { height = px(112), line = 0.2, color = BLACK })
        local half = (w - gap) / 2
        self:button(no[1], x, y + px(130), half, high, no[2])
        self:button(yes[1], x + half + gap, y + px(130), half, high, yes[2], nil, true)
    end
end

function Sudoku:turn()
    self:stand(NEXT[self.side])
    Store.keep("sudoku_side", self.side)
    self:wipe()
    UIManager:setDirty(self, function() return "full", self.dimen end) -- everything moved, so the whole screen is cleared
end

function Sudoku:back() self.app:go("puzzles") end

function Sudoku:lobby()
    local W, M, g, st = self.W, self.M, self.game, stats()
    local wide = W > self.H
    local land = self:header(_("Sudoku"), "sudoku", 127, px(262), _("Puzzles"), { moon = { 0.72, 62, 36 } })
    for i, at in ipairs{ 0.6, 0.66, 0.93 } do self:plant(land, Scene.tree("todo", os.date("*t").month), at, 50 + i * 6, 1 + i % 2, 0x66, i == 2) end
    local y = px(286)
    if g and g.done then
        self:icon("d-star", M + px(60), y + px(60), 110, 0x33)
        self:text(_("Solved in") .. " " .. clock(g.spent or 0), M + px(140), y + px(60), 58, { face = "display" })
        self:text((g.slips or 0) == 0 and _("Without a single mistake.") or g.slips .. " " .. (g.slips == 1 and _("mistake along the way.") or _("mistakes along the way.")), M + px(140), y + px(108), 34, { color = self.DIM })
        y = y + px(150)
    end
    local today = Store.today()
    local run, d = 0, st.days[today] and today or Store.shift(today, -1)
    while st.days[d] and run < 999 do run, d = run + 1, Store.shift(d, -1) end
    local cards = { { 0, _("Today's puzzle"), st.days[today] and _("Done for today") or run > 0 and run .. " " .. (run == 1 and _("day in a row") or _("days in a row")) or _("A new one every day") } }
    for i, l in ipairs(LEVELS) do cards[i + 1] = { i, l[1], st.solved[i] and st.solved[i] .. " " .. _("solved") .. ", " .. _("best") .. " " .. clock(st.best[i]) or ({ _("A warm-up"), _("Takes some thought"), _("Bring a pencil") })[i] } end
    -- One under the other, or two by two on its side
    local cols, gap = wide and 2 or 1, px(22)
    local w, h = math.floor((W - 2 * M - (cols - 1) * gap) / cols), px(wide and 250 or 216)
    for i, c in ipairs(cards) do
        local x, top = M + (i - 1) % cols * (w + gap), y + math.floor((i - 1) / cols) * (h + gap)
        self:rect(x, top, w, h, self.MIST, 36)
        -- A tiny board, fuller for the easier ones
        local s = px(17)
        local bx, by = x + px(34), top + math.floor((h - s * 9) / 2)
        self:rect(bx - px(4), by - px(4), s * 9 + px(5), s * 9 + px(5), self.WHITE, 8)
        for k = 0, 80 do
            local filled = (k * 37 + i * 11) % 81 < ({ 34, 44, 33, 24 })[i]
            self:rect(bx + k % 9 * s, by + math.floor(k / 9) * s, s - px(3), s - px(3), filled and (k % 7 == 0 and self.GREY or self.PALE) or self.MIST, 3)
        end
        self:text(c[2], x + px(230), top + h / 2 - px(2), 56, { face = "display", width = w - px(320) })
        self:text(c[3], x + px(230), top + h / 2 + px(48), 34, { color = self.DIM, width = w - px(320) })
        self:icon("i-right", x + w - px(56), top + h / 2, 48, 0x55)
        self:hit(x, top, w, h, "start", c[1])
    end
    y = y + math.ceil(#cards / cols) * (h + gap)
    self:button(_("Turn the screen"), (W - px(500)) / 2, y + px(6), px(500), px(92), "turn", nil, false, "i-turn")
end

-- Playing ----------------------------------------------------------------------------------

function Sudoku:write(i, n)
    local g = self.game
    if g.given[i] > 0 then return end
    self:remember()
    if n == 0 then g.cells[i], g.notes[i] = 0, 0
    elseif self.pencil then
        if g.cells[i] == 0 then g.notes[i] = bit.bxor(g.notes[i] or 0, lshift(1, n - 1)) end
    else
        local new = g.cells[i] == n and 0 or n
        g.cells[i] = new
        if new > 0 then
            if new ~= g.answer[i] then g.slips = (g.slips or 0) + 1
            else for j = 1, 81 do if g.notes[j] and sees(i, j) then g.notes[j] = band(g.notes[j], bnot(lshift(1, new - 1))) end end end
        end
    end
    for j = 1, 81 do if g.cells[j] ~= g.answer[j] then return end end
    g.done, g.past = true, {}
    local st, today = stats(), Store.today()
    st.solved[g.level] = (st.solved[g.level] or 0) + 1
    st.best[g.level] = math.min(st.best[g.level] or 1e9, g.spent or 0)
    if g.daily == today then st.days[today] = true end
    Store.keep("sudoku_stats", st)
    Store.autoDone("sudoku", today)
    Store.autoDone("puzzle", today)
    self.lock, self.at = nil, nil
end

function Sudoku:tapped(what, arg)
    local g = self.game
    if what == "start" then self:start(arg) self:refresh() return end
    if what == "turn" then self:turn() return end
    if not g then return end
    -- Asked on the page itself, so the question stands the same way up as the board
    if what == "leave" then self.asking, self.hint = true, nil; self:refresh() return end
    if what == "stop" and self.asking then self.asking, self.game = nil, nil; self:keep(); self:refresh() return end
    self.asking = nil
    if what == "cell" then
        self.hint = nil
        if self.lock and g.given[arg] == 0 then self.at = arg; self:write(arg, self.lock) else self.at = arg end
    elseif what == "pencil" then self.pencil = not self.pencil
    elseif what == "undo" then
        local last = table.remove(g.past)
        if last then g.cells, g.notes = last.cells, last.notes end
    elseif what == "hint" then self.hint = not self.hint and self:think() or nil
    elseif what == "apply" and self.hint then
        local h = self.hint
        self.hint, self.pencil, self.at = nil, false, h.at
        if h.wrong then self:write(h.at, 0) elseif g.cells[h.at] ~= h.digit then self:write(h.at, h.digit) end
    elseif what == "number" then
        if self.lock and arg > 0 then self.lock = self.lock ~= arg and arg or nil
        elseif self.at then self:write(self.at, arg) end
    end
    self:keep()
    self:refresh()
end

-- Hold a number to lock it, then tap every cell it belongs in.
function Sudoku:held(what, arg)
    if what ~= "number" or arg == 0 or not self.game then return end
    self.lock = self.lock ~= arg and arg or nil
    self:refresh()
end

return Sudoku
