--[[
What comes up when you tap the top or the bottom of a page. First only the reading bar: which page this
is, a way through the book, and a way out. How the text looks and the light are one tap further. It
takes the place of KOReader's menus and of its status line, which changed with every tap.
]]
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Library = require("tindle/library")
local Light = require("tindle/light")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local BookMenu = Page:extend{ ui = nil, whole = false }

function BookMenu:init()
    self.flows = self.ui.rolling ~= nil
    local item = Library.find(self.ui.document.file)
    self.manga = item and item.shelf == "manga" and item or nil
    self.tall = px(330)
    if self.whole then self.tall = px(330) + px(156) + (Light.has() and px(96) or 0) + (Light.warms() and px(96) or 0) + (self.flows and px(296) or px(200)) end
    Page.init(self)
end

function BookMenu:send(name, ...) self.ui:handleEvent(Event:new(name, ...)) end
-- Does this book go from right to left? Then so does the bar.
function BookMenu:backwards() return self.ui.view and self.ui.view.inverse_reading_order == true and self.manga ~= nil end

function BookMenu:bar()
    local W, M, ui = self.W, self.M, self.ui
    local now, pages = Safe.call("page", function() return ui:getCurrentPage() end) or 1, Safe.call("pages", function() return ui.document:getPageCount() end) or 1
    local title = self.manga and self.manga.series .. (self.manga.label and ", " .. require("tindle/series").called(self.manga) or "") or ui.doc_props and ui.doc_props.display_title or ""
    local room = self:text(now .. " " .. _("of") .. " " .. pages, W - M, px(94), 48, { face = "display", align = "right" })
    self:text(self.manga and title or title:match("^(.-):%s") or title, M, px(92), 38, { width = W - 2 * M - room - px(40), color = self.GREY })
    -- The way through the book, with somebody walking it.
    local y, from, long = px(172), M + px(84), W - 2 * M - px(168)
    local along, back = pages > 1 and (now - 1) / (pages - 1) or 0, self:backwards()
    self:icon("i-left", M + px(20), y, 46, 0x44); self:hit(0, y - px(46), px(110), px(92), "chapter", back and 1 or -1)
    self:icon("i-right", W - M - px(20), y, 46, 0x44); self:hit(W - px(110), y - px(46), px(110), px(92), "chapter", back and -1 or 1)
    self:rect(from, y - px(5), long, px(10), self.PALE, 5)
    local at, far = from + long * (back and 1 - along or along), math.max(px(10), long * along)
    self:rect(back and from + long - far or from, y - px(5), far, px(10), self.SLATE, 5)
    Scene.stand(self.bb, "walker", at, y + px(8), px(74), 0x22, 250, back)
    self:hit(from - px(10), y - px(46), long + px(20), px(92), "goto", { from = from, long = long, max = pages - 1, back = back })
    -- A way out, a way around, and everything else.
    local gap = px(16)
    local w = (W - 2 * M - 2 * gap) / 3
    self:button(_("Tindle"), M, px(222), w, px(88), "home", nil, true, "i-home")
    self:button(self.manga and _("Chapters") or _("Contents"), M + w + gap, px(222), w, px(88), self.manga and "series" or "event", "ShowToc", false, "i-list")
    self:button(self.whole and _("Less") or _("Look and light"), M + 2 * (w + gap), px(222), w, px(88), "whole", nil, false, self.whole and "i-minus" or "i-light")
    return px(330)
end

