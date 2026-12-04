-- A row of waves for every week: sharp on top, hollow between, with foam along the edge.
local Scene = require("tindle/scene")
local px = require("tindle/page").px
local floor, sin, pi = math.floor, math.sin, math.pi

local Sea = { title = "Sea" }

local function swell(W, base, roll, k, w)
    local c = Scene.line(W)
    local long, at, high, b = (250 + roll() * 90) * w, roll() * pi, (20 + roll() * 8) * k, roll() * 6
    for x = 0, W - 1 do c[x] = base + math.abs(sin(x * pi / long + at)) * high + sin(x / (170 * w) + b) * 5 * k - high * 0.6 end
    return c
end

function Sea.shape(o, roll, k)
    local weeks = {}
    local far = { Scene.peaks(o.W, o.first + 6 * k, 90 * k * (o.tall or 1), roll, 4), Scene.crest(o.W, o.first - 26 * k, roll, { { 900 * o.W / 1264, 1.5 * k } }) }
    for i = 1, o.weeks do weeks[i] = swell(o.W, o.first + (i - 1) * o.pitch, roll, k, o.W / 1264) end
    return far, weeks
end

function Sea.hill(h, near, _o, k) h.foam = (3 + 4 * near) * k end

function Sea.today(bb, _o, x, y, size) Scene.stand(bb, "@sea/boat", x, y + px(14), px(84) * size, 0x22, 250) end

return Sea
