-- Plum: an ink painting that isn't finished. People once counted the winter this way: a bare plum branch
-- on the wall, and one blossom painted in for every day that went by.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min, sin, cos = math.floor, math.max, math.min, math.sin, math.cos

local Plum = { title = "Plum", paper = true, cell = Scene.cell }

function Plum.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

-- One pull of a brush: full where it lands, thin where it lifts, with dry streaks along the way.
local function brush(bb, points, from, to, tone, seed)
    local roll, n = Scene.dice(seed), #points - 1
    for i = 1, n do
        local t = (i - 1) / n
        local w = from + (to - from) * t
        w = w * (0.8 + roll() * 0.35)
        Scene.trace(bb, { points[i], points[i + 1] }, max(1.5, w), tone)
        if w > px(9) and roll() < 0.6 then -- where the ink ran out
            local p, q, off = points[i], points[i + 1], (roll() - 0.5) * w * 0.5
            Scene.trace(bb, { { p[1] + off * 0.3, p[2] + off }, { (p[1] + q[1]) / 2, (p[2] + q[2]) / 2 + off } }, px(2), min(255, tone + 0x77))
        end
    end
end
-- A twig that wanders: `bow` is how much it bends, `shake` how old it is.
local function limb(x0, y0, x1, y1, bow, shake, seed)
    local roll, out, n = Scene.dice(seed), {}, max(4, floor(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) / px(34)))
    for i = 0, n do
        local t = i / n
        local keep = min(1, t * 4, (1 - t) * 4)
        out[#out + 1] = { x0 + (x1 - x0) * t, y0 + (y1 - y0) * t + sin(t * math.pi) * bow + (roll() - 0.5) * shake * keep }
    end
    return out
end

local function blossom(bb, x, y, r, turn, petal, line, heart)
    for i = 0, 4 do
        local a = turn + i * 2 * math.pi / 5
        local cx, cy, s = x + cos(a) * r * 0.55, y + sin(a) * r * 0.55, r * 0.52
        Scene.round(bb, cx - s, cy - s, 2 * s, 2 * s, s, line)
    end
    for i = 0, 4 do
        local a = turn + i * 2 * math.pi / 5
        local cx, cy, s = x + cos(a) * r * 0.55, y + sin(a) * r * 0.55, r * 0.52 - max(1.5, r * 0.07)
        Scene.round(bb, cx - s, cy - s, 2 * s, 2 * s, s, petal)
    end
    for i = 0, 6 do
        local a = turn + 0.3 + i * 2 * math.pi / 7
        local l = r * (0.4 + i % 2 * 0.12)
        Scene.trace(bb, { { x, y }, { x + cos(a) * l, y + sin(a) * l } }, max(1.2, r * 0.045), heart)
        Scene.round(bb, x + cos(a) * l - r * 0.06, y + sin(a) * l - r * 0.06, r * 0.13, r * 0.13, r * 0.07, heart)
    end
end
local function bud(bb, x, y, r, line)
    Scene.round(bb, x - r, y - r, 2 * r, 2 * r, r, line)
    local i = r - max(1.5, r * 0.18)
    Scene.round(bb, x - i, y - i, 2 * i, 2 * i, i, 255)
end

local function spot(o, d)
    local _x, _y, cx, cy = Scene.cell(o, d)
    return cx + sin(d * 2.3 + o.month) * px(7), cy - px(20) + cos(d * 1.7) * px(4)
end

function Plum.paint(bb, o)
    local W, H, seed = o.W, o.H, o.year * 12 + o.month
    if not o.lead then
        local y = H - px(34)
        brush(bb, limb(W + px(20), y - px(18), W * 0.34, y, -px(18), px(14), 5), px(17), px(3), 0x44, 5)
        for i, b in ipairs{ { 0.93, -34, 27 }, { 0.8, -30, 22 }, { 0.7, 8, 20 }, { 0.61, -26, 18 }, { 0.5, -20, 11 }, { 0.42, 4, 8 } } do
            if b[3] > 12 then blossom(bb, W * b[1], y + px(b[2]), px(b[3]), i, 0xF4, 0x66, 0x44) else bud(bb, W * b[1], y + px(b[2]), px(b[3]), 0x66) end
        end
        return
    end
    local top, col = o.first - px(34), (W - 2 * o.M) / 7
    Scene.round(bb, W * 0.55, px(104), px(216), px(216), px(108), 0xEE) -- a low sun, washed in
    for w = 0, o.weeks - 1 do
        -- Each week is a twig that comes in from the right, and is as long as the week.
        local from, to = w == 0 and o.lead or 0, w == o.weeks - 1 and (o.lead + o.days - 1) % 7 or 6
        local y = top + (w + 0.5) * o.pitch - px(3)
        local twig = limb(W + px(14), y + px(20 - w % 3 * 8), o.M + from * col + px(26), y - px(6), -px(6), px(15), seed + w * 7)
        brush(bb, twig, px(15), px(3), 0x55, seed + w)
        for i = 3, #twig - 3, 5 do -- shoots, growing on from where they leave the twig
            local q, up = twig[i], (i + w) % 2 == 0 and -1 or 1
            local x1 = q[1] - px(24)
            brush(bb, { q, { q[1] - px(10), q[2] + up * px(9) }, { x1, q[2] + up * px(22) } }, px(5), px(2), 0x77, i)
        end
        for c = from, to do
            local x, by = spot(o, w * 7 + c - o.lead + 1)
            local foot = twig[1]
            for _i, q in ipairs(twig) do if math.abs(q[1] - x - px(12)) < math.abs(foot[1] - x - px(12)) then foot = q end end
            Scene.trace(bb, { foot, { x, by } }, px(4), 0x66)
        end
    end
    for d = 1, o.days do
        local x, y = spot(o, d)
        if d <= o.upto then blossom(bb, x, y, px(27), d * 0.9, 0xDD, 0x66, 0x44)
        elseif not (o.now and d == o.upto + 1) then bud(bb, x, y, px(13), 0x55) end
    end
end

function Plum.day(page, o, d, now, picked)
    local x, y = spot(o, d)
    local _x, _y, cx, cy = Scene.cell(o, d)
    if now then blossom(page.bb, x, y - px(9), px(38), d * 0.9, 255, 0x11, 0x11) end
    local base = cy + px(48)
    if picked and not now then Scene.stroke(page.bb, { { cx - px(24), base + px(9) }, { cx + px(24), base + px(7) } }, px(6), 0x33, d, px(1)) end
    -- Paper behind the number, so no twig runs through it.
    local w = page:text(tostring(d), 0, 0, now and 40 or 33, { face = "display", measure = true })
    Scene.round(page.bb, cx - w / 2 - px(5), base - px(28), w + px(10), px(33), px(12), 255)
    page:text(tostring(d), cx, base, now and 40 or 33, { face = "display", align = "center", color = d <= o.upto and Blitbuffer.Color8(0x77) or page.INK })
end

-- Asleep: the whole branch, a blossom for every day of the month.
function Plum.asleep(p, now)
    local W, H, bb = p.W, p.H, p.bb
    local seed = now.year * 12 + now.month
    local days = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    Scene.luna(bb, W * 0.36, H * 0.3, px(230), 0.5, 0xEE, 0xEE) -- a pale moon behind it all
    local tips = {}
    local function grow(x, y, a, long, wide, deep, s)
        local x1, y1 = x + cos(a) * long, y + sin(a) * long
        if deep < 4 and y1 > H * 0.8 then return end -- the name is down there
        local points = limb(x, y, x1, y1, px(16) * (s % 2 == 0 and 1 or -1), wide * 0.9, s)
        brush(bb, points, wide, wide * 0.55, 0x44, s)
        for i, q in ipairs(points) do if deep < 3 and i % 2 == 0 or i == #points then tips[#tips + 1] = { q[1], q[2], s + i } end end
        if deep > 0 then
            local roll = Scene.dice(s)
            grow(x1, y1, a + 0.12 + roll() * 0.3, long * (0.66 + roll() * 0.14), wide * 0.55, deep - 1, s * 2 + 1)
            grow(x1, y1, a - 0.45 - roll() * 0.4, long * (0.52 + roll() * 0.18), wide * 0.45, deep - 1, s * 2 + 2)
        end
    end
    grow(W + px(30), H * 0.93, -2.35, px(470), px(78), 4, seed)
    local roll = Scene.dice(seed)
    local put, tries = {}, 0
    while #put < days and tries < 900 do
        tries = tries + 1
        local t = tips[1 + floor(roll() * #tips)]
        local x, y, r = t[1] + (roll() - 0.5) * px(60), t[2] + (roll() - 0.5) * px(60), px(34 + roll() * 20)
        local free = x > r and y > r and x < W - r and y < H * 0.8
        for _i, q in ipairs(put) do if (q[1] - x) ^ 2 + (q[2] - y) ^ 2 < (q[3] + r) ^ 2 * 0.8 then free = false break end end
        if free then put[#put + 1] = { x, y, r }; blossom(bb, x, y, r, roll() * 6, 0xF8, 0x55, 0x33) end
    end
    for i = 1, 9 do -- and a few already on their way down
        local x, y = W * (0.08 + roll() * 0.6), H * (0.6 + roll() * 0.2)
        Scene.stroke(bb, { { x, y }, { x + px(12), y + px(6) } }, px(15), 0xCC, i, 0)
    end
    p:text(os.date("%B"), px(72), H - px(150), 128, { face = "display" })
    p:text(os.date("%Y"), px(78), H - px(84), 46, { face = "display", color = p.GREY })
end

return Plum
