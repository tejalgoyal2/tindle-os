--[[
What comes up when you tap the top or the bottom of a page: the time, where you are, single pages and whole
chapters back and forth, the light, and a way out. How the page looks and the tools are behind More. It takes the
place of KOReader's menus and of its status line.
]]
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Library = require("tindle/library")
local Light = require("tindle/light")
local Line = require("tindle/line")
local Page = require("tindle/page")
local Picture = require("tindle/picture")
local Prefs = require("tindle/prefs")
local Room = require("tindle/room")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local Zoom = require("tindle/zoom")
local _ = require("gettext")
local px = Page.px

local BookMenu = Page:extend{ ui = nil, whole = false }
local ROW = px(100)
local INKS = { 1, 1.3, 1.6, 2, 2.6, 3.4 } -- how much darker a pale scan is drawn

function BookMenu:init()
    self.flows = self.ui.rolling ~= nil
    local item = Library.find(self.ui.document.file)
    self.manga = item and item.shelf == "manga" and item or nil
    self.bar_high = px(374) + (Light.has() and ROW or 0) + (self.manga and px(104) or 0)
    local rows = (Light.warms() and 1 or 0) + (self.flows and 3 or self.manga and 5 or 2)
    self.tall = self.whole and self.bar_high + rows * ROW + px(390) or self.bar_high
    Page.init(self)
end

function BookMenu:send(name, ...) self.ui:handleEvent(Event:new(name, ...)) end
-- Does this book go from right to left? Then so does the bar.
function BookMenu:backwards() return self.ui.view and self.ui.view.inverse_reading_order == true and self.manga ~= nil end

