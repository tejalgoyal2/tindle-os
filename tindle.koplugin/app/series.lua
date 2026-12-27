-- One manga: its cover, where you are, and every chapter as a number.
local Library = require("tindle/library")
local Page = require("tindle/page")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Series = Page:extend{ place = "shelves", deep = true, series = nil }
local COLS, ROWS = 10, 10

function Series:setup()
    local _item, i = Library.continue(self.series)
    self.first = math.floor((i - 1) / (COLS * ROWS)) * COLS * ROWS + 1
end

function Series.backwards(name)
    local s = Store.settings["way:" .. name]
    return not s or s.rtl ~= false
end

function Series:compose()
    local s, W, M = self.series, self.W, self.M
    self:land(px(500), "series", 83, { low = 210, pitch = 84, tall = 0.9, melt = 90 })
    local cw, ch = px(264), px(396)
    self:rect(M - px(6), px(42) - px(6), cw + px(12), ch + px(12), self.WHITE, 10)
    local front, chosen = Library.front(s)
    self:cover(front, s.name, M, px(42), cw, ch, true)
    self.app:fill{ s.items[1], Library.scan().by[chosen or ""] } -- a chosen chapter may not have its cover yet
    local x = M + cw + px(44)
    self:text(_("Library"), W - M, px(84), 36, { align = "right", color = self.SKY })
    self:hit(W - px(300), 0, px(300), px(130), "back")
    self:text(s.name, x, px(190), 70, { face = "display", color = self.SKY, width = W - M - x })
    self:text(s.done .. " " .. _("of") .. " " .. #s.items .. " " .. _("chapters read"), x, px(250), 36, { color = self.SKY })
    local item = Library.continue(s)
    local started = s.done > 0 or (item.rec.read or 0) > 0
    self:button((started and _("Continue") or _("Start")) .. " " .. _("chapter") .. " " .. (item.label or "1"), x, px(334), W - M - x, px(104), "read", item.file, true, "i-book")

    local per, gap = COLS * ROWS, px(10)
    local w, h = math.floor((W - 2 * M - (COLS - 1) * gap) / COLS), px(74)
    for i = self.first, math.min(#s.items, self.first + per - 1) do
        local it, at = s.items[i], i - self.first
        local cx, cy = M + (at % COLS) * (w + gap), px(516) + math.floor(at / COLS) * (h + gap)
        local read = it.rec.read or 0
        if read > 0.97 then self:rect(cx, cy, w, h, self.GREY, 16)
        else
            self:rect(cx, cy, w, h, self.MIST, 16)
            if read > 0 then self:rect(cx + px(14), cy + h - px(14), math.max(px(10), (w - px(28)) * read), px(6), self.GREY, 3) end
        end
        if it == item then self:frame(cx - px(4), cy - px(4), w + px(8), h + px(8), 4, 19) end
        self:text(it.label or tostring(i), cx + w / 2, cy + px(50), #(it.label or "") > 4 and 27 or 35, { align = "center", color = read > 0.97 and self.WHITE, width = w - px(8) })
        self:hit(cx, cy, w + gap, h + gap, "chapter", it)
    end
    -- Long runs are split into hundreds.
    local y, at = self.H - Page.NAV - px(100), M
    if #s.items > per then
        for from = 1, #s.items, per do
            local label = (s.items[from].label or from) .. "–" .. (s.items[math.min(#s.items, from + per - 1)].label or "")
            local here = from == self.first
            local tw = self:text(label, at, y, 38, { bold = here, color = here and self.BLACK or self.GREY })
            self:hit(at - px(16), y - px(56), tw + px(32), px(76), "range", from)
            at = at + tw + px(44)
        end
    end
    self:text(Series.backwards(s.name) and _("Reads right to left") or _("Reads left to right"), M, y + px(66), 34, { color = self.GREY })
    self:hit(0, y + px(20), W / 2, px(80), "way")
    self:text(_("Hold a chapter to mark it read"), W - M, y + px(66), 34, { align = "right", color = self.GREY })
end

function Series:back() self.app:go("shelves", { shelf = "manga" }) end

function Series:tapped(what, arg)
    if what == "range" then self.first = arg; self:refresh()
    elseif what == "way" then
        Store.put("s", "way:" .. self.series.name, { rtl = not Series.backwards(self.series.name) })
        Store.save()
        self:refresh(0, self.H - Page.NAV - px(80), self.W, px(80))
    else self.app:openBook(what == "chapter" and arg.file or arg) end
end

-- Hold a chapter to mark it read, or unread again.
function Series:held(what, item)
    if what ~= "chapter" then return end
    local rec = {}
    for k, v in pairs(item.rec) do rec[k] = v end
    local was = (rec.read or 0) > 0.97
    rec.read = was and 0 or 1
    item.rec = rec
    self.series.done = self.series.done + (was and -1 or 1)
    Store.put("b", item.id, rec)
    Store.save()
    self:refresh()
end

return Series
