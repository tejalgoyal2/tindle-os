-- What comes up when you tap the top or bottom edge of a book. It takes the place of KOReader's
-- two menus: where you are, how the text looks, the light, and the way home.
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Light = require("tindle/light")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local _ = require("gettext")
local px = Page.px

local BookMenu = Page:extend{ ui = nil }

function BookMenu:init()
    self.flows = self.ui.rolling ~= nil
    self.tall = px(560) + (Light.has() and px(96) or 0) + (Light.warms() and px(96) or 0) + (self.flows and px(196) or px(100))
    Page.init(self)
end

function BookMenu:send(name, ...) self.ui:handleEvent(Event:new(name, ...)) end

function BookMenu:compose()
    local W, M, ui = self.W, self.M, self.ui
    local y = px(56)
    self.strip = {}
    -- Home, the title, and how far
    self:rect(M, y, px(230), px(84), self.SLATE, 42)
    self:icon("i-home", M + px(48), y + px(42), 46, 255)
    self:text(_("Tindle"), M + px(82), y + px(56), 38, { color = self.WHITE })
    self:hit(M, y - px(10), px(230), px(104), "home")
    local now, pages = Safe.call("page", function() return ui:getCurrentPage() end) or 1, Safe.call("pages", function() return ui.document:getPageCount() end) or 1
    self.pages = pages
    local title = ui.doc_props and ui.doc_props.display_title or ""
    self:text(title:match("^(.-):%s") or title, M + px(262), y + px(38), 40, { face = "display", width = W - 2 * M - px(262) })
    local chapter = Safe.call("chapter", function() return ui.toc and ui.toc:getTocTitleByPage(now) end)
    self:text((chapter and chapter ~= "" and chapter .. ", " or "") .. now .. " " .. _("of") .. " " .. pages, M + px(262), y + px(82), 30, { color = self.GREY, width = W - 2 * M - px(262) })
    -- Move through the book
    y = y + px(156)
    self:icon("i-left", M + px(20), y, 46, 0x44); self:hit(0, y - px(50), px(110), px(100), "chapter", -1)
    self:icon("i-right", W - M - px(20), y, 46, 0x44); self:hit(W - px(110), y - px(50), px(110), px(100), "chapter", 1)
    local from, long = M + px(84), W - 2 * M - px(168)
    local at = pages > 1 and (now - 1) / (pages - 1) or 0
    self:rect(from, y - px(5), long, px(10), self.PALE, 5)
    self:rect(from, y - px(5), math.max(px(10), long * at), px(10), self.SLATE, 5)
    self:rect(from + long * at - px(24), y - px(24), px(48), px(48), self.INK, 24)
    self:hit(from - px(10), y - px(50), long + px(20), px(100), "goto", { from = from, long = long, max = pages - 1 })
    -- Things to open
    y = y + px(66)
    local tools = { { "i-list", _("Contents"), "ShowToc" }, { "i-search", _("Find"), "ShowFulltextSearchInput" }, { "i-mark", _("Mark page"), "ToggleBookmark" }, { "i-pencil", _("My marks"), "ShowBookmark" }, { "i-night", _("Dark"), "ToggleNightMode" } }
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
        local rtl = ui.view and ui.view.inverse_reading_order
        local list = { { _("Whole page"), "page" }, { _("Fill the width"), "pagewidth" }, { _("Without margins"), "content" }, { rtl and _("Right to left") or _("Left to right"), "way" } }
        self:chips(M, y, W - 2 * M, list, ui.zooming and ui.zooming.zoom_mode, "zoom")
        y = y + px(100)
    end
    if Light.has() then self:icon("i-light", M + px(24), y + px(44), 48, 0x44); self.strip.light = y - px(6); self:steps(M + px(84), y + px(44), W - 2 * M - px(84), Light.get(), "light"); y = y + px(96) end
    if Light.warms() then self:icon("i-warm", M + px(24), y + px(44), 48, 0x44); self.strip.warmth = y - px(6); self:steps(M + px(84), y + px(44), W - 2 * M - px(84), Light.warmth(), "warmth"); y = y + px(96) end
    if self.flows then
        self:text(_("Use this look for every book"), M, y + px(56), 34, { color = self.GREY }); self:hit(0, y, W * 0.55, px(90), "always")
    end
    self:text(_("Everything else"), W - M, y + px(56), 34, { align = "right", color = self.GREY }); self:hit(W * 0.6, y, W * 0.4, px(90), "koreader")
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
    local ui = self.ui
    local c = ui.document.configurable
    if what == "home" then self:shut(); self.app:onTindleHome() return
    elseif what == "event" then
        if arg ~= "ToggleBookmark" and arg ~= "ToggleNightMode" then self:shut() end
        self:send(arg)
    elseif what == "goto" then
        self.app.jumped = true
        if ui.link then ui.link:addCurrentLocationToStack() end
        local along = (ges.pos.x - arg.from) / arg.long * arg.max
        self:send("GotoPage", 1 + math.max(0, math.min(arg.max, math.floor(along + 0.5))))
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
    elseif what == "zoom" then
        if arg == "way" then self:send("ToggleReadingOrder") else self:send("SetZoomMode", arg) end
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
