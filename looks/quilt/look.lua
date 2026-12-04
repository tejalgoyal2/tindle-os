-- A quilt: a patch for every day, sewn on as the days go by. What's still to come is only marked
-- out with a running stitch.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, abs = math.floor, math.abs

local Quilt = { title = "Quilt", paper = true }

-- Eleven cloths. Each says how dark it is at a place, from 0 to 1; `s` is the size of its pattern.
local CLOTH = {
    function(x, y, s) x, y = x % s - s / 2, y % s - s / 2; return x * x + y * y < s * s * 0.05 and 1 or 0 end, -- dots
    function(x, y, s) return (x + y) % s < s * 0.42 and 1 or 0 end, -- slanted stripes
    function(x, y, s) return ((x % s < s / 2) ~= (y % s < s / 2)) and 1 or 0 end, -- checks
    function(x, y, s) return (x % s < s * 0.4 and 0.5 or 0) + (y % s < s * 0.4 and 0.5 or 0) end, -- gingham
    function(x, y, s) return abs(x % s - s / 2) + abs(y % s - s / 2) < s * 0.27 and 1 or 0 end, -- diamonds
    function(x, y, s) return (y + abs(x % (2 * s) - s) * 0.7) % s < s * 0.4 and 1 or 0 end, -- zigzag
    function(x, _y, s) return x % s < s * 0.36 and 1 or 0 end, -- stripes
    function(x, y, s) x, y = x % s, y % s; return (abs(x - s / 2) < s * 0.09 and abs(y - s / 2) < s * 0.28 or abs(y - s / 2) < s * 0.09 and abs(x - s / 2) < s * 0.28) and 1 or 0 end, -- crosses
    function(x, y, s) local d = math.sqrt((x % s - s / 2) ^ 2 + (y % s) ^ 2); return (d % (s * 0.34) < s * 0.13) and 1 or 0 end, -- shells
    function() return 0 end, -- plain
    function(x, y, s) return (x % s < s * 0.12 or y % s < s * 0.12) and 1 or 0 end, -- windowpane
}
local BACK, INK = { 0xEE, 0xDD, 0xEE, 0xFF, 0xCC, 0xEE, 0xDD, 0xBB, 0xEE, 0xCC, 0xFF }, { 0x99, 0xBB, 0xCC, 0xAA, 0xEE, 0xBB, 0xBB, 0xEE, 0xBB, 0xCC, 0xBB }

local function patch(bb, x, y, w, h, n, s)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local cloth, back, ink = CLOTH[n], BACK[n], INK[n]
    local shades = {}
    for i = 0, 2 do shades[i] = floor((back + (ink - back) * i / 2) / 17 + 0.5) * 17 end
    for sy = math.max(0, y), math.min(bb:getHeight() - 1, y + h - 1) do
        local row = Scene.row(bb, sy)
        for sx = math.max(0, x), math.min(bb:getWidth() - 1, x + w - 1) do row[sx] = shades[floor(cloth(sx - x, sy - y, s) * 2)] end
    end
end

-- A running stitch around a patch, never quite straight.
local function sew(bb, x, y, w, h, tone, roll)
    local long, gap, thick = px(13), px(9), px(3)
    local function along(x0, y0, x1, y1)
        local all = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
        local n = floor(all / (long + gap))
        for i = 0, n - 1 do
            local a, b = (i * (long + gap) + gap / 2) / all, (i * (long + gap) + gap / 2 + long) / all
            local off = (roll() - 0.5) * px(3)
            local dx, dy = y1 == y0 and 0 or off, y1 == y0 and off or 0
            Scene.stroke(bb, { { x0 + (x1 - x0) * a + dx, y0 + (y1 - y0) * a + dy }, { x0 + (x1 - x0) * b, y0 + (y1 - y0) * b } }, thick, tone, i, 0)
        end
    end
    along(x, y, x + w, y); along(x, y + h, x + w, y + h); along(x, y, x, y + h); along(x + w, y, x + w, y + h)
end

-- On the other pages: a strip of it along the bottom.
function Quilt.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

local function which(roll, before, above)
    local n
    repeat n = 1 + floor(roll() * #CLOTH) until n ~= before and n ~= above
    return n
end

function Quilt.paint(bb, o)
    local roll = Scene.dice(o.year * 31 + o.month)
    if not o.lead then
        local w = (o.W + px(20)) / 11
        local h = math.min(w, o.H - px(156)) -- below the page's name
        local y, last = o.H - h - px(12), 0
        for i = 0, 10 do
            last = which(roll, last)
            patch(bb, i * w - px(10), y, w - px(4), h, last, px(26))
            sew(bb, i * w - px(4), y + px(6), w - px(16), h - px(12), 0x66, roll)
        end
        return
    end
    local col, above, last = (o.W - 2 * o.M) / 7, {}, 0
    for slot = 0, o.weeks * 7 - 1 do
        local d, c = slot - o.lead + 1, slot % 7
        local n = which(roll, last, above[c])
        last, above[c] = n, n
        if d >= 1 and d <= o.days then
            local x, y = Quilt.cell(o, d)
            if d <= o.upto + 1 and o.upto > 0 or d == 1 and o.upto == 0 and o.now then
                patch(bb, x + px(3), y + px(3), col - px(6), o.pitch - px(6), n, px(30))
                sew(bb, x + px(11), y + px(11), col - px(22), o.pitch - px(22), 0x55, roll)
            else sew(bb, x + px(8), y + px(8), col - px(16), o.pitch - px(16), 0xAA, roll) end
        end
    end
end

function Quilt.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - 2 * o.M) / 7
    local x, y = o.M + slot % 7 * col, o.first - px(34) + floor(slot / 7) * o.pitch
    return x, y, x + col / 2, y + o.pitch / 2
end

function Quilt.day(page, o, d, now, picked)
    local x, y, cx, cy = Quilt.cell(o, d)
    local r = px(33)
    if d <= o.upto or now or picked then Scene.round(page.bb, cx - r, cy - r, 2 * r, 2 * r, r, now and 0x22 or 255) end
    if picked and not now then Scene.round(page.bb, cx - r, cy - r, 2 * r, 2 * r, r, 0x33, px(4)) end
    page:text(tostring(d), cx, cy + px(14), 40, { face = "display", align = "center", color = now and page.WHITE or page.INK })
    if now then Scene.stand(page.bb, "@quilt/needle", x + (o.W - 2 * o.M) / 7 - px(20), y + px(46), px(74), 0x22, 250) end
end

return Quilt
