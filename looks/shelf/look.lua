-- Shelf: a bookcase with a shelf for every week. Every day is a book, as thick as the time you read.
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px = require("tindle/page").px
local floor, max, min = math.floor, math.max, math.min

local Shelf = { title = "Shelf", paper = true, cell = Scene.cell }

function Shelf.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end

local function board(bb, x0, x1, y, seed)
    Scene.poly(bb, { { x0, y }, { x1, y }, { x1, y + px(11) }, { x0, y + px(11) } }, 0xEE)
    Scene.stroke(bb, { { x0, y }, { (x0 + x1) / 2, y + px(1) }, { x1, y } }, px(4), 0x33, seed, px(1.2))
    Scene.stroke(bb, { { x0, y + px(11) }, { (x0 + x1) / 2, y + px(12) }, { x1, y + px(11) } }, px(3), 0x33, seed + 9, px(1.2))
end
local TONES = { 255, 0xDD, 0xAA, 0x66, 0x44 }
-- A book standing at x (its middle) with its foot on y. Gives back the tone for what's written on it.
local function book(bb, x, y, w, h, tone, seed, line)
    local lean = (seed % 3 - 1) * px(1.5)
    local shape = { { x - w / 2, y }, { x - w / 2 + lean, y - h }, { x + w / 2 + lean, y - h + px(1) }, { x + w / 2, y } }
    Scene.poly(bb, shape, tone)
    Scene.stroke(bb, shape, px(4), line or 0x22, seed, px(1.2))
    local mark = tone > 0x99 and 0x77 or 0xDD
    if seed % 2 == 0 then
        Scene.trace(bb, { { x - w / 2 + px(7) + lean, y - h + px(11) }, { x + w / 2 - px(7) + lean, y - h + px(11) } }, px(2.5), mark)
    end
    if seed % 5 < 3 then Scene.trace(bb, { { x - w / 2 + px(7), y - px(9) }, { x + w / 2 - px(7), y - px(9) } }, px(2.5), mark) end
end

function Shelf.paint(bb, o)
    if not o.lead then -- a short shelf under a page's name, its books pushed to the right
        local y, roll, x = floor(o.H) - px(24), Scene.dice(o.year + 3), o.W - px(40)
        board(bb, -px(8), o.W + px(8), y, o.year)
        for i = 1, 9 do
            local w, h = px(16 + roll() * 22), px(38 + roll() * 26)
            x = x - w - (i % 4 == 0 and px(30) or 0)
            book(bb, x + w / 2, y, w, h, TONES[floor(roll() * #TONES) + 1], i * 7 + o.year)
        end
        return
    end
    local seed, col = o.year * 12 + o.month, (o.W - 2 * o.M) / 7
    local things, n = { "d-cat", "d-plant", "d-mug", "d-globe", "d-clock", "d-lamp" }, seed
    for w = 1, o.weeks do
        local y = o.first - px(34) + w * o.pitch - px(14)
        board(bb, o.M - px(18), o.W - o.M + px(18), y, seed + w)
        for c = 0, 6 do
            local slot = (w - 1) * 7 + c
            if (slot < o.lead or slot >= o.lead + o.days) and (slot + seed) % 2 == 0 then
                n = n + 1
                Scene.rest(bb, things[n % #things + 1], o.M + (c + 0.5) * col, y + px(2), min(o.pitch - px(22), px(84)), 0x44, 255)
            end
        end
    end
end

function Shelf.day(page, o, d, now, picked)
    local _x, y, cx = Scene.cell(o, d)
    local foot = y + o.pitch - px(15)
    local r = Store.reading[("%04d-%02d-%02d"):format(o.year, o.month, d)]
    local minutes = r and (r.seconds or 0) / 60 or 0
    local seed = o.year * 372 + o.month * 31 + d
    local roll = Scene.dice(seed)
    roll()
    if d > o.upto and not now then -- not written yet
        page:text(tostring(d), cx, foot - px(24), 36, { face = "display", align = "center" })
        if picked then page:rect(cx - px(22), foot - px(14), px(44), px(5), page.INK, 2) end
        return
    end
    local col = (o.W - 2 * o.M) / 7
    local w = minutes >= 1 and min(col - px(12), px(60) + px(88) * min(1, minutes / 180) ^ 0.7) or px(52)
    local h = o.pitch * (0.62 + roll() * 0.14)
    if now then w, h = max(w, px(74)), o.pitch * 0.8 end
    local tone = now and 0x11 or minutes >= 1 and TONES[2 + seed % 4] or 255
    book(page.bb, cx, foot, w, h, tone, seed, (now or minutes >= 1) and 0x22 or 0x88)
    if now then -- the ribbon says where you are
        local x = cx + w / 2 - px(20)
        Scene.poly(page.bb, { { x, foot - h - px(10) }, { x + px(11), foot - h - px(10) }, { x + px(11), foot - h + px(26) }, { x + px(5.5), foot - h + px(19) }, { x, foot - h + px(26) } }, 0xBB)
    end
    page:text(tostring(d), cx, foot - h / 2 + px(13), now and 42 or 36, { face = "display", align = "center", color = tone < 0x99 and page.WHITE or minutes < 1 and page.GREY or page.INK })
    if picked and not now then page:rect(cx - w / 2, foot + px(3), w, px(6), page.INK, 2) end
end

return Shelf
