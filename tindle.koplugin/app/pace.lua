-- How your reading goes: today, the last two weeks, and when you'd be done at this pace. All of it from
-- what's already written down; nothing is measured for it.
local Library = require("tindle/library")
local Page = require("tindle/page")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Pace = Page:extend{ place = "home", deep = true }
local DAYS = 14

local function minutes(day) local r = Store.reading[day] return r and math.floor((r.seconds or 0) / 60 + 0.5) or 0 end
local function long(min) return min < 100 and tostring(min) or string.format("%.1f", min / 60), min < 100 and _("minutes") or _("hours") end

-- Days in a row you read, today or yesterday still counting.
function Pace.run()
    local day, n = Store.today(), 0
    if minutes(day) < 1 then day = Store.shift(day, -1) end
    while minutes(day) >= 1 and n < 3650 do n, day = n + 1, Store.shift(day, -1) end
    return n
end

-- A series at this pace: how many chapters a day, and the day you'd reach the last one that's here.
function Pace.done(series, days)
    local since, n = os.time() - days * 86400, 0
    for _i, it in ipairs(series.items) do if (it.rec.read or 0) > 0.97 and (it.rec.on or 0) >= since then n = n + 1 end end
    local left = #series.items - series.done
    if n < 2 or left < 1 then return nil, n, left end
    return os.time() + math.ceil(left / (n / days)) * 86400, n, left
end

function Pace:compose()
    local W, M, today = self.W, self.M, Store.today()
    self:header(_("Your reading"), "pace", 61, px(262), _("Today"))
    local week = 0
    for i = 0, 6 do week = week + minutes(Store.shift(today, -i)) end
    local y, w, run = px(322), (W - 2 * M) / 3, Pace.run()
    local a, au = long(minutes(today))
    local b, bu = long(week)
    for i, f in ipairs{ { a, au .. " " .. _("today") }, { b, bu .. " " .. _("this week") }, { tostring(run), run == 1 and _("day in a row") or _("days in a row") } } do
        self:text(f[1], M + (i - 1) * w, y + px(62), 96, { face = "display" })
        self:text(f[2], M + (i - 1) * w, y + px(112), 32, { color = self.GREY, width = w - px(16) })
    end

    -- Two weeks as bars, today the dark one.
    y = y + px(180)
    local high, most = px(230), 10
    for i = 0, DAYS - 1 do most = math.max(most, minutes(Store.shift(today, -i))) end
    local bw = (W - 2 * M) / DAYS
    for i = 0, DAYS - 1 do
        local day = Store.shift(today, i - DAYS + 1)
        local min, x = minutes(day), M + i * bw
        local h = min > 0 and math.max(px(10), high * min / most) or px(4)
        self:rect(x + px(8), y + high - h, bw - px(16), h, min == 0 and self.MIST or i == DAYS - 1 and self.INK or self.PALE, min > 0 and 8 or 2)
        if min > 0 and (i == DAYS - 1 or min == most) then self:text(tostring(min), x + bw / 2, y + high - h - px(12), 28, { align = "center", color = self.GREY }) end
        local yy, mm, dd = Store.parse(day)
        self:text(os.date("%a", os.time{ year = yy, month = mm, day = dd, hour = 12 }):sub(1, 1), x + bw / 2, y + high + px(40), 28, { align = "center", color = i == DAYS - 1 and self.INK or self.GREY, bold = i == DAYS - 1 })
    end
    y = y + high + px(110)

    -- What you're in, and where it's going.
    local book = self.app:currentBook()
    if book then
        local item = Library.find(book.file)
        local series
        if item and item.shelf == "manga" then for _i, s in ipairs(Library.scan().manga) do if s.name == item.series then series = s end end end
        local along = series and series.done / #series.items or book.read or 0
        self:rect(M, y, W - 2 * M, px(230), self.MIST, 30)
        self:text(series and series.name or book.title, M + px(36), y + px(70), 48, { face = "display", width = W - 2 * M - px(72) })
        self:rect(M + px(36), y + px(100), W - 2 * M - px(72), px(12), self.PALE, 6)
        if along > 0 then self:rect(M + px(36), y + px(100), math.max(px(12), (W - 2 * M - px(72)) * along), px(12), self.SLATE, 6) end
        local first, second = math.floor(along * 100 + 0.5) .. "%", nil
        if series then
            first = series.done .. " " .. _("of") .. " " .. #series.items .. " " .. _("chapters read")
            local on, n, left = Pace.done(series, DAYS)
            if left == 0 then second = _("All caught up")
            elseif on then second = _("Done around") .. " " .. (os.date("%d %B", on):gsub("^0", "")) .. ", " .. _("at") .. " " .. string.format("%.1f", n / DAYS):gsub("%.0$", "") .. " " .. _("a day") end
        end
        self:text(first, M + px(36), y + px(162), 34, { color = self.GREY })
        if second then self:text(second, M + px(36), y + px(204), 34, { width = W - 2 * M - px(72) }) end
        self:hit(M, y, W - 2 * M, px(230), "resume")
        y = y + px(290)
    end

    -- What you finished last. A run of chapters is one line.
    local done, seen = {}, {}
    for id, r in pairs(Store.books) do
        if not r.gone and (r.read or 0) > 0.97 and (r.on or 0) > 0 then
            local key = r.shelf == "manga" and r.series or id
            local d = seen[key]
            if not d then d = { name = r.shelf == "manga" and r.series or r.title or r.name, n = 0, on = 0, manga = r.shelf == "manga" }; seen[key] = d; done[#done + 1] = d end
            d.n, d.on = d.n + 1, math.max(d.on, r.on)
        end
    end
    table.sort(done, function(p, q) if p.on == q.on then return tostring(p.name) < tostring(q.name) end return p.on > q.on end)
    if #done > 0 and y < self.H - Page.NAV - px(170) then
        self:text(_("Finished lately"), M, y, 40, { face = "display" })
        y = y + px(24)
        for _i, d in ipairs(done) do
            if y + px(72) > self.H - Page.NAV then break end
            local when = self:text((os.date("%d %b", d.on):gsub("^0", "")), W - M, y + px(48), 32, { align = "right", color = self.GREY })
            self:text(d.name .. (d.manga and ", " .. d.n .. " " .. (d.n == 1 and _("chapter") or _("chapters")) or ""), M, y + px(48), 38, { width = W - 2 * M - when - px(30) })
            y = y + px(68)
        end
    end
end
function Pace:back() self.app:go("home") end

return Pace
