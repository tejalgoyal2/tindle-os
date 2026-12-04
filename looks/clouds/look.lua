-- Above the clouds: every week is a bank of them, white on top, and a balloon hangs over today.
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local max, min, sqrt = math.max, math.min, math.sqrt

local Clouds = { title = "Clouds" }

-- The outline of a lot of round heaps next to each other.
local function bank(W, base, roll, k, big)
    local c = Scene.line(W)
    for x = 0, W - 1 do c[x] = base + 12 * k end
    local x = -60 * k
    while x < W + 80 * k do
        local r = (34 + roll() * 70) * k * big
        local flat = 0.42 + roll() * 0.16
        for i = max(0, math.floor(x - r)), min(W - 1, math.floor(x + r)) do
            local y = base + 12 * k - sqrt(max(0, r * r - (i - x) ^ 2)) * flat
            if y < c[i] then c[i] = y end
        end
        x = x + r * (0.7 + roll() * 0.55)
    end
    return c
end

function Clouds.shape(o, roll, k)
    local tall, weeks = o.tall or 1, {}
    local far = { Scene.peaks(o.W, o.first - 10 * k * tall, 210 * k * tall, roll, 4), bank(o.W, o.first - 14 * k * tall, roll, k, 0.8) }
    for i = 1, o.weeks do weeks[i] = bank(o.W, o.first + (i - 1) * o.pitch + 6 * k, roll, k, o.lead and 1 or 0.7) end
    return far, weeks
end

-- Lit from above: bright along the edge, and darker the deeper you look.
function Clouds.hill(h, near, o, k, light)
    local dark = o.hour == "night" or o.hour == "dusk"
    h[2] = dark and 236 or 255
    h[3] = (dark and 120 or 178) + (light[3] - 0x56) - 16 * near
    h[4] = 1 / (52 * k)
    h.rim = 1.6 * k
end

function Clouds.today(bb, o, x, y, size) Scene.stand(bb, "@clouds/balloon", x, y - px(o.lead and 4 or 14), px(o.lead and 104 or 78) * size, 0x22, 235) end

return Clouds
