-- Manga: every week is a panel, cut at a slant. Today is where all the lines run to.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min, abs, sqrt = math.floor, math.max, math.min, math.abs, math.sqrt

local Manga = { title = "Manga", paper = true, cell = Scene.cell }

-- Screentone: dots on a slanted grid, as big as `much` (0 to 1) says for that place.
local function dots(size, tone, much)
    return function(x, y)
        local u, v = (x + y) * 0.7071 / size, (x - y) * 0.7071 / size
        u, v = u - floor(u) - 0.5, v - floor(v) - 0.5
        local m = much(x, y)
        if m <= 0 then return 255 end
        return u * u + v * v < m * 0.32 and tone or 255
    end
end
-- Lines that all run to one place, and stop before they get there.
local function rush(bb, shape, cx, cy, near, tone, seed, n)
    local roll = Scene.dice(seed)
    local thick = {}
    for i = 0, n - 1 do thick[i] = { 0.12 + roll() * 0.55, near * (1 + roll() * 0.9) } end
    Scene.poly(bb, shape, function(x, y)
        local dx, dy = x - cx, (y - cy) * 1.25
        local d = sqrt(dx * dx + dy * dy)
        local a = (math.atan2(dy, dx) / (2 * math.pi) + 0.5) * n
        local i = floor(a) % n
        local t = thick[i]
        if d < t[2] then return 255 end
        return abs(a - floor(a) - 0.5) < t[1] * 0.5 * min(1, (d - t[2]) / (near * 3) + 0.15) and tone or 255
    end)
end
-- Lines along the way something moves.
local function speed(bb, shape, from, to, seed, tone)
    local roll, rows = Scene.dice(seed), {}
    Scene.poly(bb, shape, function(x, y)
        local i = floor(y / px(5))
        local r = rows[i]
        if not r then r = { roll() < 0.5, roll() ^ 2 }; rows[i] = r end
        if not r[1] then return 255 end
        local t = (x - from) / (to - from)
        return t > 0.25 + r[2] * 0.75 and y % px(5) < px(3) * min(1, (t - r[2] * 0.75) * 2) and tone or 255
    end)
