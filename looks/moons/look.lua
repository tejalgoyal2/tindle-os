-- Moons: every day under the moon it really has. The month waxes and wanes across the page.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min = math.floor, math.max, math.min

local Moons = { title = "Moons", paper = true, ink = 255, cell = Scene.cell }

local function lit(year, month, day) return Scene.moon(os.time{ year = year, month = month, day = day, hour = 21 }) end

-- The sky ends in the rim of a world, seen from above.
function Moons.shape(o)
    local rim, tall = Scene.line(o.W), px(o.lead and 20 or 34)
    for x = 0, o.W - 1 do rim[x] = o.H - px(o.lead and 2 or 6) - tall * (1 - ((x - o.W / 2) / (o.W / 2)) ^ 2) end
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = rim end
    return {}, weeks
end

local function sky(bb, W, H, rim, seed, haze)
    local grain = Scene.grain()
    haze = px(haze or 70)
    for y = 0, H - 1 do
        local line, g = Scene.row(bb, y), grain + (y % 64) * 64
        local base = 0x20 + 0x1C * y / H
        for x = 0, W - 1 do
            local d = rim[x] - y
            local v = base
            if d <= 0 then v = 262 elseif d < haze then v = base + (0xC8 - base) * (1 - d / haze) ^ 3 end
            line[x] = max(0, min(15, floor((v + g[x % 64]) / 17))) * 17
        end
    end
    local roll = Scene.dice(seed)
    for _i = 1, floor(W * H / px(100) ^ 2) do
        local x, y, b = roll() * W, roll() * H, roll()
        if y < rim[floor(x)] - haze then Scene.round(bb, x, y, px(b > 0.9 and 5 or 3), px(b > 0.9 and 5 or 3), px(3), 0x66 + floor(b * 8) * 17) end
    end
end

-- On the other pages it depends on which night it is.
function Moons.key(o) return o.lead and "" or os.date("%Y%m%d") end

function Moons.paint(bb, o, weeks)
    sky(bb, o.W, o.H, weeks[1], o.year * 12 + o.month, o.lead and 26)
    if not o.lead then
        -- Tonight in the middle, the nights around it to both sides.
        local now, y, gap = os.time(), o.H - px(66), px(66)
        for i = -4, 4 do
            local r = px(i == 0 and 25 or 17 - math.abs(i) * 1.5)
            Scene.luna(bb, o.W - o.M - px(290) + i * gap, y - (4 - math.abs(i)) * px(2), r, Scene.moon(now + i * 86400), i == 0 and 255 or 0xAA, 0x33)
        end
        return
    end
    for w = 0, o.weeks - 1 do -- the path they travel
        local y = o.first - px(34) + (w + 0.5) * o.pitch - px(18)
        Scene.trace(bb, { { o.M + px(6), y }, { o.W - o.M - px(6), y } }, px(2), 0x44)
    end
    for d = 1, o.days do
        if not (o.now and d == o.upto + 1) then
            local _x, _y, cx, cy = Scene.cell(o, d)
            Scene.luna(bb, cx, cy - px(18), px(33), lit(o.year, o.month, d), d <= o.upto and 0xAA or 0xFF, d <= o.upto and 0x33 or 0x55)
        end
    end
end

function Moons.day(page, o, d, now, picked)
    local _x, _y, cx, cy = Scene.cell(o, d)
    if now then
        Scene.glow(page.bb, cx, cy - px(24), px(76), 0.55)
        Scene.luna(page.bb, cx, cy - px(24), px(39), lit(o.year, o.month, d), 255, 0x44)
    end
    if picked and not now then page:frame(cx - px(41), cy - px(59), px(82), px(82), 3, 41, page.WHITE) end
    page:text(tostring(d), cx, cy + px(45), now and 36 or 30, { align = "center", bold = now or picked, color = Blitbuffer.Color8((now or picked) and 255 or d <= o.upto and 0x88 or 0xDD) })
end

-- Asleep: the whole month in a ring, with its name in the middle.
function Moons.asleep(p, now)
    local W, H = p.W, p.H
    local _far, rim = Moons.shape{ W = W, H = H, weeks = 1 }
    sky(p.bb, W, H, rim[1], now.year * 12 + now.month)
    local days = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local cx, cy, r = W / 2, H * 0.46, W * 0.385
    local full, new, best, least = 1, 1, 1, 1
    for d = 1, days do
        local a, m = (d - 1) / days * 2 * math.pi - math.pi / 2, lit(now.year, now.month, d)
        if math.abs(m - 0.5) < best then full, best = d, math.abs(m - 0.5) end
        if min(m, 1 - m) < least then new, least = d, min(m, 1 - m) end
        Scene.luna(p.bb, cx + math.cos(a) * r, cy + math.sin(a) * r, px(43), m, 0xFF, 0x33)
        p:text(tostring(d), cx + math.cos(a) * (r - px(76)), cy + math.sin(a) * (r - px(76)) + px(9), 26, { align = "center", color = Blitbuffer.Color8(0x99) })
    end
    p:text(os.date("%B"), cx, cy + px(12), 118, { face = "display", align = "center", color = p.WHITE })
    p:text(os.date("%Y"), cx, cy + px(78), 46, { face = "display", align = "center", color = Blitbuffer.Color8(0xBB) })
    p:text("New moon " .. new .. ", full moon " .. full, cx, H - px(150), 36, { align = "center", color = Blitbuffer.Color8(0xBB) })
end

return Moons
