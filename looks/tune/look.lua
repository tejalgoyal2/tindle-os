-- Sheet music: a line for every week and a note for every day. The longer you read, the higher it goes, and days in a
-- row are played in one go. A day without a page is a rest.
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px = require("tindle/page").px
local floor, min, max, sin, cos, pi = math.floor, math.min, math.max, math.sin, math.cos, math.pi

local Tune = { title = "Sheet music", paper = true, names = false }
local GAP, HEAD = px(15), px(94) -- between two lines, and room for the clef

function Tune.view(o)
    o.pitch = px(o.weeks > 5 and 122 or o.weeks < 5 and 164 or 142)
    o.first = px(366)
    o.H = o.first + o.weeks * o.pitch + px(6)
end
function Tune.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch + 4 * GAP end end
    return {}, weeks
end
function Tune.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - 2 * o.M - HEAD) / 7
    local x, y = o.M + HEAD + slot % 7 * col, o.first - px(26) + floor(slot / 7) * o.pitch
    return x, y, x + col / 2, y + o.pitch / 2, col, o.pitch
end

local function clef(bb, x, y)
    local g, p = GAP, {}
    -- Round the second line from below, up through the staff, over the top and down again.
    for i = 0, 26 do
        local t = i / 26
        local a, r = 0.35 * pi + t * 2.6 * pi, g * (0.45 + t * 1.15)
        p[#p + 1] = { x + cos(a) * r * 0.95, y + 3 * g + sin(a) * r }
    end
    local e = p[#p]
    for i = 1, 14 do
        local t = i / 14; local u = 1 - t
        p[#p + 1] = { u * u * u * e[1] + 3 * u * u * t * (x - g * 1.5) + 3 * u * t * t * (x + g * 1.6) + t * t * t * (x + g * 0.55), u * u * u * e[2] + 3 * u * u * t * (y + g * 1.2) + 3 * u * t * t * (y + g * 0.3) + t * t * t * (y - g * 1.5) }
    end
    e = p[#p]
    for i = 1, 14 do
        local t = i / 14; local u = 1 - t
        p[#p + 1] = { u * u * e[1] + 2 * u * t * (x - g * 0.5) + t * t * (x - g * 0.1), u * u * e[2] + 2 * u * t * (y - g * 1.9) + t * t * (y + g * 1.0) }
    end
    p[#p + 1] = { x + g * 0.55, y + g * 5.0 }
    p[#p + 1] = { x + g * 0.25, y + g * 5.7 }
    p[#p + 1] = { x - g * 0.45, y + g * 5.6 }
    Scene.trace(bb, p, px(4.6), 0x11)
    Scene.round(bb, x - g * 0.95, y + g * 4.9, g * 0.95, g * 0.95, g / 2, 0x11)
end

function Tune.paint(bb, o)
    if not o.lead then
        local y = floor(o.H) - px(70)
        for i = 0, 4 do Scene.trace(bb, { { o.W * 0.55, y + i * px(12) }, { o.W, y + i * px(12) } }, px(2), 0x99) end
        for i = 1, 5 do
            local x, h = o.W * 0.58 + i * o.W * 0.066, y + px(12) * ((i * 3 + o.year) % 5)
            Scene.round(bb, x - px(9), h - px(7), px(19), px(14), px(7), 0x22)
            Scene.trace(bb, { { x + px(8), h }, { x + px(8), h - px(40) } }, px(3), 0x22)
        end
        return
    end
    local col = (o.W - 2 * o.M - HEAD) / 7
    for w = 0, o.weeks - 1 do
        local y, left, right = o.first + w * o.pitch, o.M - px(6), o.W - o.M + px(6)
        for i = 0, 4 do Scene.trace(bb, { { left, y + i * GAP }, { right, y + i * GAP } }, px(2.2), 0x88) end
        Scene.trace(bb, { { left, y }, { left, y + 4 * GAP } }, px(3), 0x33)
        clef(bb, o.M + px(34), y)
        for c = 1, 7 do
            local x = c == 7 and right or o.M + HEAD + c * col
            Scene.trace(bb, { { x, y }, { x, y + 4 * GAP } }, px(2.6), 0x55)
        end
        if w == o.weeks - 1 then Scene.trace(bb, { { right - px(12), y }, { right - px(12), y + 4 * GAP } }, px(2.6), 0x55); Scene.trace(bb, { { right - px(1), y }, { right - px(1), y + 4 * GAP } }, px(8), 0x33) end
    end
end

local function minutes(o, d)
    if d < 1 or d > o.days then return 0 end
    local r = Store.reading[("%04d-%02d-%02d"):format(o.year, o.month, d)]
    return r and (r.seconds or 0) / 60 or 0
end
-- Where its note sits: half a gap for every step up, from below the lowest line to above the highest.
-- Six weeks stand closer together, so there they stay a step lower.
local function high(o, m) return 4.5 * GAP - floor(min(1, m / 150) ^ 0.6 * (o.weeks > 5 and 7 or 8) + 0.5) * GAP / 2 end

local function head(bb, x, y, tone, light)
    local dot = {}
    for i = 0, 17 do
        local a = i / 9 * pi
        local u, v = cos(a) * px(13), sin(a) * px(8.6)
        dot[#dot + 1] = { x + u * 0.94 + v * 0.34, y + v * 0.94 - u * 0.34 }
    end
    Scene.poly(bb, dot, light and 255 or tone)
    dot[#dot + 1] = dot[1]
    Scene.trace(bb, dot, px(light and 4 or 2), tone)
end

function Tune.day(p, o, d, now, picked)
    local bb, _x, _y, cx = p.bb, Tune.cell(o, d)
    local slot = o.lead + d - 1
    local top = o.first + floor(slot / 7) * o.pitch
    local tight = o.weeks > 5
    local under = top + 4 * GAP + px(tight and 38 or 46)
    local m = minutes(o, d)
    if m >= 1 and (now or d <= o.upto) then
        local y = top + high(o, m)
        for line = 5, floor((y - top) / GAP + 0.01) do Scene.trace(bb, { { cx - px(21), top + line * GAP }, { cx + px(21), top + line * GAP } }, px(2.4), 0x55) end
        -- One stroke over days in a row; a day by itself gets its own flag.
        local before, after = slot % 7 > 0 and d - 1 >= 1 and minutes(o, d - 1) >= 1, slot % 7 < 6 and (d + 1 <= o.upto or o.now and d + 1 == o.upto + 1) and minutes(o, d + 1) >= 1
        local tip, sx = min(top - px(4), y - px(34)), cx + px(12)
        tip = max(tip, top - px(22))
        if before or after then tip = top - px(tight and 10 or 20) end
        Scene.trace(bb, { { sx, y - px(3) }, { sx, tip } }, px(3.4), 0x11)
        if after then local col = (o.W - 2 * o.M - HEAD) / 7; Scene.poly(bb, { { sx - px(1.6), tip }, { sx + col + px(1.6), tip }, { sx + col + px(1.6), tip + px(9) }, { sx - px(1.6), tip + px(9) } }, 0x11)
        elseif not before then Scene.trace(bb, { { sx, tip }, { sx + px(5), tip + px(12) }, { sx + px(17), tip + px(21) }, { sx + px(15), tip + px(36) } }, px(4), 0x11) end
        head(bb, cx, y, 0x11)
    elseif d <= o.upto then
        -- A rest, the kind that looks like a bolt.
        local y = top + GAP * 0.7
        Scene.trace(bb, { { cx - px(5), y }, { cx + px(7), y + px(13) }, { cx - px(4), y + px(23) }, { cx + px(8), y + px(36) } }, px(4.4), 0x66)
        Scene.trace(bb, { { cx + px(8), y + px(36) }, { cx - px(5), y + px(33) }, { cx - px(3), y + px(44) } }, px(3.4), 0x66)
    elseif now then head(bb, cx, top + 2 * GAP, 0x11, true) end
    if now then p:rect(cx - px(27), under - px(28), px(54), px(36), p.INK, 19)
    elseif picked then p:frame(cx - px(28), under - px(30), px(56), px(40), 4, 20, p.INK) end
    p:text(tostring(d), cx, under, 30, { bold = now, align = "center", color = now and p.WHITE or d <= o.upto and p.GREY or p.INK })
end

-- The names of the days, each over its own bar.
function Tune.page(p, o)
    local col = (o.W - 2 * o.M - HEAD) / 7
    for i = 1, 7 do p:text(os.date("%a", os.time{ year = 2023, month = 1, day = i, hour = 12 }), o.M + HEAD + (i - 0.5) * col, px(312), 27, { align = "center" }) end
    for d = 1, o.days do p:day(("%04d-%02d-%02d"):format(o.year, o.month, d), d) end
end

return Tune
