-- Metro: the month as a transit map. Every week is a line, every day a stop, and you're at one of them.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min = math.floor, math.max, math.min

local Metro = { title = "Metro", paper = true, cell = Scene.cell }

local LINES = { { 0x33 }, { 0x88 }, { 0x55, 0xFF }, { 0xAA }, { 0x44 }, { 0x77, 0xEE } } -- how dark, and what runs down its middle
local JOG = 17 -- how far a line steps aside

function Metro.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

local function line(bb, points, kind, wide)
    Scene.trace(bb, points, wide, kind[1])
    if kind[2] then Scene.trace(bb, points, wide * 0.36, kind[2]) end
end
-- Water, as on every such map: it only ever turns by half a right angle.
local function river(bb, points, wide) Scene.trace(bb, points, wide, 0xDD) end
local function stop(bb, x, y, r, tone, inside)
    Scene.round(bb, x - r, y - r, 2 * r, 2 * r, r, tone)
    if inside then local i = r * 0.58; Scene.round(bb, x - i, y - i, 2 * i, 2 * i, i, inside) end
end

-- Where a week's line steps aside, and which way. Stops left of it are higher or lower than right of it.
local function bend(o, w) local n = (o.year * 12 + o.month) * 5 + w * 3; return n % 5 + 1, n % 2 == 0 and 1 or -1 end
local function place(o, d)
    local x, y, cx, cy = Scene.cell(o, d)
    local slot = o.lead + d - 1
    local after, way = bend(o, floor(slot / 7))
    return cx, cy - px(20) + (slot % 7 >= after and 1 or -1) * way * px(JOG) / 2, x, y
end

