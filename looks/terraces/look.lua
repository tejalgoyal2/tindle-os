-- Rice terraces: a step for every week, still water behind a low bank of earth. He walks along
-- the banks, and the water shows a little of him.
local Scene = require("tindle/scene")
local on = require("tindle/on")
local px = require("tindle/page").px
local util = require("util")
local floor, max, min, sin, pi = math.floor, math.max, math.min, math.sin, math.pi

local Terraces = { title = "Terraces", pale = true }

local grain
local function lean()
    if not grain then
        grain = {}
        local bytes = util.readFromFile(on.dir .. "/art/grain")
        for i = 0, 4095 do grain[i] = (bytes:byte(i + 1) - 127.5) / 256 * 19 + 8.5 end
    end
    return grain
end

-- How big a step is here: full size on the calendar, smaller atop the other pages.
local function scale(o, k) return max(0.5, min(1.5, o.pitch / (124 * k))) * k end

-- The same slope all the way down, so every bank bends the way the one above it did.
function Terraces.shape(o, roll, k)
    local w, weeks, tall = o.W / 1264, {}, o.tall or 1
    local far = { Scene.peaks(o.W, o.first - 40 * k * tall, 180 * k * tall, roll, 4), Scene.crest(o.W, o.first - 44 * k * tall, roll, { { 1400 * w, 26 * k * tall }, { 560 * w, 10 * k * tall }, { 60 * w, 1.6 * k } }) }
    local a, b, up = roll() * 2 * pi, roll() * 2 * pi, min(1, o.pitch / (110 * k)) * k
    local wide, less = 2 * pi / ((900 + roll() * 260) * w), 2 * pi / ((390 + roll() * 90) * w)
    for i = 1, o.weeks do
        local c, y = Scene.line(o.W), o.first + (i - 1) * o.pitch
        for x = 0, o.W - 1 do c[x] = y + sin(x * wide + a + i * 0.42) * 15 * up + sin(x * less + b + i * 0.7) * 6 * up end
        weeks[i] = c
    end
    return far, weeks
end

-- Under a bank the water is dark with it, and then it's all sky.
function Terraces.hill(h, near, o, k)
    local dark = o.hour == "night" or o.hour == "dusk"
    h[2] = h[2] + 14
    h[3] = (dark and 226 or 236) + 16 * near
    h[4] = 1 / (30 * scale(o, k))
end

-- How thick the bank is at x.
local function thick(x, i, s) return (15 + 3 * sin(x / (83 * s) + i * 2) + 2 * sin(x / (31 * s) + i)) * s end

