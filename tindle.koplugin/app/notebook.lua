-- The month as a page out of a notebook: dots, pencil lines that wander, a cross through each day
-- that's gone and a ring around today.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local px = require("tindle/page").px

local Notebook = { title = "Notebook", paper = true, grows = true }

-- On the other pages: two hills, drawn in pencil.
function Notebook.shape(o, roll, k)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.crest(o.W, o.first + (i - 1) * o.pitch, roll, { { 900 * k, 20 * k }, { 330 * k, 8 * k } }) end
    return {}, weeks
end

function Notebook.paint(bb, o, weeks)
    local W, M, H = o.W, o.M, o.H
    local dot = Blitbuffer.Color8(0xCC)
    for y = px(30), H - px(20), px(41) do for x = px(24), W - px(10), px(41) do bb:paintRect(x, y, px(3), px(3), dot) end end
    if not o.lead then
        for i, line in ipairs(weeks) do
            local points = {}
            for x = 0, 16 do points[x + 1] = { x * (W - 1) / 16, line[math.floor(x * (W - 1) / 16)] } end
            Scene.stroke(bb, points, px(i == 1 and 3 or 5), i == 1 and 0x99 or 0x55, o.year + i, px(2))
        end
        return
    end
    local col, seed = (W - 2 * M) / 7, o.year * 12 + o.month
    local top = o.first - px(34)
    for w = 0, o.weeks do
        local y, points = top + w * o.pitch, {}
        for i = 0, 9 do points[i + 1] = { M - px(14) + i * (W - 2 * M + px(28)) / 9, y + math.sin(i * 2.1 + w + seed) * px(2) } end
        Scene.stroke(bb, points, px(w % o.weeks == 0 and 5 or 3), 0x55, seed + w, px(2))
    end
    for c = 0, 7 do
        local x = M + c * col
        Scene.stroke(bb, { { x + px(2), top - px(6) }, { x - px(2), top + o.weeks * o.pitch / 2 }, { x + px(1), top + o.weeks * o.pitch + px(6) } }, px(c % 7 == 0 and 5 or 3), 0x66, seed + 20 + c, px(2))
    end
    -- The squares nobody lives in get a drawing.
    local doodles = { "d-cat", "d-plant", "d-mug", "d-star", "d-plane", "d-leaf" }
    local n, size = 0, math.min(o.pitch - px(24), px(112))
    for slot = 0, o.weeks * 7 - 1 do
        if (slot < o.lead or slot >= o.lead + o.days) and (slot + seed) % 2 == 0 then
            n = n + 1
            Scene.stand(bb, doodles[(n + seed) % #doodles + 1], M + (slot % 7 + 0.5) * col, top + math.floor(slot / 7) * o.pitch + o.pitch - px(10), size, 0x55, 255)
        end
    end
    for d = 1, math.min(o.days, o.upto) do
        local _x, _y, cx, cy = Notebook.cell(o, d)
        local r = math.min(o.pitch, col) * 0.3
        Scene.stroke(bb, { { cx - r, cy - r * 0.9 }, { cx + r, cy + r } }, px(5), 0x99, d, px(3))
        Scene.stroke(bb, { { cx + r * 0.9, cy - r }, { cx - r, cy + r * 0.9 } }, px(5), 0x99, d + 40, px(3))
    end
end

-- Where a day is: its corner, and its middle.
function Notebook.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - 2 * o.M) / 7
    local x, y = o.M + slot % 7 * col, o.first - px(34) + math.floor(slot / 7) * o.pitch
    return x, y, x + col / 2, y + o.pitch / 2
end

function Notebook.day(page, o, d, now, picked)
    local _x, _y, cx, cy = Notebook.cell(o, d)
    if now or picked then
        local r, ring = math.min(o.pitch * 0.42, px(56)), {}
        for i = 0, 26 do
            local a = i / 12.5 * math.pi * (now and 1 or 0.96) - 1.9
            ring[i + 1] = { cx + math.cos(a) * (r * 1.12 + i * 0.12), cy + math.sin(a) * (r - i * 0.1) }
        end
        Scene.stroke(page.bb, ring, px(now and 7 or 4), now and 0x11 or 0x77, d, px(1.5))
    end
    page:text(tostring(d), cx, cy + px(15), 42, { face = "display", align = "center", color = d <= o.upto and page.GREY or page.INK })
end

return Notebook
