--[[
The land. A month is a set of hills, one per week, going from far and pale to near and dark. The
sky follows the real hour, the moon is the real moon, and the trees follow the seasons. What the
hills are, and what stands on today, is up to the look (looks.lua).

It's worked out once per state and kept on disk, because this is a slow machine.
]]
local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local ffi = require("ffi")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local on = require("tindle/on")
local Art = require("tindle/art")

local floor, max, min, sin, exp, sqrt, pi = math.floor, math.max, math.min, math.sin, math.exp, math.sqrt, math.pi
local Scene = {}

local function px(n) return require("tindle/page").px(n) end
local function Looks() return require("tindle/looks") end
local function row(bb, y) return ffi.cast("uint8_t *", bb:getPixelP(0, y)) end
Scene.row = row
function Scene.line(W) return ffi.new("float[?]", W) end -- a height for every column

-- Grain: which way each pixel leans when a grey falls between two of the sixteen.
local grain
local function lean()
    if not grain then
        local bytes = util.readFromFile(on.dir .. "/art/grain")
        grain = ffi.new("float[4096]")
        for i = 0, 4095 do grain[i] = (bytes:byte(i + 1) - 127.5) / 256 * 19 + 8.5 end
    end
    return grain
end
Scene.grain = lean

-- The same month always has the same hills.
function Scene.dice(seed)
    local s = (seed * 7919 + 104729) % 2147483647
    return function() s = (s * 48271) % 2147483647; return s / 2147483647 end
end
local dice = Scene.dice

function Scene.crest(W, base, roll, waves)
    local c, p = ffi.new("float[?]", W), {}
    for i, w in ipairs(waves) do p[i] = { 2 * pi / (w[1] * (0.8 + roll() * 0.45)), roll() * 2 * pi, w[2] * (0.7 + roll() * 0.6) } end
    for x = 0, W - 1 do
        local y = base
        for i = 1, #p do y = y + sin(x * p[i][1] + p[i][2]) * p[i][3] end
        c[x] = y
    end
    return c
end

-- Far mountains have peaks, not waves.
function Scene.peaks(W, base, tall, roll, n)
    local c, at = ffi.new("float[?]", W), {}
    for i = 0, n + 1 do at[i] = { (i - 0.5 + (roll() - 0.5) * 0.7) * W / n, base - (i % 2 == 0 and 0.15 or 1) * tall * (0.6 + roll() * 0.4) } end
    local i = 0
    local a, b = roll() * 6, roll() * 6
    for x = 0, W - 1 do
        while i < n and x > at[i + 1][1] do i = i + 1 end
        local t = max(0, min(1, (x - at[i][1]) / (at[i + 1][1] - at[i][1])))
        c[x] = at[i][2] + (at[i + 1][2] - at[i][2]) * t + (sin(x * 0.031 + a) * 5 + sin(x * 0.083 + b) * 3 + sin(x * 0.21 + a) * 1.4) * W / 1264
    end
    return c
end

-- What hour it is, in light: sky at the top, sky at the horizon, nearest hill, ink for the sky.
local HOURS = {
    night = { 0x38, 0xC6, 0x56, 255 }, dawn = { 0x9C, 0xF4, 0x66, 0x22 },
    day = { 0xC6, 0xF8, 0x62, 0x22 }, dusk = { 0x5C, 0xE6, 0x58, 255 },
}
Scene.HOURS = { "dawn", "day", "dusk", "night" }
function Scene.hour(h)
    if h < 5 or h >= 20 then return "night" elseif h < 8 then return "dawn" elseif h < 17 then return "day" else return "dusk" end
end
function Scene.ink(hour, look) look = Looks().get(look); return Blitbuffer.Color8(look.ink or look.paper and 0x22 or HOURS[hour][4]) end

-- The dark seas on the moon: where, how wide, how dark.
local SEAS = { { -0.35, -0.38, 0.42, 34 }, { 0.12, -0.42, 0.3, 30 }, { 0.42, -0.12, 0.3, 30 }, { -0.55, 0.05, 0.4, 26 }, { -0.1, 0.42, 0.34, 18 }, { 0.62, 0.22, 0.2, 20 } }

-- How far through its month the moon is: 0 new, half full.
function Scene.moon(t) return ((t - 947182440) / 86400 / 29.530588853) % 1 end

-- The lines of the land, as the look that was chosen draws them.
function Scene.shape(o)
    return Looks().get(o.look).shape(o, dice(o.year * 12 + o.month), o.k or o.W / 1264)