end
local function outline(bb, shape, width)
    local all = {}
    for i, p in ipairs(shape) do all[i] = p end
    all[#all + 1] = shape[1]
    Scene.trace(bb, all, width, 0x11)
end
-- A shout: a star with uneven points.
local function burst(cx, cy, w, h, n, seed)
    local roll, out = Scene.dice(seed), {}
    for i = 0, 2 * n - 1 do
        local a, r = i / n * math.pi + 0.1, i % 2 == 0 and 1 + roll() * 0.22 or 0.74
        out[#out + 1] = { cx + math.cos(a) * w * r, cy + math.sin(a) * h * r }
    end
    return out
end

function Manga.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

function Manga.paint(bb, o)
    local W, H = o.W, o.H
    if not o.lead then
        -- One long panel under the page's name, its tone thickening to the right.
        local top, foot = H - px(74), H - px(12)
        local shape = { { -px(10), top + px(30) }, { W + px(10), top - px(6) }, { W + px(10), foot - px(16) }, { -px(10), foot } }
        Scene.poly(bb, shape, dots(px(11), 0x55, function(x) return (x / W) ^ 1.4 * 0.9 end))
        outline(bb, shape, px(6))
        return
    end
    local left, right, top = px(16), W - px(16), o.first - px(40)
    local seed, slant = o.year * 12 + o.month, {}
    for w = 0, o.weeks do slant[w] = (w == 0 or w == o.weeks) and 0 or px(13) * ((w + seed) % 2 == 0 and 1 or -1) end
    for w = 1, o.weeks do
        local a, b, gap = top + (w - 1) * o.pitch, top + w * o.pitch, px(6)
        local shape = { { left, a - slant[w - 1] + gap }, { right, a + slant[w - 1] + gap }, { right, b + slant[w] - gap }, { left, b - slant[w] - gap } }
        local kind = (w + seed) % 4
        local hero = o.now and floor((o.lead + o.upto) / 7) + 1 == w
        if hero then
            local _x, _y, cx, cy = Scene.cell(o, o.upto + 1)
            rush(bb, shape, cx, cy, px(120), 0x88, seed, 110)
        elseif kind == 0 then Scene.poly(bb, shape, dots(px(12), 0x88, function(x, y) return max(0, (x / W - 0.35) * 0.9 + (y - a) / o.pitch * 0.25) end))
        elseif kind == 1 then speed(bb, shape, left, right, seed + w, 0x99)
        elseif kind == 2 then Scene.poly(bb, shape, dots(px(12), 0x88, function(x, y) return max(0, 0.75 - x / W * 0.95 + (b - y) / o.pitch * 0.2) end))
        else Scene.poly(bb, shape, dots(px(9), 0xAA, function(_x, y) return ((y - a) / o.pitch) ^ 1.6 * 0.9 end)) end
        outline(bb, shape, px(6))
    end
end

-- A number that stays readable on any tone: ink with paper around it.
local function print(page, text, x, y, size, color, bold)
    local opts = { face = "display", align = "center", color = page.WHITE }
    for _i, d in ipairs{ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 }, { 0, -1.4 }, { 0, 1.4 }, { -1.4, 0 }, { 1.4, 0 } } do page:text(text, x + d[1] * px(4), y + d[2] * px(4), size, opts) end
    page:text(text, x, y, size, { face = "display", align = "center", color = color, bold = bold })
end

function Manga.day(page, o, d, now, picked)
    local _x, _y, cx, cy = Scene.cell(o, d)
    cy = cy - px(4)
    if now then
        local star = burst(cx, cy, px(80), px(58), 11, d + 3)
        Scene.poly(page.bb, star, 255)
        outline(page.bb, star, px(6))
        page:text(d .. "!", cx, cy + px(18), 54, { face = "display", align = "center" })
        return
    end
    if picked then
        Scene.round(page.bb, cx - px(44), cy - px(38), px(88), px(76), px(38), 255)
        Scene.round(page.bb, cx - px(44), cy - px(38), px(88), px(76), px(38), 0x11, px(5))
    end
    print(page, tostring(d), cx, cy + px(16), 46, d <= o.upto and Blitbuffer.Color8(0x55) or page.INK)
end

-- Asleep: the first page of the month.
function Manga.asleep(p, now)
    local W, H, bb, e = p.W, p.H, p.bb, px(26)
    local seed = now.year * 12 + now.month
    local big = { { e, e }, { W - e, e }, { W - e, H * 0.6 }, { e, H * 0.67 } }
    rush(bb, big, W / 2, H * 0.32, px(330), 0x22, seed, 190)
    outline(bb, big, px(9))
    local star = burst(W / 2, H * 0.32, px(500), px(300), 17, seed + 5)
    Scene.poly(bb, star, 255)
    outline(bb, star, px(9))
    local name, size = os.date("%B"), 190
    while p:text(name, 0, 0, size, { face = "display", measure = true }) > px(700) do size = size - 6 end
    p:text(name, W / 2, H * 0.32 + px(34), size, { face = "display", align = "center" })
    p:text(os.date("%Y"), W / 2, H * 0.32 + px(120), 62, { face = "display", align = "center", color = p.GREY })
    -- Below it, night: a moon in thick tone, and somebody fast asleep somewhere outside the frame.
    local night = { { e, H * 0.67 + px(24) }, { W * 0.62, H * 0.6 + px(24) + (H * 0.07) * (1 - 0.62) }, { W * 0.54, H - e }, { e, H - e } }
    Scene.poly(bb, night, dots(px(15), 0x22, function(_x, y) return max(0.12, 1.5 - (y - H * 0.63) / (H * 0.36) * 1.35) end))
    Scene.round(bb, W * 0.3 - px(125), H * 0.81 - px(125), px(250), px(250), px(125), 255)
    Scene.luna(bb, W * 0.3, H * 0.81, px(112), Scene.moon(os.time()), 0xFF, 0x99)
    outline(bb, night, px(9))
    local quiet = { { W * 0.62 + px(26), H * 0.6 + px(24) + (H * 0.07) * (1 - 0.64) }, { W - e, H * 0.6 + px(26) }, { W - e, H - e }, { W * 0.54 + px(26), H - e } }
    Scene.poly(bb, quiet, dots(px(13), 0xAA, function(x, y) return max(0, (y - H * 0.8) / (H * 0.2)) * 0.8 * (x / W) end))
    outline(bb, quiet, px(9))
    p:text("Z", W * 0.68, H * 0.86, 150, { face = "display", align = "center" })
    p:text("z", W * 0.78, H * 0.79, 150, { face = "display", align = "center" })
    p:text("z", W * 0.865, H * 0.735, 100, { face = "display", align = "center" })
end

return Manga
