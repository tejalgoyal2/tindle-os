-- Playbook: the board a coach draws on before a match. The days are players. Two days in a row that you read are a
-- pass, today has the ball, and the arrow shows where it goes next.
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px = require("tindle/page").px
local floor, sqrt, sin, cos, pi = math.floor, math.sqrt, math.sin, math.cos, math.pi

local Play = { title = "Playbook", paper = true, names = 306 }

function Play.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end
-- Nobody stands quite in line.
function Play.cell(o, d)
    local x, y, cx, cy = Scene.cell(o, d)
    local roll = Scene.dice(o.year * 372 + o.month * 31 + d)
    roll()
    return x, y, cx + (roll() - 0.5) * px(26), cy + (roll() - 0.5) * px(22)
end

local function ring(bb, x, y, r, from, to, width, tone, seed)
    local points = {}
    for i = 0, 28 do local a = from + (to - from) * i / 28; points[i + 1] = { x + cos(a) * r, y + sin(a) * r } end
    Scene.stroke(bb, points, width, tone, seed, px(1))
end
local function box(bb, x0, y0, x1, y1, width, tone, seed) Scene.stroke(bb, { { x0, y0 }, { x1, y0 }, { x1, y1 }, { x0, y1 }, { x0, y0 } }, width, tone, seed, px(1.4)) end

function Play.paint(bb, o)
    local tone, line = 0xBB, px(4)
    if not o.lead then -- a corner of the pitch
        local y = floor(o.H) - px(22)
        Scene.stroke(bb, { { -px(5), y }, { o.W + px(5), y } }, line, tone, o.year, px(1.2))
        ring(bb, o.W * 0.8, y, px(58), -pi, 0, line, tone, 4)
        ring(bb, 0, y, px(26), -pi / 2, 0, line, tone, 5)
        return
    end
    local x0, x1, y0, y1 = o.M - px(16), o.W - o.M + px(16), o.first - px(48), o.first - px(34) + o.weeks * o.pitch + px(2)
    local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    box(bb, x0, y0, x1, y1, px(5), 0x99, 1)
    Scene.stroke(bb, { { mx, y0 }, { mx, y1 } }, line, tone, 2, px(1.2))
    ring(bb, mx, my, px(112), 0, 2 * pi, line, tone, 3)
    for i = 0, 1 do
        local x, s = i == 0 and x0 or x1, i == 0 and 1 or -1
        box(bb, x, my - px(178), x + s * px(172), my + px(178), line, tone, 5 + i)
        box(bb, x, my - px(78), x + s * px(64), my + px(78), line, tone, 7 + i)
        local a = 0.92
        ring(bb, x + s * px(122), my, px(88), i == 0 and -a or pi - a, i == 0 and a or pi + a, line, tone, 9 + i)
        for j = 0, 1 do
            local cy = j == 0 and y0 or y1
            local from = i == 0 and (j == 0 and 0 or -pi / 2) or (j == 0 and pi / 2 or pi)
            ring(bb, x, cy, px(24), from, from + pi / 2, line, tone, 11 + i * 2 + j)
        end
    end
end

local function arrow(bb, ax, ay, bx, by, r, width, tone, dashed)
    local dx, dy = bx - ax, by - ay
    local long = sqrt(dx * dx + dy * dy)
    if long < 2 * r + px(24) then return end
    dx, dy = dx / long, dy / long
    local x0, y0, x1, y1 = ax + dx * r, ay + dy * r, bx - dx * r, by - dy * r
    if dashed then
        for at = 0, long - 2 * r - px(12), px(20) do Scene.trace(bb, { { x0 + dx * at, y0 + dy * at }, { x0 + dx * (at + px(10)), y0 + dy * (at + px(10)) } }, width, tone) end
    else Scene.trace(bb, { { x0, y0 }, { x1 - dx * px(8), y1 - dy * px(8) } }, width, tone) end
    local h = px(15)
    Scene.poly(bb, { { x1, y1 }, { x1 - dx * h - dy * h * 0.6, y1 - dy * h + dx * h * 0.6 }, { x1 - dx * h + dy * h * 0.6, y1 - dy * h - dx * h * 0.6 } }, tone)
end
local function ball(bb, x, y, r)
    Scene.round(bb, x - r - px(3), y - r - px(3), 2 * r + px(6), 2 * r + px(6), r + px(3), 255)
    Scene.round(bb, x - r, y - r, 2 * r, 2 * r, r, 0x11, px(3))
    local five = {}
    for i = 0, 4 do
        local a = -pi / 2 + i * 2 * pi / 5
        five[i + 1] = { x + cos(a) * r * 0.42, y + sin(a) * r * 0.42 }
        Scene.trace(bb, { five[i + 1], { x + cos(a) * r * 0.92, y + sin(a) * r * 0.92 } }, px(2.2), 0x11)
    end
    Scene.poly(bb, five, 0x11)
end

local function played(o, d)
    local r = Store.reading[("%04d-%02d-%02d"):format(o.year, o.month, d)]
    return r and (r.seconds or 0) >= 60
end
function Play.day(p, o, d, now, picked)
    local bb, r = p.bb, px(33)
    local _x, _y, cx, cy = Play.cell(o, d)
    local gone, on = d <= o.upto, played(o, d)
    -- To the one beside it. The rows below come later, so nothing is drawn over.
    if d < o.days and (o.lead + d) % 7 ~= 0 then
        local _a, _b, nx, ny = Play.cell(o, d + 1)
        if (gone or now) and on and played(o, d + 1) then arrow(bb, cx, cy, nx, ny, r + px(5), px(6), 0x33)
        elseif now then arrow(bb, cx, cy, nx, ny, r + px(12), px(5), 0x33, true) end
    end
    if now then
        p:rect(cx - r - px(4), cy - r - px(4), 2 * r + px(8), 2 * r + px(8), p.INK, 40)
        ball(bb, cx + r + px(4), cy + r - px(6), px(17))
    elseif gone and on then p:rect(cx - r, cy - r, 2 * r, 2 * r, p.GREY, 40)
    else
        Scene.round(bb, cx - r, cy - r, 2 * r, 2 * r, r, 255)
        p:frame(cx - r, cy - r, 2 * r, 2 * r, gone and 3 or 4, 40, gone and p.DIM or p.INK)
    end
    if picked and not now then p:frame(cx - r - px(8), cy - r - px(8), 2 * r + px(16), 2 * r + px(16), 4, 60, p.INK) end
    p:text(tostring(d), cx, cy + px(13), 36, { face = "display", align = "center", color = (now or gone and on) and p.WHITE or gone and p.GREY or p.INK })
end

return Play