function BookMenu:bar()
    local W, M, ui = self.W, self.M, self.ui
    local now, pages = Safe.call("page", function() return ui:getCurrentPage() end) or 1, Safe.call("pages", function() return ui.document:getPageCount() end) or 1
    local title = self.manga and self.manga.series .. (self.manga.label and ", " .. require("tindle/series").called(self.manga) or "") or ui.doc_props and ui.doc_props.display_title or ""
    self:text(self.manga and title or title:match("^(.-):%s") or title, W / 2, px(90), 40, { face = "display", width = W - 2 * M - px(400), align = "center" })
    self:text(Page.clock(os.date("%H:%M")), M, px(90), 36, { bold = true })
    self:text((tonumber(Device:getPowerDevice():getCapacity()) or 0) .. "%", W - M, px(90), 34, { align = "right", color = self.GREY })
    -- The way through the book, with somebody walking it. An arrow is one page, for a book from right to
    -- left too: whatever side you tap on the page itself.
    local y, from, long = px(178), M + px(84), W - 2 * M - px(168)
    local along, back = pages > 1 and (now - 1) / (pages - 1) or 0, self:backwards()
    self:icon("i-left", M + px(20), y, 46, 0x44); self:hit(0, y - px(46), px(110), px(92), "leaf", back and 1 or -1)
    self:icon("i-right", W - M - px(20), y, 46, 0x44); self:hit(W - px(110), y - px(46), px(110), px(92), "leaf", back and -1 or 1)
    self:rect(from, y - px(5), long, px(10), self.PALE, 5)
    local at, far = from + long * (back and 1 - along or along), math.max(px(10), long * along)
    self:rect(back and from + long - far or from, y - px(5), far, px(10), self.SLATE, 5)
    Scene.stand(self.bb, "walker", at, y + px(8), px(74), 0x22, 250, back)
    self:hit(from - px(10), y - px(46), long + px(20), px(92), "goto", { from = from, long = long, max = pages - 1, back = back })
    -- A tap on the page number asks which page you want. After a jump there's a way back.
    local rest, was = pages - now, self.app.was
    local nw = self:text(_("Page") .. " " .. now .. " " .. _("of") .. " " .. pages, from, y + px(58), 32, { color = self.GREY })
    self:hit(from - px(20), y + px(20), nw + px(40), px(60), "event", "ShowGotoDialog")
    if was and was.page ~= now and (self.app.turns or 0) - was.turns < 8 then
        local bw = self:text(_("Back to page") .. " " .. was.page, from + long, y + px(58), 32, { align = "right", bold = true })
        self:hit(from + long - bw - px(20), y + px(20), bw + px(40), px(60), "return", was.page)
    else self:text(rest < 1 and _("Last page") or rest .. " " .. _("left"), from + long, y + px(58), 32, { color = self.GREY, align = "right" }) end
    y = px(256)
    if Light.has() then self:lamp(y, _("Light"), "i-light", Light.get(), "light"); y = y + ROW end
    -- The chapters on either side, by name, so nobody leaves this one by accident.
    if self.manga then
        local wide = (W - 2 * M - px(16)) / 2
        for side = 0, 1 do
            local by = (side == 0) == back and 1 or -1
            local other, x = self.app:sides()[by], M + side * (wide + px(16))
            if other then
                self:rect(x, y, wide, px(88), self.MIST, 28)
                self:icon(side == 0 and "i-left" or "i-right", side == 0 and x + px(40) or x + wide - px(40), y + px(44), 38, 0x33)
                self:text(require("tindle/series").called(other), x + wide / 2, y + px(58), 38, { align = "center", width = wide - px(140) })
                self:hit(x, y, wide, px(88), "chapter", by)
            else self:text(by > 0 and _("No newer chapter") or _("No older chapter"), x + wide / 2, y + px(58), 34, { align = "center", color = self.GREY, width = wide }) end
        end
        y = y + px(104)
    end
    -- A way out, a way around, and everything else.
    local keys = { { _("Home"), "home", nil, "i-home" }, { self.manga and _("Chapters") or _("Contents"), self.manga and "series" or "event", "ShowToc", "i-list" } }
    keys[#keys + 1] = { self.whole and _("Less") or _("More"), "whole", nil, self.whole and "i-minus" or "i-more" }
    local gap = px(14)
    local w = (W - 2 * M - (#keys - 1) * gap) / #keys
    for i, k in ipairs(keys) do self:button(k[1], M + (i - 1) * (w + gap), y + px(8), w, px(88), k[2], k[3], i == 1, k[4]) end
end

-- The light or its warmth: ten blocks, and its own name to switch it off and on again.
function BookMenu:lamp(y, name, icon, at, what)
    local x = self.M + px(196)
    self.strip[what] = y - px(6)
    self:icon(icon, self.M + px(20), y + px(38), 42, at > 0 and 0x22 or 0xAA)
    self:text(name, self.M + px(52), y + px(50), 34, { color = at == 0 and self.GREY, width = px(140) })
    self:steps(x, y + px(38), self.W - self.M - x, at, what)
    self:hit(0, y - px(12), self.M + px(186), ROW, "flip", what)
end

function BookMenu:compose()
    local W, M, ui = self.W, self.M, self.ui
    self.strip = {}
    self:bar()
    if not self.whole then return end
    local y, c, x = self.bar_high + px(6), ui.document.configurable or {}, M + px(196)
    local function label(text) self:text(text, M, y + px(50), 34, { color = self.GREY, width = px(180) }) end
    if Light.warms() then self:lamp(y, _("Warmth"), "i-warm", Light.warmth(), "warmth"); y = y + ROW end
    if self.flows then
        local second = M + px(640)
        label(_("Text"))
        self:pair(x, y, "i-minus", "i-plus", tostring(math.floor((c.font_size or 22) + 0.5)), "size", px(420))
        self:pair(second, y, "i-left", "i-right", (ui.font and ui.font.font_face or ""):gsub("^Noto ", ""), "face", W - M - second)
        y = y + ROW
        label(_("Lines"))
        self:pair(x, y, "i-minus", "i-plus", (c.line_spacing or 100) .. "%", "lines", px(420))
        self:text(_("Margins"), second, y + px(50), 34, { color = self.GREY })
        self:pair(second + px(150), y, "i-minus", "i-plus", tostring((c.h_page_margins or { 10 })[1]), "margins", W - M - second - px(150))
        y = y + ROW
    else
        label(_("Page"))
        self:chips(x, y + px(2), W - M - x, { { _("Whole"), "page" }, { _("Fill the width"), "pagewidth" }, { _("No edges"), "content" } }, ui.zooming and ui.zooming.zoom_mode, "zoom")
        y = y + ROW
        label(_("Darker"))
        local ink, list = tonumber(c.contrast) or 1, {}
        for i, v in ipairs(INKS) do list[i] = { i == 1 and _("Off") or tostring(i - 1), v } end
        self:chips(x, y + px(2), W - M - x, list, ink, "ink")
        y = y + ROW
        if self.manga then
            label(_("Letters"))
            local _ink, crisp = Picture.choice(self.manga.series)
            self:chips(x, y + px(2), W - M - x, { { _("As drawn"), 0 }, { _("Crisp"), 1 }, { _("Bold"), 2 } }, crisp, "crisp")
            y = y + ROW
            label(_("Turns"))
            self:chips(x, y + px(2), W - M - x, { { _("Right to left"), true }, { _("Left to right"), false } }, ui.view and ui.view.inverse_reading_order == true, "way")
            y = y + ROW
        end
    end
    if self.flows or self.manga then
        label(_("Top line"))
        self:chips(x, y + px(2), W - M - x, { { _("On"), true }, { _("Only the time"), false } }, Line.on(self.manga and "manga" or "books"), "line")
        y = y + ROW
    end
    local marked = ui.bookmark and Safe.call("the bookmark", function() return ui.view.dogear_visible end)
    local Sleep = require("tindle/sleep")
    local tools = {}
    local function tool(t) tools[#tools + 1] = t end
    if Zoom.can(ui) then tool{ "i-search", _("Zoom"), "zoomin" } end
    if self.flows then tool{ "i-search", _("Find"), "event", "ShowFulltextSearchInput" } end
    if ui.thumbnail then tool{ "i-grid", _("All pages"), "event", "ShowPageBrowser" } end
    tool{ "i-mark", marked and _("Remove bookmark") or _("Bookmark"), "event", "ToggleBookmark" }
    tool{ "i-list", _("Bookmarks"), "event", "ShowBookmark" }
    tool{ "i-night", _("Dark"), "event", "ToggleNightMode" }
    tool{ "i-wand", _("Clean screen"), "clean" }
    -- What the Kindle shows while it sleeps: the cover of what you're reading, or this very page.
    if Sleep.can() then tool{ "i-moon", _("Cover asleep"), "cover", nil, Sleep.covers() } end
    if self.manga then tool{ "i-picture", _("Wallpaper"), "wallpaper" } end
    local w = (W - 2 * M) / 4
    for i, t in ipairs(tools) do
        local tx, ty = M + ((i - 1) % 4 + 0.5) * w, y + math.floor((i - 1) / 4) * px(140)
        if t[5] then self:rect(tx - px(66), ty + px(6), px(132), px(74), self.PALE, 36) end
        self:icon(t[1], tx, ty + px(44), 54, 0x33)
        self:text(t[2], tx, ty + px(112), 28, { align = "center", bold = t[5], width = w - px(8) })
        self:hit(tx - w / 2, ty, w, px(136), t[3], t[4])
    end
    y = y + px(280)
    if self.flows then self:text(_("Use this look for new books"), M, y + px(56), 32, { color = self.GREY }); self:hit(0, y, W * 0.55, px(90), "always")
    elseif self.manga then self:text(_("Stays like this for the whole series"), M, y + px(56), 32, { color = self.GREY }) end
    self:text(_("KOReader's menu"), W - M, y + px(56), 32, { align = "right", color = self.GREY }); self:hit(W * 0.6, y, W * 0.4, px(90), "koreader")
end

function BookMenu:pair(x, y, less, more, now, what, wide)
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

-- How this series is shown. The next chapter starts the same way (App:prime).
function BookMenu:keep(name, value)
    if not self.manga then return end
    local way = {}
    for k, v in pairs(Store.settings["way:" .. self.manga.series] or {}) do way[k] = v end
    way[name] = value
    Store.put("s", "way:" .. self.manga.series, way)
    if name == "ink" or name == "crisp" then Prefs.share("manga", name, value) end -- what other series start with
    Store.save()
    Room.forget() -- the next chapter's first page was made the old way
    self.app.made = nil
end

-- The light was changed by a finger along the edge.
function BookMenu:lamps(what)
    local y = self.strip and self.strip[what]
    if y then self:refresh(0, y, self.W, px(100)) end
end

function BookMenu:tapped(what, arg, ges)
    if not self.ui.document then return self:shut() end -- the book closed underneath it
    local ui = self.ui
    local c = ui.document.configurable or {}
    if what == "home" then self:shut(); self.app:onTindleHome() return
    elseif what == "whole" then
        self:shut()
        UIManager:show(BookMenu:new{ app = self.app, ui = ui, whole = not self.whole })
        return
    elseif what == "series" then self:shut(); self.app:toSeries(self.manga) return
    elseif what == "clean" then
        self:shut()
        UIManager:nextTick(Safe.wrap("cleaning the screen", function() self.app:clean() end)) -- once this panel is gone
        return
    elseif what == "cover" then require("tindle/sleep").toggleCover(self.app)
    elseif what == "wallpaper" then
        self:shut()
        require("tindle/walls").keep(self.app, ui)
        return
    elseif what == "event" then
        if arg ~= "ToggleBookmark" and arg ~= "ToggleNightMode" then self:shut() end
        self:send(arg)
    elseif what == "leaf" then
        local to = (ui:getCurrentPage() or 1) + arg
        if to >= 1 and to <= ui.document:getPageCount() then self:send("GotoPage", to) end
    elseif what == "return" then self.app.was = nil; self:send("GotoPage", arg)
    elseif what == "zoomin" then
        self:shut()
        UIManager:show(Zoom:new{ app = self.app, ui = ui })
        return
    elseif what == "flip" then Light.flip(arg); what = arg
    elseif what == "goto" then
        local was = self.app.was -- where you were before you began to jump about
        if not was or (self.app.turns or 0) - was.turns >= 8 then self.app.was = { page = ui:getCurrentPage(), turns = self.app.turns or 0 } end
        if ui.link then ui.link:addCurrentLocationToStack() end
        local along = (ges.pos.x - arg.from) / arg.long * arg.max
        if arg.back then along = arg.max - along end
        self:send("GotoPage", 1 + math.max(0, math.min(arg.max, math.floor(along + 0.5))))
    elseif what == "chapter" then
        local other = self.app:sides()[arg]
        self:shut()
        if other then self.app:switchTo(other) end
        return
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
    elseif what == "zoom" then self:send("SetZoomMode", arg); self:keep("fit", arg)
    elseif what == "ink" then
        c.contrast = arg
        self:send("GammaUpdate", arg, true)
        self:keep("ink", arg)
    elseif what == "crisp" then
        self:keep("crisp", arg)
        Picture.put(ui.document, arg)
        UIManager:setDirty(ui.dialog or ui, "partial")
    elseif what == "way" then
        if arg == (ui.view.inverse_reading_order == true) then return end
        self:send("ToggleReadingOrder")
        self:keep("rtl", ui.view.inverse_reading_order == true)
    elseif what == "line" then
        Line.turn(self.app, ui, arg)
        Room.forget() -- the next chapter's first page was made for the other one
        self.app.made = nil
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
