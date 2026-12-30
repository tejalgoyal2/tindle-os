-- Rooftops: a street for every week and a house for every day, built as the days go by. The ones still to come are
-- only pencilled in. A light is on where you read, and the cat is on today's roof.
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px = require("tindle/page").px
local floor, min = math.floor, math.min

local Roofs = { title = "Rooftops", paper = true, cell = Scene.cell, names = 300 }

function Roofs.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

-- The outline of a house: five kinds of roof. `s` is how big a pixel is here.
local function shape(kind, x, y, w, h, s)
    local l, r, e = x - w / 2, x + w / 2, y - h * 0.62 -- the eaves
    local top = y - h
    if kind == 0 then return { { l, y }, { l, e }, { l - 5 * s, e }, { x, top }, { r + 5 * s, e }, { r, e }, { r, y } }
    elseif kind == 1 then return { { l, y }, { l, e }, { l - 4 * s, e }, { l + w * 0.2, top + 6 * s }, { r - w * 0.2, top + 6 * s }, { r + 4 * s, e }, { r, e }, { r, y } }
    elseif kind == 2 then -- steps
        return { { l, y }, { l, e }, { l + w * 0.16, e }, { l + w * 0.16, e - h * 0.13 }, { l + w * 0.32, e - h * 0.13 }, { l + w * 0.32, e - h * 0.26 }, { l + w * 0.42, e - h * 0.26 }, { l + w * 0.42, top }, { l + w * 0.58, top },
            { l + w * 0.58, e - h * 0.26 }, { l + w * 0.68, e - h * 0.26 }, { l + w * 0.68, e - h * 0.13 }, { l + w * 0.84, e - h * 0.13 }, { l + w * 0.84, e }, { r, e }, { r, y } }
    elseif kind == 3 then return { { l, y }, { l, e + 4 * s }, { l - 4 * s, e + 4 * s }, { l + w * 0.34, top + 4 * s }, { r + 4 * s, e - 4 * s }, { r, e - 4 * s }, { r, y } }
    end
    return { { l, y }, { l, top + 14 * s }, { l - 4 * s, top + 14 * s }, { l - 4 * s, top + 5 * s }, { r + 4 * s, top + 5 * s }, { r + 4 * s, top + 14 * s }, { r, top + 14 * s }, { r, y } }
end
local function top(kind, h, s) return kind == 0 and h or kind == 2 and h or kind == 4 and h - 5 * s or h - 6 * s end

local function house(bb, x, y, w, h, kind, seed, tone, line, s)
    if kind % 2 == 1 or kind == 0 then -- a chimney behind the roof
        local cx = x + (seed % 2 == 0 and 1 or -1) * w * 0.26
        Scene.poly(bb, { { cx - 7 * s, y - h * 0.6 }, { cx - 7 * s, y - h * 0.95 }, { cx + 7 * s, y - h * 0.95 }, { cx + 7 * s, y - h * 0.6 } }, 255)
        Scene.stroke(bb, { { cx - 7 * s, y - h * 0.6 }, { cx - 7 * s, y - h * 0.95 }, { cx + 7 * s, y - h * 0.95 }, { cx + 7 * s, y - h * 0.6 } }, line * 0.8, tone, seed, px(0.6))
    end
    local out = shape(kind, x, y, w, h, s)
    Scene.poly(bb, out, 255)
    Scene.stroke(bb, out, line, tone, seed, px(0.9))
    if kind ~= 2 and kind ~= 4 then Scene.stroke(bb, { { x - w / 2, y - h * 0.62 }, { x + w / 2, y - h * (kind == 3 and 0.66 or 0.62) } }, line * 0.7, tone, seed + 3, px(0.6)) end
end
local function window(bb, x, y, s, lit, tone)
    local w, h = 11 * s, 14 * s
    Scene.poly(bb, { { x - w, y - h }, { x + w, y - h }, { x + w, y + h }, { x - w, y + h } }, lit and 255 or 0x66)
    Scene.trace(bb, { { x - w, y - h }, { x + w, y - h }, { x + w, y + h }, { x - w, y + h }, { x - w, y - h } }, 3 * s, tone)
    if not lit then return end
    Scene.trace(bb, { { x, y - h }, { x, y + h } }, 2 * s, tone)
    Scene.trace(bb, { { x - w, y }, { x + w, y } }, 2 * s, tone)
    for i = -1, 1, 2 do Scene.trace(bb, { { x + i * (w + 5 * s), y - h - 1 * s }, { x + i * (w + 11 * s), y - h - 6 * s } }, 2.4 * s, tone) end
end

function Roofs.paint(bb, o)
    if not o.lead then -- the end of the street
        local y, roll, x = floor(o.H) - px(20), Scene.dice(o.year + 5), o.W + px(12)
        Scene.stroke(bb, { { -px(5), y }, { o.W + px(5), y } }, px(4), 0x44, o.year, px(1))
        for i = 1, 5 do
            local w, h = px(58 + roll() * 22), px(52 + roll() * 22)
            x = x - w - px(6)
            house(bb, x + w / 2, y, w, h, floor(roll() * 5), i + o.year, 0x44, px(3.4), px(1) * 0.7)
            window(bb, x + w / 2, y - h * 0.26, px(1) * 0.7, i % 2 == 0, 0x44)
        end
        return
    end
    for w = 1, o.weeks do
        local y = o.first - px(34) + w * o.pitch - px(6)
        Scene.stroke(bb, { { o.M - px(24), y }, { o.W / 2, y + px(1) }, { o.W - o.M + px(24), y } }, px(5), 0x33, w + o.month, px(1.2))
    end
end

function Roofs.day(p, o, d, now, picked)
    local bb, col = p.bb, (o.W - 2 * o.M) / 7
    local _x, y, cx = Scene.cell(o, d)
    local foot, seed = y + o.pitch - px(8), o.year * 372 + o.month * 31 + d
    local roll = Scene.dice(seed)
    roll()
    local kind, w, h, s = floor(roll() * 5), col - px(12 + roll() * 16), min(o.pitch - px(12), px(100)) * (0.86 + roll() * 0.12), px(100) / 100
    local gone = d <= o.upto
    local r = Store.reading[("%04d-%02d-%02d"):format(o.year, o.month, d)]
    if now and kind == 2 then kind = 1 end -- steps are no place for a cat
    house(bb, cx, foot, w, h, kind, seed, now and 0x11 or gone and 0x44 or 0xBB, px(now and 6 or gone and 4 or 3), s)
    local base = foot - px(12)
    if gone or now then
        local lit = r and (r.seconds or 0) >= 60
        for i = -1, 1, 2 do window(bb, cx + i * w * 0.33, foot - h * 0.3, s, lit or now, now and 0x11 or 0x44) end
    end
    if now then
        p:rect(cx - px(29), base - px(39), px(58), px(50), p.INK, 14)
        Scene.stand(bb, "@rooftops/cat", cx + w * 0.02, foot - top(kind, h, s) + px(6), px(46), 0x11, 255)
    elseif picked then p:frame(cx - px(29), base - px(39), px(58), px(50), 4, 14, p.INK) end
    p:text(tostring(d), cx, base, 34, { face = "display", align = "center", color = now and p.WHITE or gone and p.GREY or p.INK })
end

return Roofs
