-- Cut from paper: a sheet for every week, each with one simple edge, laid over the last. Today is
-- the one round thing, resting on its week.
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min, sqrt, abs = math.floor, math.max, math.min, math.sqrt, math.abs

local Shapes = { title = "Shapes", pale = true }

-- A piece of a circle, `wide` to each side and `up` high at the top, x away from its middle.
local function arc(x, wide, up)
    if abs(x) >= wide then return 0 end
    local r = (wide * wide + up * up) / (2 * up)
    return sqrt(r * r - x * x) - r + up
end

-- The edges a sheet can have: how high it stands at x. `a` is where, from 0 to 1; `gap` is a place between two days.
local CUTS = {
    function(x, a, W, up) return arc(x - (0.3 + 0.4 * a) * W, 0.4 * W, up) end, -- one wide arc
    function(x, a, _W, up, gap) return (x < gap) == (a < 0.5) and up or 0 end, -- a step
    function(x, _a, W, up) return arc(x % (W / 4) - W / 8, W / 8, up * 0.8) end, -- four in a row
    function(x, a, W, up) return (a < 0.5 and x / W or 1 - x / W) * up end, -- a slope
    function(x, a, W, up) return arc(x - (a < 0.5 and 0.24 or 0.76) * W, 0.15 * W, up) end, -- a small one
    function(x, a, W, up) return up - arc(x - (0.35 + 0.3 * a) * W, 0.3 * W, up) end, -- a hollow
}
-- From the nearest sheet back. Two that touch are never the same.
local TONES = { 0xEE, 0xBB, 0xDD, 0xBB, 0xCC, 0xEE }

function Shapes.shape(o, roll, k)
    local tall, weeks, rise, n = o.tall or 1, {}, max(14 * k, min(46 * k, o.pitch - 76 * k)), 0
    local function cut(kind, base, up)
        local c, a, M = Scene.line(o.W), roll(), o.lead and o.M or 0
        local gap = floor(M + (floor(2 + 3 * a) + 0.74) * (o.W - 2 * M) / 7)
        for x = 0, o.W - 1 do c[x] = base - CUTS[kind](x, a, o.W, up, gap) end
        return c
    end
    local far = { Scene.line(o.W), cut(roll() < 0.6 and 4 or 1, o.first - 22 * k * tall, 66 * k * tall) }
    local r, at = 170 * k * tall, (0.3 + 0.12 * roll()) * o.W
    for x = 0, o.W - 1 do far[1][x] = o.first + 20 * k - sqrt(max(0, r * r - (x - at) ^ 2)) end
    for i = 1, o.weeks do
        n = (n + floor(roll() * 4)) % 5 + 1 -- never the same one twice in a row
        if i == 1 and n > 4 then n = 1 end
        weeks[i] = cut(n, o.first + (i - 1) * o.pitch + rise * 0.45, rise)
    end
    return far, weeks
end

function Shapes.hill(h, _near, o)
    local back = o.weeks - floor((h[5] - o.first) / o.pitch + 0.5)
    h[2] = TONES[h[5] == o.H and 1 or max(1, min(6, back + 1))]
    h[3] = h[2]
end

-- Each sheet has a bright cut edge, and throws a soft shadow on the ones behind it.
function Shapes.after(bb, o, far, weeks, k)
    local W, H, deep, much = o.W, floor(o.H), 18 * k, (o.hour == "night" or o.hour == "dusk") and 0.42 or 0.32
    local all, falls = { far[1], far[2] }, {}
    for i = 1, #weeks do all[#all + 1] = weeks[i] end
    for i = 1, #all do -- where an edge goes straight down, its shadow falls sideways
        falls[i] = {}
        for x = 1, W - 1 do if abs(all[i][x] - all[i][x - 1]) > 8 * k then falls[i][#falls[i] + 1] = x end end
    end
    for x = 0, W - 1 do
        local free = H
        for i = #all, 1, -1 do
            local c = all[i]
            local top, beside, high = c[x], nil, nil
            for _, f in ipairs(falls[i]) do
                local other = x < f and c[f] or c[f - 1]
                local d = x < f and f - x or x - f + 1
                if other < top and d < deep then beside, high = d, other end
            end
            for y = max(0, floor((high or top) - deep)), min(H, free, floor(top)) - 1 do
                local d = top - y - 0.5
                if high then d = min(d, y > high and beside or sqrt(beside * beside + (high - y) ^ 2)) end
                if d < deep then
                    local q = Scene.row(bb, y)
                    q[x] = floor(q[x] * (1 - much * (1 - d / deep) ^ 2) / 17 + 0.5) * 17
                end
            end
            if i > 1 then
                for y = max(0, floor(top + 0.5)), min(H, free, floor(top + 0.5 + 2 * k)) - 1 do Scene.row(bb, y)[x] = 255 end
            end
            free = min(free, floor(top))
        end
    end
end

function Shapes.today(bb, o, x, y, size)
    local r, mine = px(28) * size, nil
    for i = 1, #o.crests do if abs(o.crests[i][floor(x)] - y) < 1 then mine = o.crests[i] end end
    y = y - r + px(1)
    if mine then -- it rests on the paper, wherever that first touches it
        for d = -floor(r), floor(r) do y = min(y, mine[max(0, min(o.W - 1, floor(x + d)))] - sqrt(r * r - d * d) + px(1)) end
    end
    for Y = max(0, floor(y - 1.5 * r)), min(bb:getHeight(), floor(y + r)) - 1 do
        local q = Scene.row(bb, Y)
        for X = max(0, floor(x - 1.6 * r)), min(bb:getWidth(), floor(x + 1.6 * r)) - 1 do
            local d = sqrt((X - x) ^ 2 + (Y - y) ^ 2)
            local a, s = max(0, min(1, r - d + 0.5)), max(0, 1 - max(0, d - r) / (0.5 * r)) ^ 2 * 0.3
            q[X] = floor((q[X] * (1 - s) * (1 - a) + (d > r - px(2) and 0xBB or 0x55) * a) / 17 + 0.5) * 17
        end
    end
end

return Shapes
