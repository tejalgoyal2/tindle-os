-- The valley, in ink: a hill for every week, drawn with a brush on white paper, and somebody walking along them
-- a day at a time. Behind them is the way they came.
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min, sin, abs = math.floor, math.max, math.min, math.sin, math.abs

local Valley = { title = "Valley", paper = true, hours = true, grows = true, colour = true, names = 234, lean = 0.24 }

function Valley.shape(o, roll, k)
    local tall, weeks, w = o.tall or 1, {}, o.W / 1264
    local far = { Scene.peaks(o.W, o.first - 34 * k * tall, 190 * k * tall, roll, 5), Scene.peaks(o.W, o.first + 6 * k, 120 * k * tall, roll, 7) }
    for i = 1, o.weeks do weeks[i] = Scene.crest(o.W, o.first + (i - 1) * o.pitch, roll, { { 1150 * w, 17 * k }, { 520 * w, 9 * k }, { 210 * w, 3.2 * k }, { 47 * w, 0.9 * k } }) end
    return far, weeks
end

-- One hill: paper in front of what's behind it, a line that swells and thins, and short strokes on the side
-- that falls away from the light.
local function hill(bb, o, c, tone, width, seed, strokes)
    local W, H, roll = o.W, floor(o.H), Scene.dice(seed)
    local top = H
    for x = 0, W - 1 do top = min(top, c[x]) end
    for y = max(0, floor(top)), H - 1 do
        local line = Scene.row(bb, y)
        for x = 0, W - 1 do if y >= c[x] then line[x] = 255 end end
    end
    local a, b, step, last = roll() * 6, roll() * 6, max(3, px(7)), nil
    for x = 0, W + step, step do
        local at = min(W - 1, x)
        local p = { at, c[at] }
        if last then Scene.trace(bb, { last, p }, max(1.5, width * (0.72 + 0.28 * sin(x * 0.011 + a) + 0.16 * sin(x * 0.037 + b))), tone) end
        last = p
    end
    local x = roll() * px(40)
    while strokes > 0 and x < W - px(30) do
        local at = floor(x)
        local fall = (c[min(W - 1, at + px(24))] - c[at]) / px(24)
        if fall > 0.09 then
            local long = px(8 + roll() * 20) * min(1.4, 0.5 + fall * 1.8) * strokes
            local y = c[at] + px(9) + roll() * px(5)
            Scene.trace(bb, { { at, y }, { at + long * 0.42, y + long } }, px(2.4), min(0xCC, tone + 0x55))
            x = x + px(10 + roll() * 12)
        else x = x + px(16) end
    end
end

-- The sun is a ring. The moon is the real one: its dark side is ink.
local function sky(bb, o)
    local x, y, r = o.moon_x, o.moon_y, o.moon_r
    if not x then return end
    if o.hour ~= "night" and o.hour ~= "dusk" then
        Scene.round(bb, x - r, y - r, 2 * r, 2 * r, r, 0x33, px(4))
        return
    end
    Scene.phase(bb, x, y, r, o.moon or 0.5, 0x33, px(4))
    if o.hour == "night" then
        local roll = Scene.dice(o.year * 31 + o.month)
        for _i = 1, floor(o.first / px(46)) do
            local sx, sy, s = roll() * o.W, roll() * o.first * 0.62, px(3 + roll() * 5)
            local free = sx > o.W * 0.72 or sy > (o.quiet or px(340)) -- where nothing is written
            if free and (sx - x) ^ 2 + (sy - y) ^ 2 > (r * 1.5) ^ 2 then
                Scene.trace(bb, { { sx - s, sy }, { sx + s, sy } }, px(2), 0x99)
                Scene.trace(bb, { { sx, sy - s }, { sx, sy + s } }, px(2), 0x99)
            end
        end
    end
end

function Valley.paint(bb, o, weeks, far)
    local k, n = o.k or o.W / 1264, #weeks
    local seed = o.year * 12 + o.month
    if o.moon_x then sky(bb, o) end
    if (o.tall or 1) > 0.5 then
        hill(bb, o, far[1], 0xAA, 4 * k, seed + 50, 1.5)
        hill(bb, o, far[2], 0x88, 4 * k, seed + 51, 1)
    end
    for i = 1, n do
        local near = n > 1 and (i - 1) / (n - 1) or 0.7
        hill(bb, o, weeks[i], floor((0x77 - 0x66 * near) / 17) * 17, (4 + 4 * near) * k, seed + i, 0.55)
    end
    if not o.lead or not o.upto then return end
    -- The way they came: a dash for every step, up to today.
    local col = (o.W - 2 * o.M) / 7
    for d = 1, o.upto do
        local slot = o.lead + d - 1
        local c, x = weeks[floor(slot / 7) + 1], o.M + slot % 7 * col
        for i = 0, 4 do
            local at = floor(x + (i + 0.3) * col / 5)
            local to = min(o.W - 1, at + px(12))
            Scene.trace(bb, { { at, c[at] - px(11) }, { to, c[to] - px(11) } }, px(4), 0x88)
        end
    end
end

function Valley.today(bb, o, x, y, size, lamp)
    Scene.stand(bb, "walker", x, y + px(3), px(78) * size, 0x11, 255)
    if lamp then Scene.round(bb, x + px(25) * size, y - px(36) * size, px(12) * size, px(15) * size, px(5), 255) end
end

function Valley.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - 2 * o.M) / 7
    return o.M + slot % 7 * col, o.first + floor(slot / 7) * o.pitch - px(30)
end
-- The number rides on its hill.
function Valley.day(page, o, d, now, picked)
    local x, _y = Valley.cell(o, d)
    local w, week = (o.W - 2 * o.M) / 7, floor((o.lead + d - 1) / 7) + 1
    Scene.day(page.bb, o, ("%04d-%02d-%02d"):format(o.year, o.month, d), x, w, week)
    local nx = x + w * 0.24
    local ny = o.crests[week][floor(nx)] + px(62)
    if now then page:rect(nx - px(31), ny - px(43), px(62), px(62), page.INK, 31)
    else
        Scene.round(page.bb, nx - px(27), ny - px(35), px(54), px(46), px(23), 255) -- no strokes through a number
        if picked then page:frame(nx - px(31), ny - px(43), px(62), px(62), 3, 31, page.INK) end
    end
    page:text(tostring(d), nx, ny, 36, { face = "display", align = "center", color = now and page.WHITE or d <= (o.upto or 0) and page.GREY or page.INK })
end

return Valley
