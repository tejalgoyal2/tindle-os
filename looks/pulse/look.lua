-- Pulse: the month as something measured. Every week is a run of lines, and they rise where you read.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px = require("tindle/page").px
local floor, max, min, sin, exp = math.floor, math.max, math.min, math.sin, math.exp

local Pulse = { title = "Pulse", paper = true, cell = Scene.cell }
local LINES = 6

function Pulse.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

-- How high a day rises, 0 to 1: the minutes you read, and a little for what you ticked off.
local function high(year, month, d)
    local day = string.format("%04d-%02d-%02d", year, month, d)
    local r = Store.reading[day]
    local min_read, ticked = r and (r.seconds or 0) / 60 or 0, (Store.score(day))
    return min(1, (min_read / 75) ^ 0.6 + min(0.3, ticked * 0.08))
end
function Pulse.key(o)
    if not o.lead then return "" end
    local all = {}
    for d = 1, o.upto + 1 do all[d] = string.format("%x", floor(high(o.year, o.month, d) * 15)) end
    return table.concat(all)
end

-- One ridge from left to right. Whatever is behind it disappears behind it.
local function ridge(bb, W, base, at, wide, tone, seed, back)
    local roll = Scene.dice(seed)
    local a, b, c, d = roll() * 6, roll() * 6, roll() * 6, roll() * 6
    local k, points = W / 1272, {}
    local step = px(4)
    for x = 0, W + step, step do
        local rise = 0
        for i = 1, #at do
            local e = (x - at[i][1]) / at[i][3]
            if e > -3 and e < 3 then rise = rise + at[i][2] * exp(-e * e) end
        end
        local wave = sin(x * 0.021 / k + a) * 0.4 + sin(x * 0.057 / k + b) * 0.3 + sin(x * 0.13 / k + c) * 0.2 + sin(x * 0.29 / k + d) * 0.1
        points[#points + 1] = { x, base - rise * (1 + wave * 0.45) - math.abs(wave) * (px(5) + rise * 0.12) }
    end
    local under = {}
    for i, q in ipairs(points) do under[i] = q end
    under[#under + 1] = { W + step, base + px(16) }; under[#under + 1] = { 0, base + px(16) }
    Scene.poly(bb, under, back)
    Scene.trace(bb, points, wide, tone)
end

function Pulse.paint(bb, o)
    local W, H = o.W, o.H
    if not o.lead then
        for i = 0, 5 do
            local at, roll = {}, Scene.dice(i + 3)
            for j = 1, 4 do at[j] = { W * (0.5 + j * 0.115), px(12 + roll() * 34) * (0.45 + i * 0.11), px(34 + roll() * 30) } end
            ridge(bb, W, H - px(66) + i * px(11), at, px(3), 0xAA - i * 0x1A, i + 7, 255)
        end
        return
    end
    local col, seed = (W - 2 * o.M) / 7, o.year * 12 + o.month
    for w = 0, o.weeks - 1 do
        local top = o.first - px(34) + w * o.pitch
        for i = 0, LINES - 1 do
            local at, roll = {}, Scene.dice(seed + w * 31 + i)
            for c = 0, 6 do
                local d = w * 7 + c - o.lead + 1
                if d >= 1 and d <= min(o.days, o.upto + (o.now and 1 or 0)) then
                    local h = 0.24 + Scene.dice(d * 7 + seed)() * 0.2 + high(o.year, o.month, d) * 0.7
                    at[#at + 1] = { o.M + (c + 0.5) * col + (roll() - 0.5) * col * 0.35, h * px(88) * (0.45 + i / LINES * 0.6) * (0.75 + roll() * 0.4), col * (0.13 + roll() * 0.13) }
                end
            end
            ridge(bb, W, top + px(52) + i * (o.pitch - px(74)) / LINES * 0.8, at, px(3), 0xBB - i * 0x18, seed + w * 17 + i * 5, 255)
        end
    end
end

function Pulse.day(page, o, d, now, picked)
    local _x, y, cx = Scene.cell(o, d)
    local base = y + o.pitch - px(5)
    if now then Scene.round(page.bb, cx - px(31), base - px(32), px(62), px(43), px(21), 0x11)
    elseif picked then Scene.round(page.bb, cx - px(31), base - px(32), px(62), px(43), px(21), 255); Scene.round(page.bb, cx - px(31), base - px(32), px(62), px(43), px(21), 0x33, px(3))
    else
        local w = page:text(tostring(d), 0, 0, 32, { measure = true })
        Scene.round(page.bb, cx - w / 2 - px(7), base - px(28), w + px(14), px(35), px(10), 255)
    end
    page:text(tostring(d), cx, base, 32, { align = "center", bold = now, color = now and page.WHITE or d <= o.upto and Blitbuffer.Color8(0x77) or page.INK })
end

-- Asleep: a country of days seen from the air. Every range is a week, and it gets lighter further away.
function Pulse.asleep(p, now)
    local W, H, bb = p.W, p.H, p.bb
    local lead = os.date("*t", os.time{ year = now.year, month = now.month, day = 1, hour = 12 }).wday - 1
    local days = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local weeks, n = math.ceil((lead + days) / 7), 9
    bb:fill(Blitbuffer.Color8(0x33))
    local all = weeks * n
    for i = 0, all - 1 do
        local w, roll, at = floor(i / n), Scene.dice(now.year * 400 + now.month * 31 + i), {}
        for c = 0, 6 do
            local d = w * 7 + c - lead + 1
            if d >= 1 and d <= days then
                local h = 0.35 + Scene.dice(d * 11 + now.month)() * 0.35 + 0.6 * high(now.year, now.month, d)
                at[#at + 1] = { W * ((c + 0.5) / 7 + (roll() - 0.5) * 0.05), h * px(210) * (0.3 + (i % n) / n * 0.7) * (0.8 + roll() * 0.3), W * (0.03 + roll() * 0.03) }
            end
        end
        local t = i / all
        ridge(bb, W, H * 0.33 + i * H * 0.7 / all, at, px(3 + 2 * t), 0x77 + floor(t * 8) * 17, now.month * 40 + i, 0x33)
    end
    p:text(os.date("%B"), px(72), px(220), 140, { face = "display", color = p.WHITE })
    p:text(os.date("%Y"), px(78), px(290), 48, { face = "display", color = Blitbuffer.Color8(0xBB) })
end

return Pulse