function BookMenu:compose()
    local W, M, ui = self.W, self.M, self.ui
    self.strip = {}
    local y = self:bar()
    if not self.whole then return end
    local tools = self.manga and { { "i-mark", _("Mark page"), "ToggleBookmark" }, { "i-pencil", _("My marks"), "ShowBookmark" }, { "i-night", _("Dark"), "ToggleNightMode" } }
        or { { "i-search", _("Find"), "ShowFulltextSearchInput" }, { "i-mark", _("Mark page"), "ToggleBookmark" }, { "i-pencil", _("My marks"), "ShowBookmark" }, { "i-night", _("Dark"), "ToggleNightMode" } }
    local w = (W - 2 * M) / #tools
    for i, t in ipairs(tools) do
        local x = M + (i - 0.5) * w
        self:icon(t[1], x, y + px(46), 54, 0x33)
        self:text(t[2], x, y + px(110), 28, { align = "center", width = w - px(8) })
        self:hit(x - w / 2, y, w, px(130), "event", t[3])
    end
    y = y + px(156)
    if self.flows then
        local c = ui.document.configurable
        self:text(_("Text"), M, y + px(50), 36, { color = self.GREY })
        self:pair(M + px(190), y, "i-minus", "i-plus", tostring(math.floor((c.font_size or 22) + 0.5)), "size")
        self:text(_("Font"), M + px(600), y + px(50), 36, { color = self.GREY })
        local face = (ui.font and ui.font.font_face or ""):gsub("^Noto ", "")
        self:pair(M + px(720), y, "i-left", "i-right", face, "face", W - M - (M + px(720)))
        y = y + px(96)
        self:text(_("Lines"), M, y + px(50), 36, { color = self.GREY })
        self:pair(M + px(190), y, "i-minus", "i-plus", (c.line_spacing or 100) .. "%", "lines")
        self:text(_("Edges"), M + px(600), y + px(50), 36, { color = self.GREY })
        self:pair(M + px(720), y, "i-minus", "i-plus", tostring((c.h_page_margins or { 10 })[1]), "margins", W - M - (M + px(720)))
        y = y + px(100)
    else
        self:chips(M, y, W - 2 * M, { { _("Whole page"), "page" }, { _("Fill the width"), "pagewidth" }, { _("Without margins"), "content" } }, ui.zooming and ui.zooming.zoom_mode, "zoom")
        y = y + px(100)
    end
    if Light.has() then self:icon("i-light", M + px(24), y + px(44), 48, 0x44); self.strip.light = y - px(6); self:steps(M + px(84), y + px(44), W - 2 * M - px(84), Light.get(), "light"); y = y + px(96) end
    if Light.warms() then self:icon("i-warm", M + px(24), y + px(44), 48, 0x44); self.strip.warmth = y - px(6); self:steps(M + px(84), y + px(44), W - 2 * M - px(84), Light.warmth(), "warmth"); y = y + px(96) end
    if self.flows then self:text(_("Use this look for every book"), M, y + px(56), 34, { color = self.GREY }); self:hit(0, y, W * 0.55, px(90), "always")
    elseif self.manga then self:text(ui.view and ui.view.inverse_reading_order and _("Pages turn right to left") or _("Pages turn left to right"), M, y + px(56), 34, { color = self.GREY }); self:hit(0, y, W * 0.55, px(90), "way") end
    self:text(_("KOReader's settings"), W - M, y + px(56), 34, { align = "right", color = self.GREY }); self:hit(W * 0.6, y, W * 0.4, px(90), "koreader")
end

function BookMenu:pair(x, y, less, more, now, what, wide)
    wide = wide or px(370)
    self:rect(x, y + px(2), wide, px(72), self.MIST, 36)
    self:icon(less, x + px(42), y + px(38), 34, 0x33); self:icon(more, x + wide - px(42), y + px(38), 34, 0x33)
    self:text(now, x + wide / 2, y + px(50), 34, { align = "center", width = wide - px(170) })
    self:hit(x - px(10), y - px(8), wide / 2, px(92), what, -1); self:hit(x + wide / 2, y - px(8), wide / 2 + px(10), px(92), what, 1)
end

