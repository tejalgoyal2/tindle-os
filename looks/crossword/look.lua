-- Crossword: a letter goes in for every day that passes. There's one sentence for each month, exactly as long as
-- the month, and you can only read all of it on the last day.
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = require("tindle/page").px
local floor = math.floor

local Cross = { title = "Crossword", paper = true, names = false }
local S, TOP = px(112), px(106)
local SAYS = {
    "NEW YEAR SAME ME BUT WITH SO MANY BOOKS",
    "RAIN OUTSIDE TEA AND A BOOK INSIDE",
    "MARCH COMES IN WITH WIND AND CHAPTERS",
    "A BENCH A BOOK AND NOWHERE TO BE TODAY",
    "READ OUTSIDE UNTIL THE LAST OF THE SUN",
    "SAND BETWEEN THE PAGES IS A GOOD SIGN",
    "TAKE A BOOK OUT AND LOSE THE AFTERNOON",
    "TOO HOT TO DO MUCH MORE THAN TURN PAGES",
    "SHARP PENCILS AND A FRESH FIRST PAGE",
    "THE LEAVES TURN AND SO DO ALL THE PAGES",
    "LEAVES COME DOWN AND PAGES TURN OVER",
    "ONE LAST CHAPTER BEFORE THE YEAR ENDS",
}
for m, words in ipairs(SAYS) do SAYS[m] = (words:gsub(" ", "")) end
Cross.SAYS = SAYS

function Cross.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end
function Cross.view(o) o.H, o.first, o.pitch = TOP + o.weeks * S + px(26), TOP, S end
function Cross.cell(o, d)
    local slot = o.lead + d - 1
    local x, y = o.M + slot % 7 * S, TOP + floor(slot / 7) * S
    return x, y, x + S / 2, y + S / 2, S, S
end

-- A square nobody fills in, scribbled over with a pencil.
local function scribble(bb, x, y, s, seed)
    local roll, points = Scene.dice(seed), {}
    for i = 0, 13 do points[#points + 1] = { x + s * (0.09 + 0.063 * i + roll() * 0.02), y + s * (i % 2 == 0 and 0.9 or 0.1) + (roll() - 0.5) * px(5) } end
    Scene.trace(bb, points, px(5), 0x77)
end

function Cross.paint(bb, o)
    if not o.lead then
        local s, y = px(46), floor(o.H) - px(58)
        for i = 0, 6 do
            local x = o.W - px(30) - (i + 1) * s
            if i % 3 == 1 then scribble(bb, x, y, s, i + o.year) end
            Scene.round(bb, x, y, s + px(3), s + px(3), px(2), 0x55, px(3))
        end
        return
    end
    for slot = 0, o.weeks * 7 - 1 do
        if slot < o.lead or slot >= o.lead + o.days then scribble(bb, o.M + slot % 7 * S, TOP + floor(slot / 7) * S, S, slot + o.month) end
    end
    for i = 0, o.weeks do Scene.stroke(bb, { { o.M, TOP + i * S }, { o.M + 7 * S, TOP + i * S } }, px((i == 0 or i == o.weeks) and 6 or 3), 0x22, i + 1, px(0.8)) end
    for i = 0, 7 do Scene.stroke(bb, { { o.M + i * S, TOP }, { o.M + i * S, TOP + o.weeks * S } }, px((i == 0 or i == 7) and 6 or 3), 0x22, i + 30, px(0.8)) end
end

function Cross.day(p, o, d, now, picked)
    local x, y, cx, cy = Cross.cell(o, d)
    local gone = d <= o.upto
    if now then p:rect(x + px(4), y + px(4), S - px(7), S - px(7), p.INK)
    elseif picked then p:frame(x + px(6), y + px(6), S - px(12), S - px(12), 5, 6, p.INK) end
    p:text(tostring(d), x + px(12), y + px(34), 25, { bold = now, color = now and p.WHITE or gone and p.GREY or p.INK })
    local letter = SAYS[o.month]:sub(d, d)
    if o.days == 29 and d == 29 then letter = "!" end
    if gone or now then p:text(letter, cx + px(8), cy + px(34), 66, { face = "display", align = "center", color = now and p.WHITE }) end
end

function Cross.sky(p, o)
    local x, t = o.M + 7 * S + px(44), os.time{ year = o.year, month = o.month, day = 1, hour = 12 }
    p:text(os.date("%A ") .. tonumber(os.date("%d")), o.M, px(66), 36)
    p:text(os.date("%b", t):upper(), x, TOP + px(82), 104, { face = "display" })
    p:text(os.date("%Y", t), x, TOP + px(176), 104, { face = "display" })
    p:hit(x, TOP, px(250), px(190), "month")
    p:grid(x + px(24), TOP + px(246))
    p:arrows(o.W - o.M - px(20), TOP + px(246))
    local left = o.now and o.days - o.upto - 1
    local clue = not o.now and (o.upto > 0 and _("All filled in.") or _("Still to come.")) or left == 0 and _("The last letter. Now read it.") or left == 1 and _("One more letter tomorrow, and it says something.")
        or left .. " " .. _("letters to go. Then it says something.")
    p:text(o.days .. " " .. _("across"), x, TOP + px(372), 38, { bold = true })
    p:para(clue, x, TOP + px(390), o.W - o.M - x, 34, { color = p.GREY })
end

return Cross
