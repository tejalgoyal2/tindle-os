-- Snacks: a vending machine with a month in it. One comes out every day; today's is lying in the tray.
local Scene = require("tindle/scene")
local _ = require("gettext")
local px = require("tindle/page").px
local floor, sin, cos, pi = math.floor, math.sin, math.cos, math.pi

local Snacks = { title = "Snacks", paper = true, names = false }
local ALL = { "egg", "milk", "peanut", "burger", "drink", "pizza-slice", "salad", "bowl", "apple", "banana", "cake", "cake-slice", "candy", "carrot", "cherry", "citrus", "cookie", "croissant", "cup-soda",
    "drumstick", "grape", "ham", "ice-cream-cone", "lollipop", "sandwich", "soup", "toast", "popcorn", "coffee", "fish", "wheat", "cloche" }
Snacks.ALL = ALL
local TOP, TRAY = px(236), px(150)

function Snacks.view(o)
    o.pitch = px(o.weeks > 5 and 112 or o.weeks < 5 and 142 or 126)
    o.first = TOP + px(20)
    o.H = o.first + o.weeks * o.pitch + px(16) + TRAY + px(34)
end
function Snacks.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + i * o.pitch - px(34) end end
    return {}, weeks
end
function Snacks.cell(o, d)
    local slot, col = o.lead + d - 1, (o.W - 2 * o.M - px(36)) / 7
    local x, y = o.M + px(18) + slot % 7 * col, o.first + floor(slot / 7) * o.pitch
    return x, y, x + col / 2, y + o.pitch / 2, col, o.pitch
end
local function stock(o)
    local roll, list = Scene.dice(o.year * 12 + o.month + 5), { unpack(ALL) }
    for i = #list, 2, -1 do local j = floor(roll() * i) + 1; list[i], list[j] = list[j], list[i] end
    return list
end
local function box(bb, x, y, w, h, tone) Scene.poly(bb, { { x, y }, { x + w, y }, { x + w, y + h }, { x, y + h } }, tone) end

