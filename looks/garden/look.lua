-- A garden of raked sand: one pass of the rake for every week, and a few stones the lines go
-- around, the way water would. Somebody is still at it.
local Scene = require("tindle/scene")
local on = require("tindle/on")
local px = require("tindle/page").px
local util = require("util")
local floor, max, min, sin, exp, sqrt, abs, pi = math.floor, math.max, math.min, math.sin, math.exp, math.sqrt, math.abs, math.pi

local Garden = { title = "Garden", pale = true }

local grain
local function lean()
    if not grain then
        grain = {}
        local bytes = util.readFromFile(on.dir .. "/art/grain")
        for i = 0, 4095 do grain[i] = (bytes:byte(i + 1) - 127.5) / 256 * 19 + 8.5 end
    end
    return grain
end

-- Where the stones lie: a big one and a small one where the month has no days, one alone between two days.
local function stones(o, k)
    local all, roll = {}, Scene.dice(o.year * 41 + o.month * 5)
    local function put(week, x, r, flat, lift) all[#all + 1] = { x = x, y = o.first + (week - 0.5 + (lift or 0)) * o.pitch, rx = r * k, ry = r * flat * k, a = roll() * 6, b = roll() * 6 } end
    if not o.lead then
        local at = o.W * (0.56 + roll() * 0.08)
        put(1, at, 40, 0.72, 0.1); put(1, at + 88 * k, 22, 0.72, 0.42)
        return all
    end
    local col, after = (o.W - 2 * o.M) / 7, o.weeks * 7 - o.lead - o.days
    if o.lead > 1 then put(1, o.M + col * (o.lead * 0.5 - 0.05), min(74, 34 + 14 * o.lead), 0.62, 0.06) end
    if o.lead > 2 then put(1, o.M + col * (o.lead * 0.5 + 0.75), 30, 0.66, 0.24) end
    if after > 1 then put(o.weeks, o.W - o.M - col * (after * 0.5 - 0.1), min(66, 30 + 13 * after), 0.62, -0.08) end
    if after > 2 then put(o.weeks, o.W - o.M - col * (after * 0.5 + 0.72), 28, 0.66, 0.1) end
    local week = 2 + floor(roll() * (o.weeks - 2))
    put(week, o.M + (1 + floor(roll() * 5) + 0.76) * col, 30, 0.66, 0.08)
    return all
end

-- Where a raked line at height y runs at x: it swings around each stone and closes up behind it.
-- `side` says for each stone whether this line passes above it (-1) or below (1).
local function around(all, side, x, y)
    for i = 1, #all do
        local s = all[i]
        local u, v = (x - s.x) / s.rx, (y - s.y) / s.ry
        local far = u * u + v * v
        if far < 30 then
            local at = (v + side[i] * sqrt(v * v + 4)) / 2
            for _ = 1, 3 do
                local r = u * u + at * at
                at = at - (at - at / r - v) / max(0.25, 1 - (u * u - at * at) / (r * r))
            end
            y = y + (at - v) * s.ry * (1 - far / 30)
        end
    end
    return y
end

-- `one` and `two` are lines, and `part` is how far between them this one runs.
local function sides(all, one, two, part)
    local side = {}
    for i = 1, #all do local x = floor(all[i].x); side[i] = one[x] + (two[x] - one[x]) * part < all[i].y and -1 or 1 end
    return side
end

-- The lines before there were stones, one more than there are weeks.
local function plain(o, k)
    local roll, w = Scene.dice(o.year * 12 + o.month), o.W / 1264
    local a, b, up = roll() * 2 * pi, roll() * 2 * pi, min(1, o.pitch / (110 * k)) * k
    local wide = 2 * pi / ((1100 + roll() * 300) * w)
    local lines = {}
    for i = 1, o.weeks + 1 do
        lines[i] = Scene.line(o.W)
        for x = 0, o.W - 1 do lines[i][x] = o.first + (i - 1) * o.pitch + sin(x * wide + a + i * 0.5) * 9 * up + sin(x * wide * 2.3 + b + i * 0.3) * 3 * up end
    end
    return lines
end

local function heaps(W, base, roll, k, big)
    local c = Scene.line(W)
    for x = 0, W - 1 do c[x] = base + 12 * k end
    local x = -40 * k
    while x < W + 60 * k do
        local r = (40 + roll() * 60) * k * big
        for i = max(0, floor(x - r)), min(W - 1, floor(x + r)) do c[i] = min(c[i], base + 12 * k - sqrt(max(0, r * r - (i - x) ^ 2)) * 0.62) end
        x = x + r * (0.9 + roll() * 0.9)
    end
    return c
end

function Garden.shape(o, roll, k)
    local tall, weeks, all, lines = o.tall or 1, {}, stones(o, k), plain(o, k)
    local far = { Scene.crest(o.W, o.first - 96 * k * tall, roll, { { 1300 * o.W / 1264, 34 * k * tall }, { 500 * o.W / 1264, 12 * k * tall } }), heaps(o.W, o.first - 6 * k, roll, k, tall) }
    for i = 1, o.weeks do
        weeks[i] = Scene.line(o.W)
        local c, side = lines[i], sides(all, lines[i], lines[i], 0)
        for x = 0, o.W - 1 do weeks[i][x] = around(all, side, x, c[x]) end
    end
    return far, weeks
end

function Garden.hill(h, near, o, k)
    local dark = o.hour == "night" or o.hour == "dusk"
    h[3] = (dark and 222 or 236) + 14 * near
    h[2] = h[3] - 34
    h[4] = 1 / (34 * k)
end

function Garden.after(bb, o, _far, weeks, k)
    local W, H, g, all, lines = o.W, floor(o.H), lean(), stones(o, k), plain(o, k)
    local col, n = (W - 2 * o.M) / 7, max(4, floor(o.pitch / (13.6 * k) + 0.5))
    local dark = o.hour == "night" or o.hour == "dusk"
    local function dot(x, y, v, a)
        if x < 0 or x >= W or y < 0 or y >= H then return end
        local q = Scene.row(bb, y)
        local t = floor((q[x] + (v - q[x]) * a + g[y % 64 * 64 + x % 64]) / 17)
        q[x] = (t < 0 and 0 or t > 15 and 15 or t) * 17
    end
    -- How smooth the sand is kept at x: very around a number, not at all where there is no day.
    local calm = {}
    for i = 1, o.weeks do
        calm[i] = {}
        for x = 0, W - 1 do calm[i][x] = 0 end
        if o.lead then for slot = 0, 6 do
            local d = (i - 1) * 7 + slot - o.lead + 1
            if d >= 1 and d <= o.days then
                local mid = o.M + (slot + 0.24) * col
                for x = max(0, floor(mid - col)), min(W - 1, floor(mid + col)) do calm[i][x] = min(1, calm[i][x] + exp(-((x - mid) / (0.62 * col)) ^ 6)) end
            end
        end end
        for s = 1, #all do -- the lines around a stone are what it's there for
            local t = all[s]
            if abs(t.y - o.first - (i - 0.5) * o.pitch) < o.pitch / 2 then
                for x = max(0, floor(t.x - t.rx * 4)), min(W - 1, floor(t.x + t.rx * 4)) do calm[i][x] = calm[i][x] * (1 - exp(-((x - t.x) / (1.9 * t.rx)) ^ 4)) end
            end
        end
    end
    local thick = 2.4 * k
    for i = 1, o.weeks do
        local near = o.weeks > 1 and (i - 1) / (o.weeks - 1) or 1
        local ink = (dark and 0x99 or 0xAA) - 0x28 * near
        for j = 0, n - 1 do
            local part = j / n
            local down = part * o.pitch / k
            local busy = j > 0 and exp(-((down - 48) / 25) ^ 4) or 0 -- how much this line is in the numbers' way
            local one, two, quiet = lines[i], lines[i + 1], calm[i]
            local side = sides(all, one, two, part)
            for x = 0, W - 1 do
                local a = (j == 0 and 1 or 0.75) * (1 - 0.97 * busy * quiet[x])
                local y = a > 0.06 and around(all, side, x, one[x] + (two[x] - one[x]) * part) or H
                a = a * max(0, min(1, (H - y) / (60 * k))) -- the page begins where the sand ends
                if a > 0.04 then
                    local w = j == 0 and thick * 1.35 or thick
                    for Y = floor(y - w), floor(y + w) do
                        local e = Y + 0.5 - y
                        if e < 0 then dot(x, Y, ink, a * max(0, min(1, w + e + 0.5) * min(1, 0.5 - e)))
                        else dot(x, Y, 255, a * min(1, e + 0.5) * max(0, min(1, w - e + 0.5))) end
                    end
                end
            end
        end
    end
    -- The stones themselves, lit from the left, with a bit of shade beside them.
    for i = 1, #all do
        local s = all[i]
        local rx, ry = s.rx * 0.8, s.ry * 0.86
        for Y = floor(s.y - ry * 1.5), floor(s.y + ry * 1.5) do
            for X = floor(s.x - rx * 1.4), floor(s.x + rx * 1.7) do
                local u, v = (X - s.x) / rx, (Y - s.y) / ry
                if v > 0 then v = v * 1.25 end
                local t = math.atan2(v, u)
                local edge = 1 + 0.07 * sin(2 * t + s.a) + 0.05 * sin(3 * t + s.b)
                local r = sqrt(u * u + v * v) / edge
                local a = max(0, min(1, (1 - r) * ry + 0.5))
                if a < 1 then
                    local su, sv = (X - s.x - rx * 0.22) / (rx * 1.12), (Y - s.y - ry * 0.52) / (ry * 0.42)
                    local shade = max(0, 1 - sqrt(su * su + sv * sv))
                    if shade > 0 then dot(X, Y, 0x66, 0.6 * min(1, shade * 1.8)) end
                end
                if a > 0 then
                    local lit = -0.42 * u - 0.72 * v + 0.25 * sin(u * 3 + s.a) * r
                    dot(X, Y, max(0x44, min(0xDD, 0x86 + 74 * lit - 26 * r * r)), a)
                end
            end
        end
    end
end

function Garden.today(bb, o, x, y, size) Scene.stand(bb, "@garden/raker", x + px(16) * size, y + px(6), px(80) * size, 0x16, 250) end

return Garden
