-- Sudoku, made on the Kindle, one answer guaranteed. The game waits where you left it.
local bit = require("bit")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
local px = Page.px
local band, bor, bnot, lshift = bit.band, bit.bor, bit.bnot, bit.lshift

local Sudoku = Page:extend{ place = "sudoku" }
local LEVELS = { { _("Easy"), 38 }, { _("Medium"), 31 }, { _("Hard"), 26 } }
local CELL, X0, Y0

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
    CELL = math.floor((self.W - px(76)) / 9)
    X0, Y0 = math.floor((self.W - CELL * 9) / 2), px(146)
end

local function stats() return Store.file:readSetting("sudoku_stats") or { best = {}, solved = {}, days = {} } end

function Sudoku:start(level)
    local today = Store.today()
    local daily = level == 0
    math.randomseed(daily and tonumber((today:gsub("-", ""))) or os.time())
    local real = daily and 1 + tonumber(today:sub(9, 10)) % 3 or level
    local given, answer = Sudoku.make(LEVELS[real][2])
    self.game = { given = given, answer = answer, cells = { unpack(given) }, notes = {}, past = {}, level = real, daily = daily and today or nil, slips = 0, spent = 0, last = os.time() }
    self.at, self.pencil, self.lock, self.hint = nil, false, nil, nil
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

function Sudoku:compose()
    if not self.game or self.game.done then return self:lobby() end
    local g, W, M = self.game, self.W, self.M
    self:beat()
    -- One quiet line above the board
    self:text(g.daily and _("Today's puzzle") or LEVELS[g.level][1], M, px(94), 60, { face = "display" })
    self:text(clock(g.spent or 0), W / 2 + px(60), px(92), 44, { align = "center", color = self.GREY })
    self:text(g.slips == 0 and _("No slips") or g.slips .. " " .. (g.slips == 1 and _("slip") or _("slips")), W - M - px(76), px(90), 34, { align = "right", color = self.GREY })
    self:icon("i-close", W - M - px(18), px(78), 40, 0x55)
    self:hit(W - px(130), 0, px(130), px(140), "leave")

    local at, h = self.at, self.hint
    local digit = self.lock or at and g.cells[at] > 0 and g.cells[at] or nil
    for i = 1, 81 do
        local x, y, n = X0 + (COL[i] - 1) * CELL, Y0 + (ROW[i] - 1) * CELL, g.cells[i]
        local tone = BOX[i] % 2 == 0 and 0xFF or 0xEE
        if h and not h.wrong then if h.unit and h.unit[i] == h.number or not h.unit and sees(i, h.at) then tone = 0xDD end
        elseif at and sees(i, at) then tone = 0xDD end
        if digit and n == digit then tone = 0xAA end
        if h and i == h.at then tone = 0x99 elseif not h and i == at then tone = 0x88 end
        self.bb:paintRect(x, y, CELL, CELL, Blitbuffer.Color8(tone))
        if n > 0 then
            local fixed = g.given[i] > 0
            local wrong = not fixed and n ~= g.answer[i]
            self:text(tostring(n), x + CELL / 2, y + CELL / 2 + px(26), 72, { align = "center", bold = fixed, face = not fixed and "display" or nil, color = fixed and self.INK or wrong and self.GREY or Blitbuffer.Color8(0x33) })
            if wrong then Scene.stroke(self.bb, { { x + px(26), y + CELL - px(26) }, { x + CELL - px(26), y + px(26) } }, px(5), 0x11, i, px(1.5)) end
        else
            local notes = g.notes[i] or 0
            if notes > 0 then
                for v = 1, 9 do
                    if band(notes, lshift(1, v - 1)) ~= 0 then
                        self:text(tostring(v), x + ((v - 1) % 3 + 0.5) * CELL / 3, y + (math.floor((v - 1) / 3) + 0.8) * CELL / 3 - px(2), 30, { align = "center", bold = v == digit, color = v == digit and self.INK or self.GREY })
                    end
                end
            end
        end
        self:hit(x, y, CELL, CELL, "cell", i)
    end
    for i = 1, 8 do
        local thick = i % 3 == 0
        local w, tone = px(thick and 5 or 2), Blitbuffer.Color8(thick and 0x33 or 0xAA)
        self:rect(X0 + i * CELL - w / 2, Y0, w, CELL * 9, tone)
        self:rect(X0, Y0 + i * CELL - w / 2, CELL * 9, w, tone)
    end
    local cursor = h and h.at or at
    if cursor then self:frame(X0 + (COL[cursor] - 1) * CELL + px(2), Y0 + (ROW[cursor] - 1) * CELL + px(2), CELL - px(4), CELL - px(4), 6, 10) end
    self:rect(X0 - px(6), Y0 - px(6), CELL * 9 + px(12), px(20), self.WHITE); self:rect(X0 - px(6), Y0, CELL * 9 + px(12), px(1), self.WHITE)
    self:edge()
    self:below(Y0 + CELL * 9 + px(14), digit)
