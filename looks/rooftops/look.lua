-- A street for every week and a house for every day. After dark the windows are lit, and a cat
-- sits on the roof of today.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local Rooftops = { title = "Rooftops" }

-- One roof from `a` to `b`: flat, pointed, sloping or broken.
local function roof(c, W, a, b, base, roll, k)
    local kind, h, rise = floor(roll() * 5), roll() * 16 * k, (24 + roll() * 16) * k
    for x = max(0, floor(a)), min(W, floor(b)) - 1 do
        local t = (x - a) / (b - a)
        local y = base - h
        if kind == 0 then y = y - ((t < 0.05 or t > 0.95) and 9 * k or 0)
        elseif kind == 1 then y = y - rise * (1 - abs(2 * t - 1))
        elseif kind == 2 then y = y - rise * 0.8 * min(1, t / 0.16, (1 - t) / 0.16)
        elseif kind == 3 then y = y - rise * 0.7 * (1 - t)
        else y = y - rise * 0.9 * min(1, (1 - abs(2 * t - 1)) * 1.6) end
        if b - x < 3 * k then y = y + 9 * k end -- where one house ends and the next begins
        c[x] = y
    end
end

local function skyline(W, base, tall, roll, k)
    local c, x = Scene.line(W), 0
    while x < W do
        local w, h = (34 + roll() * 62) * k, tall * (0.25 + roll() * 0.75)
        local spire = roll() < 0.22
        for i = floor(x), min(W, floor(x + w)) - 1 do
            local t = (i - x) / w
            c[i] = base - h - (spire and max(0, 1 - abs(2 * t - 1) * 2.6) * 46 * k or 0)
        end
        x = floor(x + w)
    end
    return c
end

local function columns(o)
    local M = o.lead and o.M or 0
    local n = o.lead and 7 or 9
    return M, (o.W - 2 * M) / n, n
end

function Rooftops.shape(o, roll, k)
    local tall, weeks = o.tall or 1, {}
    local far = { skyline(o.W, o.first + 4 * k, 150 * k * tall, roll, k), skyline(o.W, o.first + 14 * k, 84 * k * tall, roll, k) }
    local M, col, n = columns(o)
    for i = 1, o.weeks do
        local c, base = Scene.line(o.W), o.first + (i - 1) * o.pitch + 8 * k
        for d = -1, n do roof(c, o.W, M + d * col, M + (d + 1) * col, base, roll, k) end
        weeks[i] = c
    end
    return far, weeks
end

function Rooftops.hill(h, near, o, k)
    h[2] = h[2] - 14
    h[4] = 1 / ((60 + 10 * near) * k)
end

-- A chimney on most roofs, and two windows in every house at the side the number isn't.
function Rooftops.after(bb, o, _far, weeks, k)
    local dark = o.hour == "night" or o.hour == "dusk"
    local M, col, n = columns(o)
    local roll = Scene.dice(o.year * 77 + o.month)
    local small = o.lead and 1 or 0.72
    for i = 1, #weeks do
        local y = o.first + (i - 1) * o.pitch + (o.lead and 34 or 26) * k
        local near = #weeks > 1 and (i - 1) / (#weeks - 1) or 1
        for d = -1, n do
            local at, pot = M + (d + 0.6 + roll() * 0.24) * col, roll()
            if pot < 0.7 and at > 0 and at < o.W - 20 * k then
                local top, tone = weeks[i][floor(at)], (dark and 0x99 or 0x88) - 0x33 * near
                Scene.round(bb, at - 7 * k, top - 24 * k * small, 14 * k, 27 * k * small, k, tone)
                Scene.round(bb, at - 9 * k, top - 28 * k * small, 18 * k, 6 * k, k, tone - 0x11)
            end
            for s = 0, 1 do
                local on = roll()
                local x, w, h = M + (d + 0.56 + s * 0.2) * col, 17 * k * small, 24 * k * small
                if x > 0 and x + w < o.W and y + h < o.H - 24 * k then
                    if dark then
                        Scene.round(bb, x - 2 * k, y - 2 * k, w + 4 * k, h + 4 * k, 3 * k, 0x33)
                        if on < 0.66 then Scene.round(bb, x, y, w, h, 2 * k, 255) end
                    else
                        Scene.round(bb, x, y, w, h, 2 * k, 0x99)
                        bb:paintRect(floor(x + w / 2 - k), floor(y + 2 * k), max(1, floor(2 * k)), floor(h - 4 * k), Blitbuffer.Color8(0xDD))
                    end
                end
            end
        end
    end
end

function Rooftops.today(bb, o, x, y, size) Scene.stand(bb, "@rooftops/cat", x - px(12), y + px(3), px(o.lead and 62 or 54) * size, 0x11, 250) end

return Rooftops
