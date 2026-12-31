-- Stamps: an album page for every month. A stamp gets stuck in for each day that comes, and the day after there's a
-- postmark over it. What's still to come is an empty place with a number.
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, sin, pi = math.floor, math.sin, math.pi

local Stamps = { title = "Stamps", paper = true, cell = Scene.cell }
local ALL = { "anchor", "apple", "bone", "book-open", "camera", "candy", "carrot", "castle", "cherry", "cloud-rain", "coffee", "compass", "cookie", "crown", "fish", "flower", "gem", "headphones",
    "hourglass", "ice-cream-cone", "key", "leaf", "lightbulb", "moon-star", "mountain-snow", "music", "paw-print", "peanut", "planet", "rocket", "sailboat", "snowflake", "star", "telescope", "tent", "tree", "tree-palm", "trophy", "umbrella", "plane" }
Stamps.ALL = ALL
local PANEL = { 0xDD, 0xFF, 0x44, 0xBB, 0xEE, 0x22, 0xCC }

function Stamps.view(o)
    o.pitch = px(o.weeks > 5 and 114 or o.weeks < 5 and 150 or 132)
    o.first = px(372)
    o.H = o.first - px(34) + o.weeks * o.pitch + px(14)
end
function Stamps.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + i * o.pitch - px(50) end end
    return {}, weeks
end

-- Which picture is on which day: the whole box of them, shuffled anew every month.
local function sheet(o)
    local roll, list = Scene.dice(o.year * 12 + o.month), { unpack(ALL) }
    for i = #list, 2, -1 do local j = floor(roll() * i) + 1; list[i], list[j] = list[j], list[i] end
    return list
end

-- The edge with the holes: small bites all the way round.
local function edge(x, y, w, h)
    local out = {}
    local function side(x0, y0, x1, y1, long)
        local n = floor(long / px(11) + 0.5)
        local ux, uy = (x1 - x0) / n, (y1 - y0) / n
        for i = 0, n - 1 do
            for s = 0, 4 do
                local t, deep = i + s / 5, sin(s / 5 * pi) * px(3.6)
                out[#out + 1] = { x0 + ux * t - uy / px(11) * deep, y0 + uy * t + ux / px(11) * deep }
            end
        end
    end
    side(x, y, x + w, y, w); side(x + w, y, x + w, y + h, h); side(x + w, y + h, x, y + h, w); side(x, y + h, x, y, h)
    return out
end

local function stamp(bb, name, x, y, w, h, d, panel, line)
    local rim = edge(x, y, w, h)
    Scene.poly(bb, rim, 255)
    rim[#rim + 1] = rim[1]
    Scene.trace(bb, rim, px(2.6), line or 0x33)
    local m = px(9)
    Scene.poly(bb, { { x + m, y + m }, { x + w - m, y + m }, { x + w - m, y + h - m }, { x + m, y + h - m } }, panel)
    local dark = panel < 0x99
    Scene.stand(bb, "@stamps/" .. name, x + w * 0.58, y + h - m - px(5), h - 2 * m - px(12), dark and 255 or 0x11, dark and panel or 255)
end

-- Two rings and a few waves, never quite in the same place.
local function postmark(bb, x, y, w, h, seed)
    local roll = Scene.dice(seed)
    local r, cx, cy, tone = px(23), x + w * (0.06 + roll() * 0.12), y + h * (0.55 + roll() * 0.3), 0x66
    for i = 1, 2 do
        local ring, R = {}, r - (i - 1) * px(8)
        for a = 0, 20 do ring[#ring + 1] = { cx + math.cos(a / 10 * pi) * R, cy + sin(a / 10 * pi) * R } end
        Scene.trace(bb, ring, px(2.6), tone)
    end
    for i = -1, 1 do
        local wave, y0 = {}, cy + i * px(12) - px(2)
        for s = 0, 14 do wave[#wave + 1] = { cx + r + px(3) + s * w * 0.045, y0 + sin(s * 1.35 + i) * px(3.2) - s * px(0.6) } end
        Scene.trace(bb, wave, px(2.6), tone)
    end
end

local function place(o, d)
    local x, y = Scene.cell(o, d)
    local col = (o.W - 2 * o.M) / 7
    local roll = Scene.dice(o.year * 372 + o.month * 31 + d); roll()
    local w, h = col - px(18), o.pitch - px(16)
    return x + px(9) + (roll() - 0.5) * px(6), y + px(8) + (roll() - 0.5) * px(5), w, h, floor(roll() * #PANEL) + 1
end

function Stamps.paint(bb, o)
    if not o.lead then -- a short row of them on the right, under a page's name
        local h, x = px(62), o.W - px(36)
        for i = 1, 3 do
            x = x - px(74)
            stamp(bb, ALL[(o.year * 5 + i * 11) % #ALL + 1], x, floor(o.H) - h - px(16) + (i % 2) * px(4), px(66), h, i, PANEL[(i * 2 + o.year) % #PANEL + 1])
        end
        return
    end
    local list = sheet(o)
    for d = 1, o.days do
        local x, y, w, h, tone = place(o, d)
        if d <= o.upto then
            stamp(bb, list[d], x, y, w, h, d, PANEL[tone])
            postmark(bb, x, y, w, h, o.year * 372 + o.month * 31 + d)
        elseif not (o.now and d == o.upto + 1) then
            -- Four corners to hold the one that will come.
            local s = px(17)
            for _i, c in ipairs{ { x, y, 1, 1 }, { x + w, y, -1, 1 }, { x, y + h, 1, -1 }, { x + w, y + h, -1, -1 } } do
                Scene.trace(bb, { { c[1] + c[3] * s, c[2] }, { c[1], c[2] }, { c[1], c[2] + c[4] * s } }, px(3), 0x99)
            end
        end
    end
end

function Stamps.day(p, o, d, now, picked)
    local x, y, w, h, tone = place(o, d)
    if now then stamp(p.bb, sheet(o)[d], x - px(5), y - px(5), w + px(10), h + px(10), d, 0x11, 0x11)
    elseif d > o.upto then
        p:text(tostring(d), x + w / 2, y + h / 2 + px(15), 42, { face = "display", align = "center", color = p.INK })
        if picked then p:rect(x + w / 2 - px(20), y + h - px(20), px(40), px(5), p.INK, 2) end
        return
    end
    -- What it's worth: the day.
    local panel = now and 0x11 or PANEL[tone]
    local wide = p:text(tostring(d), 0, 0, 34, { face = "display", measure = true })
    if not now then Scene.poly(p.bb, { { x + px(9), y + px(9) }, { x + px(21) + wide, y + px(9) }, { x + px(21) + wide, y + px(44) }, { x + px(9), y + px(44) } }, panel) end
    p:text(tostring(d), x + px(15), y + px(40), 34, { face = "display", color = panel < 0x99 and p.WHITE or p.INK })
    if picked and not now then p:rect(x + px(4), y + h + px(3), w - px(8), px(6), p.INK, 2) end
end

return Stamps
