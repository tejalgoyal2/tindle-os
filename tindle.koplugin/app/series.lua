--[[
One manga: its cover, where you are, and its chapters. As a list with a small picture and how far you
are, as covers next to each other, or as plain numbers when there are hundreds. It opens at the chapter
you're at.
]]
local UIManager = require("ui/uimanager")
local Library = require("tindle/library")
local Page = require("tindle/page")
local Prefs = require("tindle/prefs")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Series = Page:extend{ place = "shelves", deep = true, series = nil }
local TOP = px(586)
-- How many fit across and down, for each way of showing them.
local SHAPE = { list = { 1, 7 }, covers = { 5, 2 }, numbers = { 10, 10 } }

function Series.view() local v = (Store.settings.manga or {}).view return SHAPE[v] and v or "list" end
function Series.backwards(name)
    local own = Store.settings["way:" .. name]
    if own and type(own.rtl) == "boolean" then return own.rtl end
    return (Store.settings.manga or {}).rtl ~= false
end

function Series:per() local s = SHAPE[self.view()] return s[1] * s[2] end
-- The chapter you're at: the open one, when this lies over it.
function Series:current()
    for i, it in ipairs(self.over and self.series.items or {}) do if it.file == self.over then return it, i end end
    return Library.continue(self.series)
end
function Series:toNow()
    local _item, i = self:current()
    self.first = math.floor((i - 1) / self:per()) * self:per() + 1
end
function Series:setup() self:toNow() end
-- A sync brought chapters or took some away.
function Series:reload()
    Library.forget()
    for _i, s in ipairs(Library.scan().manga) do if s.name == self.series.name then self.series = s; return self:toNow() end end
    if self.over then self.app:under() else self.app:go("shelves") end
end

local function when(rec) return rec.on and rec.on > 0 and (os.date("%d %b", rec.on):gsub("^0", "")) or nil end
local function state(rec)
    local read = rec.read or 0
    if read > 0.97 then return _("Read") .. (when(rec) and ", " .. when(rec) or "") end
    if read > 0 then return math.floor(read * 100 + 0.5) .. "%" .. (when(rec) and ", " .. when(rec) or "") end
    return _("New")
end
Series.state = state
function Series.called(item) return item.label and (item.name:lower():find("vol") and not item.name:lower():find("ch") and _("Volume") or _("Chapter")) .. " " .. item.label or (item.name:gsub("%.%w+$", "")) end