function Terraces.after(bb, o, _far, weeks, k)
    local W, H, g, s = o.W, floor(o.H), lean(), scale(o, k)
    local roll, dark = Scene.dice(o.year * 53 + o.month * 7), o.hour == "night" or o.hour == "dusk"
    local M, n = o.lead and o.M or 0, o.lead and 7 or 8
    local col, d = (W - 2 * M) / n, floor(roll() * (n - 1))
    local function dot(x, y, v, a)
        if x < 0 or x >= W or y < 0 or y >= H then return end
        local q = Scene.row(bb, y)
        local t = floor((q[x] + (v - q[x]) * a + g[y % 64 * 64 + x % 64]) / 17)
        q[x] = (t < 0 and 0 or t > 15 and 15 or t) * 17
    end
    for i = 1, #weeks do
        local c, near = weeks[i], #weeks > 1 and (i - 1) / (#weeks - 1) or 1
        local earth = (dark and 0x8A or 0x9C) - 0x46 * near
        local below, from, to = weeks[i + 1], nil, nil
        -- A bank between two fields, between two days and never through a number.
        for _ = 1, below and (d < 3 and roll() < 0.6 and 2 or 1) or 0 do
            if not from then from, to = d + 0.95, min(n - 0.1, d + 2.3 + roll() * 0.8) else to = min(to, d + 0.45) end
            if to - from < 1 then from, to = max(0, from - 2), from - 0.5 end
            local x0, x1 = M + (d + 0.66) * col, M + (d + (roll() < 0.5 and 0.5 or 0.86)) * col
            local y0, y1 = c[floor(x0)] + 8 * s, below[floor(x1)] + 2 * s
            for y = floor(y0), floor(y1) do
                local t = (y - y0) / (y1 - y0)
                local x, r = x0 + (x1 - x0) * t * t * (3 - 2 * t), (3 + 3.5 * t) * s
                for X = floor(x - r - 1), floor(x + r + 1) do
                    local e = X - x
                    dot(X, y, earth + 0x20 + (e < 0 and 22 or 0), max(0, min(1, r - math.abs(e) + 0.5)))
                end
                for X = floor(x + r), floor(x + r + 14 * s) do dot(X, y, earth + 0x40, 0.4 * (1 - (X - x - r) / (14 * s))) end -- its shade on the water
            end
            d = d < 3 and d + 3 or floor(roll() * 3)
        end
        -- The long bank: light on top, dark where it's wet.
        for x = 0, W - 1 do
            local top, t = c[x], thick(x, i, s)
            for y = floor(top), floor(top + t + 1) do
                local e = (y + 0.5 - top) / t
                dot(x, y, earth + (e < 0.25 and 26 * (1 - e * 4) or -18 * e), max(0, min(1, y + 1 - top)) * max(0, min(1, top + t - y + 0.5)))
            end
        end
        -- Grass along the top, a blade here and there.
        local x = roll() * 20 * s
        while x < W do
            local tall, bend = (3 + roll() * 6) * s, (roll() - 0.5) * 5 * s
            for j = 0, floor(tall) do local t = j / tall; dot(floor(x + bend * t * t), floor(c[min(W - 1, floor(x))] - j), earth, 0.9 - 0.5 * t) end
            x = x + (4 + roll() ^ 2 * 34) * s
        end
        -- Seedlings in a field here and there, under the numbers.
        if below and roll() < 0.6 then
            for r = 0, 1 do
                local at = M + from * col + r * 11 * s
                while at < M + to * col do
                    local X = max(0, min(W - 1, floor(at)))
                    local foot = c[X] + (below[X] - c[X]) * (0.76 + 0.11 * r)
                    local clear = not o.lead or foot - c[X] > 82 * k -- never up against a number
                    for b = clear and -1 or 2, 1 do for j = 0, floor((10 + r * 3 - math.abs(b) * 3) * s) do for w = 0, 1 do dot(floor(at + b * j * 0.45) + w, floor(foot - j), earth, 0.8 - 0.4 * w) end end end
                    at = at + (24 + 3 * r) * s
                end
            end
        end
        -- And a few breaths of wind on the water.
        for _ = 1, 3 do
            local X, long, y = roll() * W, (40 + roll() * 90) * s, roll()
            local mid = min(W - 1, floor(X + long / 2))
            local level = floor(c[mid] + ((below and below[mid] or c[mid] + o.pitch) - c[mid]) * (0.62 + 0.16 * y)) -- water is flat
            for l = 0, floor(long) do for w = 0, floor(s) do dot(floor(X + l), level + w, earth + 0x30, 0.6 * sin(l / long * pi)) end end
        end
    end
end

function Terraces.today(bb, o, x, y, size, lamp)
    local tall, k = px(78) * size, scale(o, o.W / 1264)
    if o.lead then Scene.stand(bb, "@terraces/still", x, y + 18 * k + tall * 0.7, tall * 0.7, 0x55, 250) end
    Scene.stand(bb, "walker", x, y + px(6), tall, 0x16, 250)
    if lamp then Scene.round(bb, x + px(25) * size, y - px(36) * size, px(12) * size, px(15) * size, px(5), 255) end
end

return Terraces