end

-- One row of the picture at a time, so it needs next to no memory while it works.
function Scene.land(bb, o)
    local W, H, g = o.W, o.H, lean()
    local light, k = HOURS[o.hour], W / 1264
    local dark, haze, horizon = o.hour == "night" or o.hour == "dusk", light[2], o.first
    local look, far, weeks = Looks().get(o.look), Scene.shape(o)
    -- The hills, far to near: each is dark along its crest and sinks into mist.
    local hills = { { far[1], haze - 52, haze - 6, 1 / (120 * k), horizon + 120 * k, o.cold and look.grows and 46 * k }, { far[2], haze - 78, haze, 1 / (90 * k), horizon + 130 * k } }
    for i = 1, o.weeks do
        local near = o.weeks > 1 and (i - 1) / (o.weeks - 1) or 1
        hills[#hills + 1] = { weeks[i], (haze - 92) + (light[3] - (haze - 92)) * near ^ 0.8, i == o.weeks and 255 or min(255, haze + 6 + (255 - haze) * near ^ 0.6),
            1 / ((44 + 4 * near) * k), i == o.weeks and H or horizon + i * o.pitch + 40 * k }
        if look.hill then look.hill(hills[#hills], near, o, k, light) end
    end
    for _, h in ipairs(hills) do
        local top = H
        for x = 0, W - 1 do top = min(top, h[1][x]) end
        h.top = floor(top) - 1
        -- How dark it still is so many quarter pixels below the crest.
        local fade = ffi.new("float[?]", 4 * floor(h[5] - top + 4))
        for i = 0, 4 * floor(h[5] - top + 4) - 1 do
            local d = i / 4
            local e = d * h[4]
            local v = h[3] + (h[2] - h[3]) * (0.55 * exp(-e) + 0.45 * exp(-e * e * 0.28))
            if h[6] and d < h[6] then v = v + (h[3] - v) * 0.6 * (1 - d / h[6]) end
            if h.foam and d < h.foam then v = 250 end
            if h.rim and d < h.rim then v = 0x99 end
            fade[i] = v
        end
        h.fade = fade
    end
    local stars = {}
    if o.hour == "night" then
        local roll = dice(o.year * 372 + o.month * 31)
        for _ = 1, floor(120 * horizon / (420 * k)) do
            local x, y, b = floor(roll() * (W - 3)) + 1, floor(roll() ^ 1.6 * horizon * 0.72) + 1, roll()
            local function star(sx, sy, much) stars[sy] = stars[sy] or {}; table.insert(stars[sy], { sx, much }) end
            star(x, y, 90 + b * 150)
            if b > 0.55 then for _i, d in ipairs{ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } } do star(x + d[1], y + d[2], (90 + b * 150) * (b > 0.9 and 0.8 or 0.35)) end end
        end
    end
    local mx, my, mr, lit = o.moon_x, o.moon_y, o.moon_r, dark and o.moon
    local melt = floor((o.melt or 56) * k)
    local p = ffi.new("float[?]", W)
    for y = 0, H - 1 do
        local sky = light[1] + (light[2] - light[1]) * min(1, y / horizon) ^ 1.25
        for x = 0, W - 1 do p[x] = sky end
        if mx and math.abs(y - my) < mr * 7 then -- light around the sun or moon
            for x = max(0, floor(mx - mr * 7)), min(W - 1, floor(mx + mr * 7)) do
                local d = sqrt((x - mx) ^ 2 + (y - my) ^ 2) / mr
                if d < 7 then p[x] = min(255, p[x] + (255 - p[x]) * 0.5 * (1 - d / 7) ^ 2.4) end
            end
        end
        for _, st in ipairs(stars[y] or {}) do p[st[1]] = min(255, p[st[1]] + st[2]) end
        if mx and math.abs(y - my) <= mr + 1 then
            for x = max(0, floor(mx - mr - 1)), min(W - 1, floor(mx + mr + 1)) do
                local dx, dy = (x - mx) / mr, (y - my) / mr
                local a = max(0, min(1, (1 - sqrt(dx * dx + dy * dy)) * mr + 0.5))
                if a > 0 then
                    local tone = 255
                    if lit then
                        local edge = sqrt(max(0, 1 - dy * dy)) * math.cos(2 * pi * lit)
                        tone = 255 - (1 - max(0, min(1, (lit < 0.5 and dx - edge or -dx - edge) * mr * 0.5 + 0.5))) * (229 - light[1])
                        for i = 1, #SEAS do
                            local m = SEAS[i]
                            local d = ((dx - m[1]) ^ 2 + (dy - m[2]) ^ 2) / m[3] ^ 2
                            if d < 1 then tone = tone - m[4] * (1 - d) end
                        end
                    end
                    p[x] = p[x] * (1 - a) + tone * a
                end
            end
        end
        for i = 1, #hills do
            local h = hills[i]
            if y >= h.top and y <= h[5] then
                local c, fade = h[1], h.fade
                for x = 0, W - 1 do
                    local d = y - c[x] + 1
                    if d >= 1 then p[x] = fade[floor(d * 4)] elseif d > 0 then p[x] = p[x] * (1 - d) + fade[0] * d end
                end
            end
        end
        if y >= H - melt then -- the last of it melts into the paper the rest of the page is on
            local t = (y - (H - melt)) / melt
            t = t * t * (3 - 2 * t)
            for x = 0, W - 1 do p[x] = p[x] + (262 - p[x]) * t end
        end
        local q, gr = row(bb, y), g + (y % 64) * 64
        for x = 0, W - 1 do
            local n = floor((p[x] + gr[x % 64]) / 17)
            q[x] = (n < 0 and 0 or n > 15 and 15 or n) * 17
        end
    end
    if look.after then look.after(bb, o, far, weeks, k) end
    return weeks
end

-- Each hour of a place is worked out once and then kept ready, until the month or the moon moves on.
local function kept(o, keep)
    local prefix = "land-" .. keep .. "-" .. o.look .. "-" .. o.hour .. "-"
    return Art.dir("ready"), prefix, prefix .. table.concat({ on.n, o.W, floor(o.H), o.year, o.month, o.weeks, floor(o.first), floor(o.pitch), o.moon and floor(o.moon * 29.5) or "x", o.cold and 1 or 0, o.upto or "x", floor(o.pitch * 7 + (o.tall or 1) * 100),
        lfs.attributes(Looks().dir(o.look) .. "/look.lua", "modification") or 0, Looks().get(o.look).key and Looks().get(o.look).key(o) or "" }, "-")
end
function Scene.paint(bb, o, keep)
    o.look = Looks().get(o.look).name
    local ok, weeks = pcall(Scene.painted, bb, o, keep)
    if ok then return weeks end
    -- A look that can't be drawn makes way for the valley.
    Looks().drop(o.look, weeks)
    bb:fill(Blitbuffer.COLOR_WHITE)
    o.look = "valley"
    return Scene.painted(bb, o, keep)
end
function Scene.painted(bb, o, keep)
    local dir, prefix, name = kept(o, keep)
    if lfs.attributes(dir .. name, "size") == o.W * o.H then
        local f = io.open(dir .. name, "rb")
        for y = 0, o.H - 1 do ffi.copy(row(bb, y), f:read(o.W), o.W) end
        f:close()
        local _far, weeks = Scene.shape(o)
        return weeks
    end
    local look, weeks = Looks().get(o.look), nil
    if look.paper then
        local _far
        _far, weeks = Scene.shape(o)
        look.paint(bb, o, weeks)
        if bb:getHeight() > o.H then bb:paintRect(0, floor(o.H), o.W, bb:getHeight() - floor(o.H), Blitbuffer.COLOR_WHITE) end -- nothing runs on below it
    else weeks = Scene.land(bb, o) end
    for old in lfs.dir(dir) do if old:sub(1, #prefix) == prefix then os.remove(dir .. old) end end
    local f = io.open(dir .. name .. ".tmp", "wb")
    if f then
        for y = 0, o.H - 1 do f:write(ffi.string(row(bb, y), o.W)) end
        f:close()
        os.rename(dir .. name .. ".tmp", dir .. name)
    end
    return weeks
end
-- The same, ahead of time.
function Scene.ready(o, keep)
    o.look = Looks().get(o.look).name
    local dir, _prefix, name = kept(o, keep)
    if lfs.attributes(dir .. name, "size") == o.W * o.H then return end
    local bb = Blitbuffer.new(o.W, floor(o.H), Blitbuffer.TYPE_BB8)
    bb:fill(Blitbuffer.COLOR_WHITE)
    Scene.paint(bb, o, keep)
    bb:free()
end

-- Lamplight: everything around x, y gets lighter, most in the middle.
function Scene.glow(bb, x, y, r, much)
    local g = lean()
    for sy = max(0, floor(y - r)), min(bb:getHeight() - 1, floor(y + r)) do
        local q, gr = row(bb, sy), g + (sy % 64) * 64
        for sx = max(0, floor(x - r)), min(bb:getWidth() - 1, floor(x + r)) do
            local d = sqrt((sx - x) ^ 2 + (sy - y) ^ 2) / r
            if d < 1 then
                local n = floor((q[sx] + (255 - q[sx]) * much * (1 - d) ^ 1.6 + gr[sx % 64]) / 17)
                q[sx] = min(15, n) * 17
            end
        end
    end
end

-- Drawings ---------------------------------------------------------------------------------
-- In the files, black stands for "the tone asked for" and white for "the light one".
local cut = {}
local function sprite(name, h)
    local key = name .. h
    if cut[key] ~= nil then return cut[key] end
    -- "@sea/boat" belongs to a look and lives with it.
    local whose, own = name:match("^@(%w+)/(.+)$")
    local bb = RenderImage:renderSVGImageFile((whose and Looks().dir(whose) .. "/" .. own or on.dir .. "/art/" .. name) .. ".svg", nil, h)
    if not bb then cut[key] = false return false end
    local w, hh = bb:getWidth(), bb:getHeight()
    local s = { w = w, h = hh, lum = ffi.new("uint8_t[?]", w * hh), alpha = ffi.new("uint8_t[?]", w * hh) }
    for y = 0, hh - 1 do
        local p = bb:getPixelP(0, y)
        for x = 0, w - 1 do s.lum[y * w + x], s.alpha[y * w + x] = p[x].r, p[x].alpha end
    end
    bb:free()
    s.foot = hh -- where the drawing itself ends; below that is only air
    while s.foot > 1 do
        local seen = false
        for x = 0, w - 1 do if s.alpha[(s.foot - 1) * w + x] > 60 then seen = true break end end
        if seen then break end
        s.foot = s.foot - 1
    end
    cut[key] = s
    return s
end
function Scene.forget() cut = {} end

-- Stand a drawing at x (its middle) with its foot at y. Says how wide it is.
function Scene.stand(bb, name, x, y, h, tone, light, flip)
    local s = sprite(name, max(4, floor(h + 0.5)))
    if not s then return 0 end
    local W, H, g = bb:getWidth(), bb:getHeight(), lean()
    local left, top = floor(x - s.w / 2), floor(y - s.h + 0.5)
    for sy = max(0, -top), min(s.h - 1, H - 1 - top) do
        local q, at, gr = row(bb, top + sy), sy * s.w, g + ((top + sy) % 64) * 64
        for sx = max(0, -left), min(s.w - 1, W - 1 - left) do
            local i = at + (flip and s.w - 1 - sx or sx)
            local a = s.alpha[i]
            if a > 0 then
                local v = tone + (light - tone) * s.lum[i] / 255
                local X = left + sx
                local n = floor((q[X] + (v - q[X]) * a / 255 + gr[X % 64]) / 17)
                q[X] = (n < 0 and 0 or n > 15 and 15 or n) * 17
            end
        end
    end
    return s.w
end

-- The same, standing with its lowest line right on y, however much air the drawing has below it.
function Scene.rest(bb, name, x, y, h, tone, light, flip)
    local s = sprite(name, max(4, floor(h + 0.5)))
    if not s then return 0 end
    return Scene.stand(bb, name, x, y + s.h - s.foot, h, tone, light, flip)
end

-- A shape with round corners and smooth edges; KOReader's own are stepped.
function Scene.round(bb, x, y, w, h, r, tone, line)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    r = min(r, w / 2, h / 2)
    for sy = max(0, -y), min(h - 1, bb:getHeight() - 1 - y) do
        local q = row(bb, y + sy)
        local cy = sy + 0.5 < r and r - sy - 0.5 or sy + 0.5 > h - r and sy + 0.5 - h + r or 0
        for sx = max(0, -x), min(w - 1, bb:getWidth() - 1 - x) do
            local cx = sx + 0.5 < r and r - sx - 0.5 or sx + 0.5 > w - r and sx + 0.5 - w + r or 0
            local d = (cx > 0 and cy > 0) and r - sqrt(cx * cx + cy * cy) or min(sx + 0.5, sy + 0.5, w - sx - 0.5, h - sy - 0.5)
            local a = max(0, min(1, d + 0.5))
            if line then a = a * max(0, min(1, line - d + 0.5)) end
            if a > 0 then q[x + sx] = floor((q[x + sx] * (1 - a) + tone * a) / 17 + 0.5) * 17 end
        end
    end
end

-- A line drawn by hand: through the points, a little unsure of itself. `seed` keeps it the same
-- every time it's drawn.
function Scene.stroke(bb, points, width, tone, seed, shake)
    local roll, W, H = dice(seed or 1), bb:getWidth(), bb:getHeight()
    shake = shake or 0
    local r = width / 2
    local a, b, c = roll() * 6, roll() * 6, 0
    for i = 1, #points - 1 do
        local p, q = points[i], points[i + 1]
        local long = sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2)
        local steps = max(1, floor(long / max(1, r * 0.7)))
        for s = 0, steps do
            local t = s / steps
            c = c + 0.7 * max(1, r * 0.7) / 30
            local x = p[1] + (q[1] - p[1]) * t + sin(c + a) * shake
            local y = p[2] + (q[2] - p[2]) * t + sin(c * 1.3 + b) * shake
            local rr = r * (0.82 + 0.18 * sin(c * 0.9 + a))
            for sy = max(0, floor(y - rr - 1)), min(H - 1, floor(y + rr + 1)) do
                local line = row(bb, sy)
                for sx = max(0, floor(x - rr - 1)), min(W - 1, floor(x + rr + 1)) do
                    local cover = min(1, rr - sqrt((sx - x) ^ 2 + (sy - y) ^ 2) + 0.5)
                    if cover > 0 then
                        local v = floor((255 - (255 - tone) * cover) / 17 + 0.5) * 17
                        if v < line[sx] then line[sx] = v end
                    end
                end
            end
        end
    end
end

-- For the flat looks -----------------------------------------------------------------------

-- Where a day is: the corner of its square, and the middle.
function Scene.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - 2 * o.M) / 7
    local x, y = o.M + slot % 7 * col, o.first - px(34) + floor(slot / 7) * o.pitch
    return x, y, x + col / 2, y + o.pitch / 2