end

-- The board's round edge: what sticks out past the corners is wiped away, then the line goes on.
function Sudoku:edge()
    local r, long = px(22), CELL * 9
    for i = 1, 81 do
        if (ROW[i] == 1) then -- the top strip above was wiped; put the first row's tones back
            local x, y = X0 + (COL[i] - 1) * CELL, Y0
            local c = self.bb:getPixel(x + px(12), y + px(18)).a
            self.bb:paintRect(x, y, CELL, px(15), Blitbuffer.Color8(c))
        end
    end
    for _i, k in ipairs{ 3, 6 } do self:rect(X0 + k * CELL - px(2.5), Y0, px(5), px(16), Blitbuffer.Color8(0x33)) end
    for dy = 0, r do for dx = 0, r do
        if (r - dx) ^ 2 + (r - dy) ^ 2 > r * r then
            for _i, p in ipairs{ { X0 + dx, Y0 + dy }, { X0 + long - 1 - dx, Y0 + dy }, { X0 + dx, Y0 + long - 1 - dy }, { X0 + long - 1 - dx, Y0 + long - 1 - dy } } do self.bb:setPixel(p[1], p[2], Blitbuffer.COLOR_WHITE) end
        end
    end end
    self:frame(X0 - px(2), Y0 - px(2), long + px(4), long + px(4), 6, 24)
end

