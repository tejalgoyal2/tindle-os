-- A quiet street of roofs for every week. A cat sits on the roof of today, with one window lit
-- underneath.
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local Rooftops = { title = "Rooftops" }

-- Days side by side. Houses begin and end between two of them, so none is cut under a number or the cat.
local function columns(o)
    local M = o.lead and o.M or 0
    local n = o.lead and 7 or 9
    return M, (o.W - 2 * M) / n, n
end

-- A few wide houses along one line, gently pointed or with sloped ends, a narrow gap between them.
local function street(o, base, rise, roll, k)
    local c, M, col, n = Scene.line(o.W), columns(o)
    local d = -1 - floor(roll() * 2)
    while d <= n do
        local wide, point = 2 + floor(roll() * 2), roll() < 0.6
        local a, b = M + d * col, M + (d + wide) * col
        local eave, up = base - roll() * 5 * k, rise * (0.7 + roll() * 0.3)
        for x = max(0, floor(a)), min(o.W, floor(b)) - 1 do
            local t = (x - a) / (b - a)
            local f = point and 1 - abs(2 * t - 1) or min(1, t / 0.18, (1 - t) / 0.18) * 0.8
            c[x] = eave - up * f + ((x - a < 4 * k or b - x < 4 * k) and 6 * k or 0)
        end
        d = d + wide
    end
    return c
end

function Rooftops.shape(o, roll, k)
    local tall, weeks = o.tall or 1, {}
    -- With days to write on them the roofs stay lower, the closer the weeks are.
    local rise = o.lead and max(12 * k, min(30 * k, o.pitch - 94 * k)) or 26 * k
    for i = 1, o.weeks do weeks[i] = street(o, o.first + (i - 1) * o.pitch + 12 * k, rise, roll, k) end
    -- Far off, one low row of roofs. The second far line is the first week's own, so it never shows.
    local far, x = Scene.line(o.W), 0
    while x < o.W do
        local w, h, up = (150 + roll() * 170) * k, (30 + roll() * 30) * k * tall, (roll() < 0.6 and 24 or 0) * k * tall
        for i = floor(x), min(o.W, floor(x + w)) - 1 do far[i] = o.first - h - up * (1 - abs(2 * (i - x) / w - 1)) end
        x = floor(x + w)
    end
    return { far, weeks[1] }, weeks
end

-- One chimney a week at most, in the roof's own grey and at the far side of a day from its number.
function Rooftops.after(bb, o, _far, weeks, k)
    local dark = o.hour == "night" or o.hour == "dusk"
    local M, col, n = columns(o)
    local roll = Scene.dice(o.year * 77 + o.month)
    for i = 1, #weeks do
        local at = (i * 3 + o.month + floor(roll() * 2)) % n -- never one right under another
        local x, near = floor(M + (at + 0.86) * col), #weeks > 1 and (i - 1) / (#weeks - 1) or 1
        if roll() < 0.8 and x < o.W - 20 * k then
            local top, tone = weeks[i][x], (dark and 0x66 or 0x99) - (dark and 0x11 or 0x33) * near
            Scene.round(bb, x - 10 * k, top - 18 * k, 20 * k, 24 * k, k, tone)
            Scene.round(bb, x - 13 * k, top - 23 * k, 26 * k, 7 * k, 2 * k, tone - 0x11)
        end
    end
end

-- The cat on the ridge, and a window lit in the house below. The strip atop other pages is all roof.
function Rooftops.today(bb, o, x, y, size)
    if o.lead then
        local wx, wy, w, h = x + px(8) * size, y + px(28) * size, px(20) * size, px(26) * size
        if o.hour == "night" or o.hour == "dusk" then Scene.glow(bb, wx + w / 2, wy + h / 2, px(40) * size, 0.45) end
        Scene.round(bb, wx, wy, w, h, px(7) * size, 0xEE)
    end
    Scene.stand(bb, "@rooftops/cat", x - px(12) * size, y + px(5) * size, px(o.lead and 62 or 54) * size, 0x11, 250)
end

return Rooftops