-- The wire that pushes them out, seen from the front.
local function coil(bb, cx, foot, w, tone)
    local wire, r = {}, px(13)
    for i = 0, 44 do
        local t = i / 44
        wire[#wire + 1] = { cx - w / 2 + r + (w - 2 * r) * t + cos(t * 8 * pi) * r * 0.55, foot - r - px(2) + sin(t * 8 * pi) * r }
    end
    Scene.trace(bb, wire, px(2.6), tone)
end

function Snacks.paint(bb, o)
    if not o.lead then
        local x = o.W - px(20)
        for i = 1, 5 do
            x = x - px(66)
            Scene.stand(bb, "@snacks/" .. ALL[(o.year * 3 + i * 7) % #ALL + 1], x, floor(o.H) - px(22), px(58), 0x22, i % 2 == 0 and 0xDD or 255)
        end
        Scene.stroke(bb, { { -px(8), floor(o.H) - px(18) }, { o.W / 2, floor(o.H) - px(17) }, { o.W + px(8), floor(o.H) - px(18) } }, px(4), 0x33, o.year, px(1.2))
        return
    end
    local x, w, bottom = o.M - px(16), o.W - 2 * o.M + px(32), floor(o.H) - px(26)
    local glass, col = o.first + o.weeks * o.pitch + px(6), (o.W - 2 * o.M - px(36)) / 7
    -- The machine: its feet, its body, and the window.
    for _i, f in ipairs{ x + px(60), x + w - px(130) } do box(bb, f, bottom, px(70), px(16), 0x22) end
    Scene.round(bb, x, TOP - px(8), w, bottom - TOP + px(8), px(26), 0xCC)
    Scene.round(bb, x, TOP - px(8), w, bottom - TOP + px(8), px(26), 0x22, px(6))
    Scene.round(bb, x + px(18), TOP + px(8), w - px(36), glass - TOP - px(8), px(12), 255)
    Scene.round(bb, x + px(18), TOP + px(8), w - px(36), glass - TOP - px(8), px(12), 0x22, px(4))
    local list = stock(o)
    for i = 1, o.weeks do
        local y = o.first + i * o.pitch - px(34)
        box(bb, x + px(20), y, w - px(40), px(28), 0xEE)
        Scene.trace(bb, { { x + px(20), y }, { x + w - px(20), y } }, px(3.4), 0x22)
        Scene.trace(bb, { { x + px(20), y + px(28) }, { x + w - px(20), y + px(28) } }, px(2), 0x99)
    end
    for d = 1, o.days do
        local _x, y, cx = Snacks.cell(o, d)
        local foot = y + o.pitch - px(36)
        local empty = d <= o.upto or o.now and d == o.upto + 1
        coil(bb, cx, foot, col - px(44), empty and 0x88 or 0xBB)
        if not empty then Scene.rest(bb, "@snacks/" .. list[d], cx, foot + px(1), o.pitch - px(46), 0x11, d % 3 == 0 and 0xDD or 255) end
    end
    -- Below the window: where it drops, and the buttons.
    local ty, tw = glass + px(18), w * 0.6
    Scene.round(bb, x + px(30), ty, tw, TRAY - px(24), px(14), 0x22)
    Scene.round(bb, x + px(44), ty + px(12), tw - px(28), TRAY - px(48), px(8), 0x44)
    local bx = x + px(30) + tw + px(40)
    Scene.round(bb, bx, ty, px(196), TRAY - px(24), px(12), 0x22)
    for i = 0, 5 do Scene.round(bb, x + w - px(118) + i % 3 * px(29), ty + px(8) + floor(i / 3) * px(30), px(21), px(21), px(5), 0x55) end
    Scene.round(bb, x + w - px(92), ty + px(84), px(36), px(9), px(4), 0x22)
    if o.now then
        local s = Scene.stand(bb, "@snacks/" .. list[o.upto + 1], x + px(30) + tw * 0.5, ty + TRAY - px(34), TRAY - px(48), 255, 0x22)
        if s == 0 then return end
        for i = -1, 1, 2 do Scene.trace(bb, { { x + px(30) + tw * 0.5 + i * px(84), ty + px(40) }, { x + px(30) + tw * 0.5 + i * px(104), ty + px(28) } }, px(4), 0xBB)
            Scene.trace(bb, { { x + px(30) + tw * 0.5 + i * px(88), ty + px(66) }, { x + px(30) + tw * 0.5 + i * px(112), ty + px(66) } }, px(4), 0xBB) end
    end
end

function Snacks.day(p, o, d, now, picked)
    local _x, y, cx = Snacks.cell(o, d)
    local base = y + o.pitch - px(11)
    if now then p:rect(cx - px(30), base - px(23), px(60), px(27), p.INK, 6)
    elseif picked then p:frame(cx - px(32), base - px(24), px(64), px(29), 4, 6, p.INK) end
    p:text(tostring(d), cx, base, 27, { bold = true, align = "center", color = now and p.WHITE or d <= o.upto and p.GREY or p.INK })
end

function Snacks.sky(p, o)
    local W, M = p.W, p.M
    p:text(os.date("%A ") .. tonumber(os.date("%d")), M, px(66), 36)
    local w = p:text(os.date("%b %Y", os.time{ year = o.year, month = o.month, day = 1, hour = 12 }):upper(), M - px(4), px(186), 104, { face = "display" })
    p:hit(0, px(100), M + w, px(110), "month")
    p:grid(M + w + px(50), px(152))
    p:arrows(W - M - px(20), px(152))
    -- What the little screen next to the tray says.
    local x, ty, left = M - px(16), o.first + o.weeks * o.pitch + px(24), o.days - o.upto - 1
    local bx = x + px(30) + (W - 2 * M + px(32)) * 0.6 + px(40)
    p:text(o.now and tostring(o.upto + 1) or o.upto > 0 and "0" or tostring(o.days), bx + px(98), ty + px(66), 60, { face = "display", align = "center", color = p.WHITE })
    p:text(o.now and (left == 0 and _("last one") or left .. " " .. _("left")) or o.upto > 0 and _("sold out") or _("coming"), bx + px(98), ty + px(106), 27, { align = "center", color = p.WHITE })
end

return Snacks