function Metro.paint(bb, o)
    local W, H, wide = o.W, o.H, px(17)
    if not o.lead then
        for i, l in ipairs{ { 0.38, 2, 52 }, { 0.52, 1, 26 } } do
            local y, x = H - px(l[3]), W * l[1]
            local d = px(18)
            line(bb, { { -px(20), y }, { x, y }, { x + d, y - d }, { W + px(20), y - d } }, LINES[l[2]], px(13))
            for s = 0, 8 do local at = px(80) + s * W / 8.4 + i * px(30); if math.abs(at - x - d / 2) > px(30) then stop(bb, at, at < x and y or y - d, px(11), LINES[l[2]][1], 255) end end
        end
        return
    end
    -- In on the right, out on the left, in the gaps between the weeks.
    local col, top, p = (W - 2 * o.M) / 7, o.first - px(34), o.pitch
    local x, turn = W * (0.7 + o.month % 4 * 0.06), (o.weeks > 4 and 1.2 or 0.9) * p
    river(bb, { { W + px(80), top + 0.96 * p }, { x, top + 0.96 * p }, { x - turn, top + 0.96 * p + turn }, { x - turn, top + 0.96 * p + turn + 0.5 * p }, { x - turn - p, top + 2.46 * p + turn }, { -px(80), top + 2.46 * p + turn } }, px(78))
    for w = 0, o.weeks - 1 do
        local kind, after, way = LINES[w % #LINES + 1], bend(o, w)
        local y, half = o.first - px(34) + (w + 0.5) * o.pitch - px(20), way * px(JOG) / 2
        local step = o.M + after * col
        local a, b = -px(20), W + px(20)
        if w == 0 then a = o.M + (o.lead + 0.5) * col end
        if w == o.weeks - 1 then b = o.M + ((o.lead + o.days - 1) % 7 + 0.5) * col end
        local points = { { a, y - half } }
        if a < step and b > step then points[2] = { step - math.abs(half), y - half }; points[3] = { step + math.abs(half), y + half }
        elseif a >= step then points[1][2] = y + half end
        points[#points + 1] = { b, b > step and y + half or y - half }
        line(bb, points, kind, wide)
        -- The ends of the journey get a bar across.
        if w == 0 then Scene.trace(bb, { { a, points[1][2] - px(24) }, { a, points[1][2] + px(24) } }, wide * 0.8, kind[1]) end
        if w == o.weeks - 1 then local e = points[#points]; Scene.trace(bb, { { b, e[2] - px(24) }, { b, e[2] + px(24) } }, wide * 0.8, kind[1]) end
    end
    for d = 1, o.days do
        local sx, sy = place(o, d)
        local tone = LINES[floor((o.lead + d - 1) / 7) % #LINES + 1][1]
        if d <= o.upto then stop(bb, sx, sy, px(14), tone, 0xCC) else stop(bb, sx, sy, px(17), tone, 255) end
    end
end

function Metro.day(page, o, d, now, picked)
    local x, y, _x, top = place(o, d)
    local base = top + o.pitch / 2 + px(46)
    if now then
        stop(page.bb, x, y, px(35), 255)
        Scene.round(page.bb, x - px(31), y - px(31), px(62), px(62), px(31), 0x11, px(9))
        stop(page.bb, x, y, px(13), 0x11)
        Scene.round(page.bb, x - px(36), base - px(31), px(72), px(43), px(10), 0x11)
        page:text(tostring(d), x, base, 36, { align = "center", bold = true, color = page.WHITE })
        return
    end
    if picked then Scene.round(page.bb, x - px(34), base - px(31), px(68), px(43), px(10), 0x44, px(3)) end
    page:text(tostring(d), x, base, 34, { align = "center", color = d <= o.upto and Blitbuffer.Color8(0x88) or page.INK })
end

-- Asleep: the whole network, and the sign of the station you're at.
function Metro.asleep(p, now)
    local W, H, bb = p.W, p.H, p.bb
    river(bb, { { px(420), -px(120) }, { px(420), px(330) }, { px(210), px(540) }, { px(210), px(800) }, { px(420), px(1010) }, { px(420), px(1240) }, { px(180), px(1480) }, { px(180), H + px(120) } }, px(200))
    local name = os.date("%B")
    local bw = p:text(name, 0, 0, 130, { face = "display", measure = true }) + px(150)
    local sx, sy, sh = W / 2 - bw / 2, H - px(330), px(240)
    -- No stop half behind the sign.
    local function free(x, y) return x < sx - px(60) or x > sx + bw + px(60) or y < sy - px(60) or y > sy + sh + px(60) end
    local w = px(40)
    local net = {
        { 2, { -40, 260 }, { 420, 260 }, { 820, 660 }, { 820, 1180 }, { 1010, 1370 }, { 1310, 1370 } },
        { 1, { 1310, 180 }, { 1060, 180 }, { 560, 680 }, { 560, 1090 }, { 280, 1370 }, { 280, 1740 } },
        { 3, { -40, 1010 }, { 330, 1010 }, { 640, 1320 }, { 640, 1740 } },
        { 4, { -40, 560 }, { 700, 560 }, { 1010, 250 }, { 1010, -40 } },
        { 5, { 1310, 880 }, { 960, 880 }, { 710, 1130 }, { 190, 1130 }, { -40, 1360 } },
        { 6, { 150, -40 }, { 150, 760 }, { 330, 940 }, { 1310, 940 } },
    }
    for _i, l in ipairs(net) do
        local points = {}
        for i = 2, #l do points[i - 1] = { px(l[i][1]), px(l[i][2]) } end
        line(bb, points, LINES[l[1]], w)
        for i = 1, #points - 1 do
            local a, b = points[i], points[i + 1]
            local n = max(1, floor(math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) / px(150)))
            for s = 1, n do
                local t = (s - 0.5) / n
                local x, y = a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
                if free(x, y) then stop(bb, x, y, px(28), LINES[l[1]][1], 255) end
            end
        end
    end
    for _i, c in ipairs{ { 690, 560 }, { 560, 940 }, { 820, 940 }, { 150, 260 } } do
        stop(bb, px(c[1]), px(c[2]), px(46), 0x11, 255)
    end
    Scene.round(bb, sx - px(14), sy - px(14), bw + px(28), sh + px(28), px(40), 255)
    Scene.round(bb, sx, sy, bw, sh, px(28), 0x22)
    p:text(name, W / 2, sy + px(136), 130, { face = "display", align = "center", color = p.WHITE })
    p:text(os.date("%Y"), W / 2, sy + px(200), 44, { align = "center", color = Blitbuffer.Color8(0xBB) })
end

return Metro