-- The fonts that are good to read with, of those this Kindle has.
local GOOD = { "Bookerly", "Noto Serif", "Palatino", "Baskerville", "Source Serif 4", "PMN Caecilia LT", "Amazon Ember", "Noto Sans", "Futura Medium", "OpenDyslexic", "FreeSerif" }
local function faces()
    local have, out = {}, {}
    for _i, f in ipairs(require("document/credocument"):engineInit().getFontFaces()) do have[f] = true end
    for _i, f in ipairs(GOOD) do if have[f] then out[#out + 1] = f end end
    return out
end
local function step(list, now, by)
    for i, v in ipairs(list) do if v == now then return list[(i - 1 + by) % #list + 1] end end
    return list[1]
end

function BookMenu:tapped(what, arg, ges)
    if not self.ui.document then return self:shut() end -- the book closed underneath it
    local ui = self.ui
    local c = ui.document.configurable
    if what == "home" then self:shut(); self.app:onTindleHome() return
    elseif what == "whole" then
        self:shut()
        UIManager:show(BookMenu:new{ app = self.app, ui = ui, whole = not self.whole })
        return
    elseif what == "series" then self:shut(); self.app:toSeries(self.manga) return
    elseif what == "event" then
        if arg ~= "ToggleBookmark" and arg ~= "ToggleNightMode" then self:shut() end
        self:send(arg)
    elseif what == "goto" then
        self.app.jumped = true
        if ui.link then ui.link:addCurrentLocationToStack() end
        local along = (ges.pos.x - arg.from) / arg.long * arg.max
        if arg.back then along = arg.max - along end
        self:send("GotoPage", 1 + math.max(0, math.min(arg.max, math.floor(along + 0.5))))
    elseif what == "chapter" and self.manga then
        local other = Library.beside(ui.document.file, arg)
        if not other then
            UIManager:show(require("ui/widget/infomessage"):new{ text = arg > 0 and _("This is the last chapter here.") or _("This is the first chapter here."), timeout = 2 })
            return
        end
        self:shut()
        self.app:switchTo(other)
        return
    elseif what == "chapter" then
        local now = ui:getCurrentPage()
        local to = ui.toc and (arg > 0 and ui.toc:getNextChapter(now) or arg < 0 and ui.toc:getPreviousChapter(now))
        if to then self:send("GotoPage", to) end
    elseif what == "size" then self:send("SetFontSize", math.max(12, math.min(60, (c.font_size or 22) + arg)))
    elseif what == "lines" then self:send("SetLineSpace", math.max(70, math.min(160, (c.line_spacing or 100) + arg * 5)))
    elseif what == "margins" then
        local sizes, now, at = { 5, 10, 15, 20, 30, 50, 70, 100, 140 }, (c.h_page_margins or { 10 })[1], 1
        for i, v in ipairs(sizes) do if v <= now then at = i end end
        local v = sizes[math.max(1, math.min(#sizes, at + arg))]
        c.h_page_margins = { v, v }
        self:send("SetPageHorizMargins", { v, v })
    elseif what == "face" then
        local face = step(faces(), ui.font.font_face, arg)
        if face then self:send("SetFont", face) end
    elseif what == "zoom" then self:send("SetZoomMode", arg)
    elseif what == "way" then -- for the whole series, not just this chapter
        self:send("ToggleReadingOrder")
        Store.put("s", "way:" .. self.manga.series, { rtl = ui.view.inverse_reading_order == true })
        Store.save()
    elseif what == "light" then Light.set(arg)
    elseif what == "warmth" then Light.setWarmth(arg)
    elseif what == "always" then
        local s = G_reader_settings
        s:saveSetting("copt_font_size", c.font_size); s:saveSetting("copt_line_spacing", c.line_spacing); s:saveSetting("copt_h_page_margins", c.h_page_margins)
        if ui.font and ui.font.font_face then s:saveSetting("cre_font", ui.font.font_face) end
        UIManager:show(require("ui/widget/infomessage"):new{ text = _("New books will look like this one."), timeout = 2 })
    elseif what == "koreader" then self:shut(); self.app:openMenu() return end
    local y = self.strip and self.strip[what]
    if self.bb then
        if y then self:refresh(0, y, self.W, px(100)) else self:refresh() end
    end
end

return BookMenu