function Sudoku:below(y, digit)
    local g, W, h = self.game, self.W, self.hint
    if h then
        self:icon("i-bulb", self.M + px(24), y + px(40), 58, 0x33)
        self:para(h.text, self.M + px(76), y + px(8), W - 2 * self.M - px(76), 36, { height = px(110), line = 0.2 })
        local w = (W - 2 * self.M - px(24)) / 2
        self:button(_("I see it"), self.M, y + px(130), w, px(92), "hint")
        self:button(h.wrong and _("Clear it") or _("Put it in"), self.M + w + px(24), y + px(130), w, px(92), "apply", nil, true)
        return
    end
    local tools = { { "i-undo", _("Undo"), "undo", #g.past == 0 }, { "i-erase", _("Erase"), "number" }, { "i-pencil", _("Notes"), "pencil", nil, self.pencil }, { "i-wand", _("Fill notes"), "fill" }, { "i-bulb", _("Hint"), "hint" } }
    local w = (W - 2 * X0) / #tools
    for i, t in ipairs(tools) do
        local x = X0 + (i - 0.5) * w
        if t[5] then self:rect(x - w / 2 + px(14), y, w - px(28), px(100), self.SLATE, 30) end
        self:icon(t[1], x, y + px(34), 48, t[5] and 255 or t[4] and 0xBB or 0x33)
        self:text(t[2], x, y + px(86), 27, { align = "center", color = t[5] and self.WHITE or t[4] and self.PALE })
        self:hit(x - w / 2, y - px(6), w, px(110), t[3], 0)
    end
    y = y + px(112)
    local left = {}
    for v = 1, 9 do left[v] = 9 end
    for i = 1, 81 do if g.cells[i] > 0 then left[g.cells[i]] = left[g.cells[i]] - 1 end end
    for v = 1, 9 do
        local x, n = X0 + (v - 1) * CELL, math.max(0, left[v])
        local locked = self.lock == v
        if n > 0 or locked then self:rect(x + px(4), y, CELL - px(8), px(118), locked and self.SLATE or digit == v and self.PALE or self.MIST, 22) end
        self:text(tostring(v), x + CELL / 2, y + px(62), 60, { align = "center", face = "display", color = locked and self.WHITE or n == 0 and self.PALE })
        -- How many are still to come: a little box that empties as you go.
        if n > 0 then for k = 0, 8 do
            local on = k < n
            self:rect(x + CELL / 2 - px(20) + k % 3 * px(15), y + px(76) + math.floor(k / 3) * px(12), px(9), px(9), on and (locked and self.WHITE or self.GREY) or (locked and self.GREY or self.PALE), 5)
        end end
        self:hit(x, y - px(4), CELL, px(130), "number", v)
    end
end

function Sudoku:lobby()
    local W, M, g, st = self.W, self.M, self.game, stats()
    local land = self:header(_("Sudoku"), "sudoku", 127, px(262), self:via(), { moon = { 0.72, 62, 36 } })
    for i, at in ipairs{ 0.6, 0.66, 0.93 } do self:plant(land, Scene.tree("todo", os.date("*t").month), at, 50 + i * 6, 1 + i % 2, 0x66, i == 2) end
    local y = px(286)
    if g and g.done then
        self:icon("d-star", M + px(60), y + px(60), 110, 0x33)
        self:text(_("Solved in") .. " " .. clock(g.spent or 0), M + px(140), y + px(60), 58, { face = "display" })
        self:text((g.slips or 0) == 0 and _("Without a single slip.") or g.slips .. " " .. (g.slips == 1 and _("slip along the way.") or _("slips along the way.")), M + px(140), y + px(108), 34, { color = self.GREY })
        y = y + px(150)
    end
    local today = Store.today()
    local run, d = 0, st.days[today] and today or Store.shift(today, -1)
    while st.days[d] and run < 999 do run, d = run + 1, Store.shift(d, -1) end
    local cards = { { 0, _("Today's puzzle"), st.days[today] and _("Done for today") or run > 0 and run .. " " .. (run == 1 and _("day in a row") or _("days in a row")) or _("A new one every day") } }
    for i, l in ipairs(LEVELS) do cards[i + 1] = { i, l[1], st.solved[i] and st.solved[i] .. " " .. _("solved") .. ", " .. _("best") .. " " .. clock(st.best[i]) or ({ _("A warm-up"), _("Takes some thought"), _("Bring a pencil") })[i] } end
    for i, c in ipairs(cards) do
        local h = px(216)
        self:rect(M, y, W - 2 * M, h, self.MIST, 36)
        -- A tiny board, fuller for the easier ones
        local s, bx, by = px(17), M + px(34), y + px(32)
        self:rect(bx - px(4), by - px(4), s * 9 + px(5), s * 9 + px(5), self.WHITE, 8)
        for k = 0, 80 do
            local filled = (k * 37 + i * 11) % 81 < ({ 34, 44, 33, 24 })[i]
            self:rect(bx + k % 9 * s, by + math.floor(k / 9) * s, s - px(3), s - px(3), filled and (k % 7 == 0 and self.GREY or self.PALE) or self.MIST, 3)
        end
        self:text(c[2], M + px(230), y + px(106), 56, { face = "display" })
        self:text(c[3], M + px(230), y + px(156), 34, { color = self.GREY })
        self:icon("i-right", W - M - px(56), y + h / 2, 48, 0x55)
        self:hit(M, y, W - 2 * M, h, "start", c[1])
        y = y + h + px(22)
    end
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
    self.lock, self.at = nil, nil
end

function Sudoku:tapped(what, arg)
    local g = self.game
    if what == "start" then self:start(arg) self:refresh() return end
    if not g then return end
    if what == "leave" then
        self.app:sure(_("Stop here? This puzzle will be thrown away."), _("Stop"), function() self.game = nil; self:keep(); self:refresh() end)
        return
    elseif what == "cell" then
        self.hint = nil
        if self.lock and g.given[arg] == 0 then self.at = arg; self:write(arg, self.lock) else self.at = arg end
    elseif what == "pencil" then self.pencil = not self.pencil
    elseif what == "undo" then
        local last = table.remove(g.past)
        if last then g.cells, g.notes = last.cells, last.notes end
    elseif what == "fill" then
        self:remember()
        for i = 1, 81 do g.notes[i] = g.cells[i] == 0 and self:possible(i) or 0 end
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
