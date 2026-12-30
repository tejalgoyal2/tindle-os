-- Tear-off: the calendar pad from the kitchen wall. One sheet for one day, its number as big as it gets, and as
-- many sheets behind it as the year has left. The month is next to it; tap a day and the pad turns there.
local Blitbuffer = require("ffi/blitbuffer")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = require("tindle/page").px
local floor, max, min = math.floor, math.max, math.min

local Pad = { title = "Tear-off", paper = true, whole = true, names = false }
local X, Y, W, H = px(48), px(122), px(520), px(700)
local LEFT, TOP, ROW = px(630), px(296), px(84)

function Pad.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end
function Pad.view(o) o.H, o.first, o.pitch = Y + H + px(46), TOP, ROW end
function Pad.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - o.M + px(12) - LEFT) / 7
    local x, y = LEFT + slot % 7 * col, TOP + floor(slot / 7) * ROW
    return x, y, x + col / 2, y + ROW / 2, col, ROW
end

function Pad.paint(bb, o)
    if o.lead then return end
    -- The edge a sheet was torn from.
    local y, roll, points = floor(o.H) - px(30), Scene.dice(o.year), {}
    for x = 0, o.W + px(20), px(14) do points[#points + 1] = { x, y + (roll() - 0.5) * px(9) } end
    Scene.trace(bb, points, px(3.5), 0x55)
    for x = px(24), o.W, px(38) do Scene.round(bb, x, y - px(22), px(9), px(9), px(5), 0xBB) end
end

local function stamp(y, m, d) return os.time{ year = y, month = m, day = d, hour = 12 } end

function Pad.page(p, o)
    local bb = p.bb
    local y, m, d = Store.parse(p.picked)
    local left = Store.between(p.picked, ("%04d-12-31"):format(y))
    -- What's left of the year, as the sheets behind this one.
    local sheets = min(9, math.ceil(left / 40))
    for i = sheets, 1, -1 do
        local e = i * px(5)
        Scene.poly(bb, { { X + e, Y + px(40) }, { X + W + e, Y + px(40) }, { X + W + e, Y + H + e }, { X + e, Y + H + e } }, 255)
        Scene.stroke(bb, { { X + W + e, Y + px(50) }, { X + W + e, Y + H + e }, { X + e, Y + H + e } }, px(2.5), 0x77, i, px(0.8))
    end
    -- This one, its corner coming up.
    local fold = px(74)
    local sheet = { { X, Y + px(30) }, { X + W, Y + px(30) }, { X + W, Y + H - fold }, { X + W - fold, Y + H }, { X, Y + H } }
    Scene.poly(bb, sheet, 255)
    sheet[#sheet + 1] = sheet[1]
    Scene.stroke(bb, sheet, px(5), 0x22, 3, px(1.2))
    local curl = { { X + W - fold, Y + H }, { X + W - fold + px(5), Y + H - fold + px(8) }, { X + W, Y + H - fold } }
    Scene.poly(bb, curl, 0xDD)
    Scene.stroke(bb, { curl[1], curl[2], curl[3] }, px(4), 0x22, 5, px(1))
    -- The strip that holds it all.
    Scene.round(bb, X - px(8), Y, W + px(16), px(58), px(12), 0x44)
    for i = 0, 1 do
        local cx = X + W * (0.28 + 0.44 * i)
        Scene.round(bb, cx - px(11), Y + px(18), px(22), px(22), px(11), 255)
    end
    local mid = X + W / 2
    p:text(os.date("%A", stamp(y, m, d)), mid, Y + px(150), 56, { face = "display", align = "center" })
    local size, num = 430, tostring(d)
    while p:text(num, 0, 0, size, { face = "display", measure = true }) > W - px(60) do size = size - 10 end
    p:text(num, mid, Y + px(480), size, { face = "display", align = "center" })
    p:text(os.date("%B %Y", stamp(y, m, d)), mid, Y + px(570), 44, { align = "center" })
    local r = Store.reading[p.picked]
    local minutes = r and floor((r.seconds or 0) / 60 + 0.5) or 0
    local under = minutes > 0 and _("You read for") .. " " .. (minutes < 60 and minutes .. " " .. _("minutes") or floor(minutes / 60) .. " h " .. minutes % 60 .. " min")
        or left == 0 and _("The last sheet of the year") or left == 1 and _("One more sheet this year") or left .. " " .. _("sheets left this year")
    p:text(under, X + px(30), Y + H - px(30), 30, { color = p.GREY, width = W - fold - px(40) })
    -- The month.
    local col = (o.W - o.M + px(12) - LEFT) / 7
    for i = 1, 7 do p:text(os.date("%a", stamp(2023, 1, i)):sub(1, 1), LEFT + (i - 0.5) * col, TOP - px(18), 28, { align = "center", color = p.GREY }) end
    for day = 1, o.days do
        local key = ("%04d-%02d-%02d"):format(o.year, o.month, day)
        local x, top, cx, cy, w, h = Pad.cell(o, day)
        if key == p.today then p:rect(cx - px(31), cy - px(31), px(62), px(62), p.INK, 31)
        elseif key == p.picked then p:frame(cx - px(31), cy - px(31), px(62), px(62), 4, 31, p.INK) end
        p:text(tostring(day), cx, cy + px(13), 36, { face = "display", align = "center", color = key == p.today and p.WHITE or key < p.today and p.GREY or p.INK })
        p:hit(x, top, w, h, "day", key)
    end
end

function Pad.sky(p, o)
    local name = os.date("%B", stamp(o.year, o.month, 1))
    local w = p:text(name, LEFT + px(20), px(196), 58, { face = "display" })
    p:hit(LEFT, px(130), w + px(20), px(100), "month")
    p:grid(LEFT + px(20) + w + px(46), px(176))
    p:arrows(o.W - o.M - px(14), px(176))
end

return Pad