end

-- A clean line through the points, just as wide all along, in any tone: also light on dark.
function Scene.trace(bb, points, width, tone)
    local W, H, r = bb:getWidth(), bb:getHeight(), width / 2
    for i = 1, #points - 1 do
        local p, q = points[i], points[i + 1]
        local dx, dy = q[1] - p[1], q[2] - p[2]
        local long = dx * dx + dy * dy
        local left, right = min(p[1], q[1]) - r - 1, max(p[1], q[1]) + r + 1
        local reach = math.abs(dy) > 0.01 and (r + 1) * sqrt(long) / math.abs(dy)
        for sy = max(0, floor(min(p[2], q[2]) - r - 1)), min(H - 1, floor(max(p[2], q[2]) + r + 1)) do
            local line, a, b = row(bb, sy), left, right
            if reach then
                local mid = p[1] + (sy - p[2]) / dy * dx
                a, b = max(a, mid - reach), min(b, mid + reach)
            end
            for sx = max(0, floor(a)), min(W - 1, floor(b)) do
                local t = long > 0 and max(0, min(1, ((sx - p[1]) * dx + (sy - p[2]) * dy) / long)) or 0
                local cover = min(1, r - sqrt((sx - p[1] - dx * t) ^ 2 + (sy - p[2] - dy * t) ^ 2) + 0.5)
                if cover > 0 then line[sx] = floor((line[sx] + (tone - line[sx]) * cover) / 17 + 0.5) * 17 end
            end
        end
    end
