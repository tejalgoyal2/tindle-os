-- Week: seven lines of a planner instead of a month of squares. There's room to write, so it says what each day
-- holds: what's planned, what got done, your habits as dots, and how long you read.
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = require("tindle/page").px
local floor = math.floor

local Week = { title = "Week", paper = true, names = false }
local TOP, ROW = px(232), px(96)

function Week.shape(o)
    local weeks = {}
    for i = 1, o.weeks do weeks[i] = Scene.line(o.W); for x = 0, o.W - 1 do weeks[i][x] = o.first + (i - 1) * o.pitch end end
    return {}, weeks
end
function Week.view(o) o.H, o.first, o.pitch = TOP + 7 * ROW + px(12), TOP, ROW end
function Week.cell(o, d) return o.M, o.first + (o.lead + d - 1) % 7 * o.pitch end -- only so that every look has one

function Week.paint(bb, o)
    if not o.lead then
        local y = floor(o.H) - px(26)
        Scene.stroke(bb, { { px(20), y }, { o.W * 0.4, y + px(2) }, { o.W - px(20), y - px(1) } }, px(4), 0x55, o.year, px(1.5))
        return
    end
    for i = 0, 7 do
        local y = TOP + i * ROW
        Scene.stroke(bb, { { o.M - px(14), y }, { o.W * 0.45, y + px(i % 2 == 0 and 2 or -1) }, { o.W - o.M + px(14), y } }, px((i == 0 or i == 7) and 5 or 2.5), (i == 0 or i == 7) and 0x44 or 0x99, o.month * 9 + i, px(1.5))
    end
end

local function first(day) -- the Sunday it belongs to
    local y, m, d = Store.parse(day)
    return Store.shift(day, 1 - os.date("*t", os.time{ year = y, month = m, day = d, hour = 12 }).wday)
end
local function long(seconds)
    local m = floor(seconds / 60 + 0.5)
    return m < 60 and m .. " " .. _("min") or floor(m / 60) .. " h" .. (m % 60 > 0 and " " .. m % 60 or "")
end

function Week.page(p, o)
    local from = first(p.picked)
    for i = 0, 6 do
        local day = Store.shift(from, i)
        local y, m, d = Store.parse(day)
        local top, now, gone = TOP + i * ROW, day == p.today, day < p.today
        local base = top + px(60)
        local tone = gone and p.GREY or p.INK
        if day == p.picked then Scene.round(p.bb, p.M - px(14), top + px(6), o.W - 2 * p.M + px(28), ROW - px(12), px(18), 0xEE) end
        if now then p:rect(p.M, top + px(15), px(66), px(66), p.INK, 33) end
        p:text(tostring(d), p.M + px(33), base + px(3), 42, { face = "display", align = "center", color = now and p.WHITE or tone })
        p:text(os.date("%a", os.time{ year = y, month = m, day = d, hour = 12 }), p.M + px(86), base, 32, { bold = now, color = tone })
        local right, dots = o.W - p.M, {}
        local r = Store.reading[day]
        if r and (r.seconds or 0) >= 60 then right = right - p:text(long(r.seconds), right, base, 30, { align = "right", color = tone }) - px(14); p:icon("i-book", right - px(14), top + ROW / 2, 30, tone.a); right = right - px(46) end
        local x = p.M + px(190)
        local list = {}
        for _i, t in ipairs(Store.list(day)) do if t.kind == "habit" then dots[#dots + 1] = Store.isDone(t.id, day) else list[#list + 1] = t end end
        if not (day > p.today) then
            for n = math.min(#dots, 6), 1, -1 do
                right = right - px(22)
                if dots[n] then p:rect(right, top + ROW / 2 - px(8), px(16), px(16), tone, 8) else p:frame(right, top + ROW / 2 - px(8), px(16), px(16), 3, 8, p.GREY) end
            end
            if #dots > 0 then right = right - px(18) end
        end
        for n, t in ipairs(list) do
            local done = t.kind ~= "event" and Store.isDone(t.id, day)
            local more = #list - n
            local room = right - x - (more > 0 and px(60) or 0) - px(34)
            if room < px(90) then p:text("+" .. more + 1, x, base, 30, { bold = true, color = p.GREY }) break end
            if t.kind == "event" then p:rect(x, top + px(30), px(6), px(36), tone, 3)
            elseif done then p:rect(x, top + ROW / 2 - px(10), px(20), px(20), p.GREY, 5)
            else p:frame(x, top + ROW / 2 - px(10), px(20), px(20), 3, 5, tone) end
            x = x + px(32)
            x = x + p:text(t.text, x, base, 34, { color = (done or gone) and p.GREY or p.INK, width = room }) + px(34)
        end
        p:hit(0, top, o.W, ROW, "day", day)
    end
end
function Week.step(p, by) return Store.shift(p.picked, 7 * by) end

return Week