function Series:compose()
    local s, W, M = self.series, self.W, self.M
    self:land(px(560), "series", 83, { low = 190, pitch = 84, tall = 0.9, melt = 90 })
    self:crumb(self.over and Series.called((self:current())) or _("Library"))
    self:corner()
    local cw, ch, top = px(256), px(384), px(108)
    self:rect(M - px(6), top - px(6), cw + px(12), ch + px(12), self.WHITE, 10)
    local front, chosen, opener = Library.front(s)
    self:cover(front, s.name, M, top, cw, ch, true)
    self:hit(M, top, cw, ch, "front")
    local missing = { opener, Library.scan().by[chosen or ""] } -- a chosen chapter may not have its cover yet
    local x = M + cw + px(40)
    self:text(s.name, x, px(176), 68, { face = "display", color = self.SKY, width = W - M - x })
    self:text(s.done .. " " .. _("of") .. " " .. #s.items .. " " .. _("read") .. ", " .. Library.big(Library.weight(s)), x, px(232), 36, { color = self.SKY })
    local item = self:current()
    local started = s.done > 0 or (item.rec.read or 0) > 0
    self:button(self.over and _("Back to your page") or (started and _("Continue") or _("Start")) .. " " .. _("with") .. " " .. (item.label or "1"), x, px(270), W - M - x, px(104), "read", item, true, "i-book")
    local room, back = W - M - x - px(16), Series.backwards(s.name)
    self:button(back and _("Right to left") or _("Left to right"), x, px(392), room * 0.6, px(84), "way", nil, false, back and "i-left" or "i-right")
    self:button(_("Tags"), x + room * 0.6 + px(16), px(392), room * 0.4, px(84), "tags", nil, false, "i-tag")

    -- Three ways to show them, the one you're in filled.
    local view = self.view()
    local kinds = { { "list", "i-rows", _("List") }, { "covers", "i-grid", _("Covers") }, { "numbers", "i-sudoku", _("Numbers") } }
    local vx = M
    for _i, k in ipairs(kinds) do
        local here = k[1] == view
        local w = self:text(k[3], 0, 0, 32, { measure = true }) + px(108)
        self:rect(vx, px(506), w, px(66), here and self.SLATE or self.MIST, 33)
        self:icon(k[2], vx + px(42), px(539), 38, here and 255 or 0x44)
        self:text(k[3], vx + px(72), px(550), 32, { color = here and self.WHITE })
        self:hit(vx, px(500), w, px(78), "view", k[1])
        vx = vx + w + px(12)
    end
    local per = self:per()
    if self.first > #s.items then self.first = 1 end
    local last = math.min(#s.items, self.first + per - 1)
    for i = self.first, last do
        self[view](self, s.items[i], i - self.first, i, s.items[i] == item)
        if view ~= "numbers" then missing[#missing + 1] = s.items[i] end
    end
    self.app:fill(missing, nil, Library.unsure(s))

    -- Which part of them this is, with a way to the parts before and after.
    local y = self.H - Page.NAV - px(50)
    if #s.items > per then
        self:text((s.items[self.first].label or self.first) .. "–" .. (s.items[last].label or last) .. ", " .. _("page") .. " " .. math.floor(self.first / per) + 1 .. " " .. _("of") .. " " .. math.ceil(#s.items / per), W / 2, y + px(12), 34, { align = "center" })
        if self.first > 1 then self:icon("i-left", W / 2 - px(230), y, 40, 0x44); self:hit(W / 2 - px(330), y - px(44), px(200), px(88), "turn", -1) end
        if last < #s.items then self:icon("i-right", W / 2 + px(230), y, 40, 0x44); self:hit(W / 2 + px(130), y - px(44), px(200), px(88), "turn", 1) end
    end
end

function Series:list(it, at, _i, now)
    local M, W, h = self.M, self.W, px(128)
    local y, read = TOP + at * h, it.rec.read or 0
    if now then self:rect(M - px(16), y + px(2), W - 2 * M + px(32), h - px(6), self.MIST, 22) end
    self:cover(it.id, it.label or it.name, M, y + px(8), px(74), px(110))
    self:text(Series.called(it), M + px(100), y + px(58), 42, { width = W - 2 * M - px(330) })
    self:text(state(it.rec) .. (it.rec.opens and ", " .. _("a new volume") or ""), M + px(100), y + px(100), 30, { color = self.GREY })
    if read > 0.97 then self:icon("i-check", W - M - px(36), y + px(62), 44, 0x66)
    elseif read > 0 then
        self:rect(W - M - px(200), y + px(58), px(180), px(12), self.PALE, 6)
        self:rect(W - M - px(200), y + px(58), math.max(px(12), px(180) * read), px(12), self.SLATE, 6)
    end
    if at > 0 and not now then self:rect(M + px(100), y, W - 2 * M - px(100), px(2), self.MIST) end
    self:hit(0, y, W, h, "chapter", it)
end

function Series:covers(it, at, _i, now)
    local gap, M = px(24), self.M
    local w = math.floor((self.W - 2 * M - 4 * gap) / 5)
    local h = math.floor(w * 1.5)
    local x, y, read = M + at % 5 * (w + gap), TOP + px(8) + math.floor(at / 5) * (h + px(104)), it.rec.read or 0
    self:cover(it.id, it.label or it.name, x, y, w, h)
    if now then self:frame(x - px(7), y - px(7), w + px(14), h + px(14), 5, 10) end
    if read > 0.97 then
        self:rect(x + w - px(56), y + h - px(56), px(48), px(48), self.SLATE, 24)
        self:icon("i-check", x + w - px(32), y + h - px(32), 34, 255)
    elseif read > 0 then
        self:rect(x + px(10), y + h - px(24), w - px(20), px(12), self.WHITE, 6)
        self:rect(x + px(12), y + h - px(22), math.max(px(8), (w - px(24)) * read), px(8), self.SLATE, 4)
    end
    self:text(it.label or it.name, x + w / 2, y + h + px(48), 34, { align = "center", bold = now, width = w })
    self:hit(x - gap / 2, y, w + gap, h + px(80), "chapter", it)
end

function Series:numbers(it, at, i, now)
    local gap, M, read = px(10), self.M, it.rec.read or 0
    local w, h = math.floor((self.W - 2 * M - 9 * gap) / 10), px(76)
    local x, y = M + at % 10 * (w + gap), TOP + px(8) + math.floor(at / 10) * (h + gap)
    if read > 0.97 then self:rect(x, y, w, h, self.GREY, 16)
    else
        self:rect(x, y, w, h, self.MIST, 16)
        if read > 0 then self:rect(x + px(14), y + h - px(14), math.max(px(10), (w - px(28)) * read), px(6), self.GREY, 3) end
    end
    if now then self:frame(x - px(4), y - px(4), w + px(8), h + px(8), 4, 19) end
    self:text(it.label or tostring(i), x + w / 2, y + px(51), #(it.label or "") > 4 and 27 or 35, { align = "center", color = read > 0.97 and self.WHITE, width = w - px(8) })
    self:hit(x, y, w + gap, h + gap, "chapter", it)
end

function Series:back() if self.over then return self.app:under() end self.app:go("shelves", { shelf = "manga" }) end
function Series:turn(by)
    local to = self.first + by * self:per()
    if to < 1 or to > #self.series.items then return false end
    self.first = to
    self:refresh(0, TOP - px(10), self.W, self.H - Page.NAV - TOP + px(10))
    return true
end
function Series:swiped(way)
    if way == "west" or way == "north" then self:turn(1)
    elseif not self:turn(-1) and way == "east" then self:back() end
end

function Series:tapped(what, arg)
    if what == "turn" then self:turn(arg)
    elseif what == "view" then
        if arg == self.view() then return end
        Prefs.share("manga", "view", arg)
        self:toNow()
        self:refresh(0, px(490), self.W, self.H - Page.NAV - px(490))
    elseif what == "way" then
        local way = {}
        for k, v in pairs(Store.settings["way:" .. self.series.name] or {}) do way[k] = v end -- how it's drawn stays
        way.rtl = not Series.backwards(self.series.name)
        Store.put("s", "way:" .. self.series.name, way)
        Store.save()
        self:refresh(0, px(380), self.W, px(110))
    elseif what == "front" then
        local _id, chosen, opener = Library.front(self.series)
        self.app:showCover(opener, chosen)
    elseif what == "tags" then UIManager:show(require("tindle/tagcard"):new{ app = self.app, thing = self.series, title = self.series.name })
    else self.app:openBook(arg.file) end
end

-- Hold a chapter for what else you can do with it.
function Series:held(what, item)
    if what == "chapter" then self.app:look(item, self.series) end
end

return Series