end

-- Everything inside the points: one tone, or what tone(x, y) says there (nothing leaves it as it is).
function Scene.poly(bb, points, tone)
    local W, H, low, high = bb:getWidth(), bb:getHeight(), 1e9, -1e9
    for _i, p in ipairs(points) do low, high = min(low, p[2]), max(high, p[2]) end
    local flat = type(tone) == "number"
    for y = max(0, floor(low)), min(H - 1, floor(high)) do
        local at, line = {}, row(bb, y)
        for i = 1, #points do
            local p, q = points[i], points[i % #points + 1]
            if (p[2] <= y + 0.5) ~= (q[2] <= y + 0.5) then at[#at + 1] = p[1] + (y + 0.5 - p[2]) / (q[2] - p[2]) * (q[1] - p[1]) end
        end
        table.sort(at)
        for i = 1, #at - 1, 2 do
            for x = max(0, floor(at[i] + 0.5)), min(W - 1, floor(at[i + 1] + 0.5) - 1) do
                local v = tone
                if not flat then v = tone(x, y) end
                if v then line[x] = v end
            end
        end
    end
end

-- A moon by itself, `lit` of the way through its month: 0 is new, a half is full.
function Scene.luna(bb, mx, my, r, lit, bright, shade)
    local g = lean()
    for y = max(0, floor(my - r - 1)), min(bb:getHeight() - 1, floor(my + r + 1)) do
        local line, dy, gr = row(bb, y), (y - my) / r, g + (y % 64) * 64
        for x = max(0, floor(mx - r - 1)), min(bb:getWidth() - 1, floor(mx + r + 1)) do
            local dx = (x - mx) / r
            local a = max(0, min(1, (1 - sqrt(dx * dx + dy * dy)) * r + 0.5))
            if a > 0 then
                local edge = sqrt(max(0, 1 - dy * dy)) * math.cos(2 * pi * lit)
                local on_it, tone = max(0, min(1, (lit < 0.5 and dx - edge or -dx - edge) * r * 0.5 + 0.5)), bright
                for i = 1, #SEAS do
                    local m = SEAS[i]
                    local d = ((dx - m[1]) ^ 2 + (dy - m[2]) ^ 2) / m[3] ^ 2
                    if d < 1 then tone = tone - m[4] * 1.3 * (1 - d) end
                end
                tone = shade + (tone - shade) * on_it
                line[x] = max(0, min(15, floor((line[x] + (tone - line[x]) * a + (a < 1 and 8.5 or gr[x % 64])) / 17))) * 17
            end
        end
    end
end

-- Which trees grow in which month (northern half of the world).
local GROW = { "pine-snow", "pine-snow", "blossom", "blossom", "round", "round", "round", "round", "round", "bare", "bare", "pine-snow" }
function Scene.tree(kind, month)
    if kind == "habit" then return month > 2 and month < 12 and "pine" or "pine-snow" end
    if kind == "read" then return month > 2 and month < 5 and "blossom" or month > 4 and month < 10 and "round" or "bare" end
    return GROW[month]
end

-- Everything you grew in a month, standing on its hills. Used by the calendar and the sleeping screen.
function Scene.day(bb, o, day, x, w, week, only)
    local Store = require("tindle/store")
    local c, near = o.crests[week], o.weeks > 1 and (week - 1) / (o.weeks - 1) or 1
    local tone, today, size = floor(0x86 - 0x4E * near), Store.today(), o.size or 1
    local function top(at) return c[max(0, min(o.W - 1, floor(at)))] end
    local look = Looks().get(o.look)
    if not look.grows then o.clean = true end
    if o.clean and day ~= today then return end
    if day > today then
        for _, t in ipairs(only and {} or Store.list(day)) do
            if t.kind ~= "habit" then Scene.stand(bb, "flag", x + w * 0.64, top(x + w * 0.64) + px(4), px(50), tone, 250) return end
        end
        return
    end
    local grown, r = {}, Store.reading[day]
    local minutes = r and (r.seconds or 0) / 60 or 0
    if minutes >= 1 then grown[1] = { Scene.tree("read", o.month), 62 + min(26, minutes / 2) } end
    if o.clean then grown = {} end
    for _, t in ipairs(o.clean and {} or Store.list(day)) do
        if t.kind ~= "event" and #grown < 5 and Store.isDone(t.id, day) then grown[#grown + 1] = { Scene.tree(t.kind, o.month), t.kind == "habit" and 44 or 54 } end
    end
    local middle, last = x + w * (day == today and 0.92 or 0.64), nil
    local lamp = day == today and (o.hour == "night" or o.hour == "dusk")
    if lamp and look.grows then Scene.glow(bb, x + w * 0.58 + px(18) * size, top(x + w * 0.58) - px(30) * size, px(92) * size, 0.85) end
    for i, t in ipairs(grown) do
        local at = middle + (i % 2 == 0 and 1 or -1) * floor(i / 2) * px(27) * size
        last = { t[1], at, top(at) + px(5), px((t[2] - (i - 1) * 3) * size), tone, 250, i % 2 == 0 }
        Scene.stand(bb, unpack(last))
    end
    if day < today and not only then
        for i = 0, 5 do
            local at = x + (i + 0.5) * w / 6
            Scene.round(bb, at, top(at) + px(9) + i % 2 * px(5), px(5), px(5), px(3), 0xEE - 0x44 * near)
        end
    end
    if day == today then
        local at = x + w * 0.58
        look.today(bb, o, at, top(at), size, lamp)
    end
    return last
end

return Scene
