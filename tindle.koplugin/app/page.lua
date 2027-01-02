-- A full-screen page: draw it once in compose(), remember what can be tapped. Every page wears
-- the same two things: a corner of the valley on top and the row of places along the bottom, so
-- there is always a way to everywhere. Sizes are given for a 1264-wide screen and scaled to the real one.
local Blitbuffer = require("ffi/blitbuffer")
local ffi = require("ffi")
local Device = require("device")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local logger = require("logger")
local on = require("tindle/on")
local Art = require("tindle/art")
local Clock = require("tindle/clock")
local Features = require("tindle/features")
local Light = require("tindle/light")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local _ = require("gettext")
local Screen = Device.screen

local Page = InputContainer:extend{
    covers_fullscreen = true, app = nil, place = nil, lift = 0,
    side = 0, -- 0 upright, 1 and 2 on a long side, 3 upside down, for the few pages that turn
    BLACK = Blitbuffer.COLOR_BLACK, WHITE = Blitbuffer.COLOR_WHITE,
    INK = Blitbuffer.Color8(0x22), GREY = Blitbuffer.Color8(0x66), PALE = Blitbuffer.Color8(0xBB), MIST = Blitbuffer.Color8(0xEE), DIM = Blitbuffer.Color8(0x55), SLATE = Blitbuffer.Color8(0x44),
}

-- Headings and numbers in Kaisei Tokumin, everything else in Zen Kaku Gothic New. KOReader looks
-- for fonts from its own fonts folder, so a full path has to climb out of there first.
local OURS = (on.dir:sub(1, 1) == "/" and ("../"):rep(24) .. on.dir:sub(2) or "../" .. on.dir) .. "/fonts/Tindle-"
local FACES = { regular = OURS .. "Text.ttf", bold = OURS .. "Bold.ttf", display = OURS .. "Display.ttf", read = OURS .. "Read.ttf" }
local unit = Screen:scaleBySize(1000) / 1000

function Page.px(n) return math.floor(n * math.min(Screen:getWidth(), Screen:getHeight()) / 1264 + 0.5) end
local px = Page.px
function Page.face(name, size) return Font:getFace(FACES[name] or name, math.max(1, px(size) / unit)) end

Page.NAV = px(118)
-- "14:05" the way you like to read it.
function Page.clock(t)
    local h, m = t:match("^(%d+):(%d+)")
    if not h or not G_reader_settings:isTrue("twelve_hour_clock") then return t end
    h = tonumber(h)
    return (h % 12 == 0 and 12 or h % 12) .. ":" .. m .. (h < 12 and " AM" or " PM")
end

function Page:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.W, self.H, self.M = self.dimen.w, self.dimen.h, px(48)
    if self.tall then -- a panel that slides over the bottom of what's there
        self.covers_fullscreen = false
        self.H = math.min(self.H, self.tall)
        self.lift = self.dimen.h - self.H
    end
    self.ges_events = {}
    for name, g in pairs{ Tap = "tap", Hold = "hold", Swipe = "swipe", Multiswipe = "multiswipe", TwoFingerSwipe = "two_finger_swipe" } do
        self.ges_events[name] = { GestureRange:new{ ges = g, range = self.dimen } }
    end
    if self.setup then self:setup() end
end

-- Turned -----------------------------------------------------------------------------------
-- A turned page is drawn the way you'll see it and then turned, so only this page turns: KOReader and every other
-- page stay as they are. What's drawn, tapped and swiped is said in the page's own numbers; these translate.
function Page:stand(side)
    self.side = side
    local w, h = self.dimen.w, self.dimen.h
    if side == 1 or side == 2 then self.W, self.H = h, w else self.W, self.H = w, h end
end
-- Where a point of the screen is on the page.
function Page:finger(x, y)
    if self.side == 1 then return self.W - 1 - y, x elseif self.side == 2 then return y, self.H - 1 - x
    elseif self.side == 3 then return self.W - 1 - x, self.H - 1 - y end
    return x, y
end
-- Where a part of the page is on the screen.
function Page:where(x, y, w, h)
    if self.side == 1 then return y, self.W - x - w, h, w elseif self.side == 2 then return self.H - y - h, x, h, w
    elseif self.side == 3 then return self.W - x - w, self.H - y - h, w, h end
    return x, y, w, h
end
-- The picture itself. On a long side its left edge goes to the bottom of the screen, or to the top.
function Page:turned(flat)
    local w, h, up = flat:getWidth(), flat:getHeight(), self.side == 1
    if self.side == 3 then -- upside down: the same shape, from the last dot to the first
        local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
        for y = 0, h - 1 do
            local line, to = ffi.cast("uint8_t *", flat:getPixelP(0, y)), ffi.cast("uint8_t *", out:getPixelP(0, h - 1 - y))
            for x = 0, w - 1 do to[w - 1 - x] = line[x] end
        end
        return out
    end
    local out, rows = Blitbuffer.new(h, w, Blitbuffer.TYPE_BB8), {}
    for y = 0, w - 1 do rows[y] = ffi.cast("uint8_t *", out:getPixelP(0, y)) end
    for y = 0, h - 1 do
        local line = ffi.cast("uint8_t *", flat:getPixelP(0, y))
        local x = up and y or h - 1 - y
        for along = 0, w - 1 do rows[up and w - 1 - along or along][x] = line[along] end
    end
    return out
end

function Page:text(str, x, base, size, opt)
    opt = opt or {}
    local w = TextWidget:new{ text = str, face = self.face(opt.face or opt.bold and "bold" or "regular", size), padding = 0,
        fgcolor = opt.color or self.INK, max_width = opt.width and math.max(1, math.floor(opt.width)) }
    local tw = w:getSize().w
    if opt.align == "right" then x = x - tw elseif opt.align == "center" then x = x - tw / 2 end
    if not opt.measure then w:paintTo(self.bb, math.floor(x), math.floor(base - w:getBaseline())) end
    w:free()
    return tw
end

function Page:para(str, x, y, width, size, opt)
    opt = opt or {}
    local w = TextBoxWidget:new{ text = str, face = self.face(opt.face or opt.bold and "bold" or "regular", size), width = math.floor(width),
        alignment = opt.align or "left", fgcolor = opt.clear and self.WHITE or opt.color or self.INK, bgcolor = opt.clear and self.BLACK or opt.back, line_height = opt.line or 0.35,
        height = opt.height, height_adjust = opt.height ~= nil, height_overflow_show_ellipsis = opt.height ~= nil }
    local h = w:getSize().h
    if not opt.measure then
        if opt.clear then -- over a picture: its letters only, as a stencil
            local own = Blitbuffer.new(w:getSize().w, h, Blitbuffer.TYPE_BB8)
            w:paintTo(own, 0, 0)
            self.bb:colorblitFrom(own, math.floor(x), math.floor(y), 0, 0, own:getWidth(), h, opt.color)
            own:free()
        else w:paintTo(self.bb, math.floor(x), math.floor(y)) end
    end
    w:free()
    return h
end

function Page:rect(x, y, w, h, color, radius)
    x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
    if radius then Scene.round(self.bb, x, y, w, h, px(radius), color.a) else self.bb:paintRect(x, y, w, h, color) end
end

function Page:frame(x, y, w, h, line, radius, color)
    Scene.round(self.bb, x, y, w, h, px(radius or 0), (color or self.INK).a, px(line))
end

function Page:button(label, x, y, w, h, what, arg, dark, icon)
    if dark then self:rect(x, y, w, h, self.SLATE, 28) else self:rect(x, y, w, h, self.MIST, 28) end
    local tw = self:text(label, 0, 0, 40, { measure = true, width = w - px(100) })
    local left = x + (w - tw - (icon and px(60) or 0)) / 2
    if icon then self:icon(icon, left + px(20), y + h / 2, 42, dark and 255 or 0x33) end
    self:text(label, left + (icon and px(60) or 0), y + h / 2 + px(14), 40, { color = dark and self.WHITE, width = w - px(100) })
    self:hit(x, y, w, h, what, arg)
end

function Page:hit(x, y, w, h, what, arg) self.hits[#self.hits + 1] = { x = x, y = y, w = w, h = h, what = what, arg = arg } end

-- A cover standing on its shelf; when a book has none, a plain one with its first letter.
function Page:cover(id, title, x, y, w, h, big)
    x, y, w, h = math.floor(x), math.floor(y), math.floor(w), math.floor(h)
    if id and Art.paint(self.bb, require("tindle/library").coverFile(id), x, y, w, h, 0) then
        self:frame(x, y, w, h, 1, 0, self.GREY)
        return true
    end
    self:rect(x, y, w, h, self.DIM)
    if big then self:para(title, x + w * 0.09, y + w * 0.1, w * 0.82, 34, { face = "display", color = self.WHITE, back = self.DIM, height = math.floor(h * 0.7), line = 0.2 })
    else self:text((title:match("^[%z\1-\127\194-\244][\128-\191]*") or ""):upper(), x + w / 2, y + h / 2 + px(16), 46, { face = "display", color = self.WHITE, align = "center" }) end
    return false
end

-- One of our own drawings, its middle at x, y.
function Page:icon(name, x, y, size, tone, light)
    size = px(size)
    return Scene.stand(self.bb, name, x, y + size / 2, size, tone or 0x22, light or 255)
end

-- The way back: an arrow and the name of the page you came from, top left, above this page's own name.
function Page:crumb(name)
    self:icon("i-left", self.M + px(12), px(58), 34, self.SKY.a)
    self:text(name, self.M + px(42), px(70), 36, { color = self.SKY })
    self:hit(0, 0, px(440), px(100), "back")
end

-- Top right on every page: how full the battery is, the time, and the way straight back into what
-- you're reading.
function Page:corner()
    local power, W, M, ink = Device:getPowerDevice(), self.W, self.M, self.SKY
    local full = tonumber(power:getCapacity()) or 0
    self:frame(W - M - px(46), px(41), px(40), px(24), 3, 6, ink)
    self:rect(W - M - px(5), px(47), px(5), px(12), ink)
    self:rect(W - M - px(40), px(47), px(28) * full / 100, px(12), ink)
    local x = W - M - px(56)
    x = x - self:text(full .. "%", x, px(64), 30, { align = "right", color = ink })
    self:hit(x - px(8), 0, W - x + px(8), px(100), "power")
    -- What's under the time is kept, so the next minute can be written without drawing the page again.
    local wide = math.floor(self:text(Page.clock("00:00"), 0, 0, 32, { bold = true, measure = true }) + px(8))
    x = math.floor(x - px(16) - wide)
    self.dial = { x = x, y = px(28), w = wide, h = px(50), under = Blitbuffer.new(wide, px(50), Blitbuffer.TYPE_BB8) }
    self.dial.under:blitFrom(self.bb, 0, 0, x, px(28), wide, px(50))
    self:hands()
    local busy = self.app:busy()
    if busy then self:text(busy, x - px(28), px(64), 32, { align = "right", color = ink, width = px(360) }) return end
    local book = self.app:currentBook()
    if not book then return end
    local label = (book.title:match("^(.-):%s") or book.title) .. (book.label and " " .. book.label or "")
    local tw = self:text(label, 0, 0, 32, { measure = true, width = px(300) })
    local w = tw + px(86)
    x = x - px(28) - w
    self:frame(x, px(24), w, px(58), 3, 29, ink)
    self:icon("i-book", x + px(38), px(53), 34, ink.a)
    self:text(label, x + px(64), px(64), 32, { color = ink, width = px(300) })
    self:hit(x - px(14), 0, w + px(22), px(100), "resume")
end

-- The time in the corner. It moves on by itself, once a minute while a page is up, and only its own
-- small spot on the screen changes.
function Page:hands()
    local d = self.dial
    self.bb:blitFrom(d.under, d.x, d.y, 0, 0, d.w, d.h)
    self:text(Page.clock(os.date("%H:%M")), d.x + d.w, px(64), 32, { align = "right", bold = true, color = self.SKY })
end
function Page:minute()
    self:still()
    if not self.place or self.tall then return end
    self.tock = Safe.later(61 - os.time() % 60, "the clock", function()
        self.tock = nil
        Clock.set()
        if self.bb and self.dial then
            local d = self.dial
            local x, y, w, h = self:where(d.x, d.y, d.w, d.h)
            if self.side == 0 then self:hands() else self:wipe() end
            local part = Geom:new{ x = x, y = y, w = w, h = h }
            UIManager:setDirty(self, function() return "ui", part end)
        end
        self:minute()
    end)
end
function Page:still() if self.tock then UIManager:unschedule(self.tock); self.tock = nil end end

-- Controls ---------------------------------------------------------------------------------

-- Ten blocks, with one less and one more at the ends. Every tap asks for a whole
-- level, and `what` is told which. Tapping the only filled block empties it.
function Page:steps(x, y, w, at, what)
    local gap, from, long = px(10), x + px(80), w - px(160)
    local block = (long - 9 * gap) / 10
    for n = 1, 10 do
        local bx = from + (n - 1) * (block + gap)
        self:rect(bx, y - px(18), block, px(36), n <= at and self.SLATE or self.PALE, 9)
        self:hit(bx - gap / 2, y - px(50), block + gap, px(100), what, n == 1 and at == 1 and 0 or n)
    end
    local plus = x + w - px(24)
    self:icon("i-minus", x + px(24), y, 40, 0x55)
    self:icon("i-plus", plus, y, 40, 0x55)
    self:hit(x - px(20), y - px(50), px(95), px(100), what, math.max(0, at - 1))
    self:hit(plus - px(43), y - px(50), px(43) + px(44), px(100), what, math.min(10, at + 1))
end

function Page:switch(x, y, yes)
    local w, h = px(96), px(54)
    self:rect(x, y - h / 2, w, h, yes and self.SLATE or self.PALE, 27)
    Scene.round(self.bb, yes and x + w - h + px(6) or x + px(6), y - h / 2 + px(6), h - px(12), h - px(12), h / 2, 255)
end

-- One of a few. Wraps onto as many lines as it needs; gives back how tall it was.
function Page:chips(x, y, w, list, now, what)
    local cx, cy, h = x, y, px(70)
    for _i, c in ipairs(list) do
        local cw = self:text(c[1], 0, 0, 34, { measure = true }) + px(48)
        if cx + cw > x + w and cx > x then cx, cy = x, cy + h + px(14) end
        local here = c[2] == now
        self:rect(cx, cy, cw, h, here and self.SLATE or self.MIST, 35)
        self:text(c[1], cx + px(24), cy + px(47), 34, { color = here and self.WHITE })
        self:hit(cx, cy - px(6), cw, h + px(12), what, c[2])
        cx = cx + cw + px(14)
    end
    return cy + h - y
end

-- Whoever stands on today, passing through another page.
function Page:traveller(land, along)
    local look, x = require("tindle/looks").get(land.look), land.W * along
    if look.today then look.today(self.bb, land, x, land.crests[#land.crests][math.floor(x)], 1) end
end

-- The top of every page is a corner of the same valley, under the same sky. Gives back the land,
-- so a page can stand something of its own on it.
function Page:land(h, name, seed, o)
    o = o or {}
    if o.moon and h < px(320) then o.moon = { 0.88, 172, 34 } end -- below the corner, right of the name
    local now = os.date("*t")
    local hour = require("tindle/looks").get().hours and Scene.hour(now.hour) or "day"
    local dark = hour == "night" or hour == "dusk"
    local land = { W = self.W, M = self.M, H = h, year = seed, look = require("tindle/looks").now(), month = 1, weeks = o.weeks or 2, first = h - px(o.low or 132), pitch = px(o.pitch or 58), hour = hour, tall = o.tall or 0.62, 
        cold = now.month > 10 or now.month < 4, day = 0, moon = dark and Scene.moon(os.time()) or nil, moon_x = o.moon and math.floor(self.W * o.moon[1]), moon_y = o.moon and px(o.moon[2]), moon_r = o.moon and px(o.moon[3]) }
    -- On a short header nothing may run through the page's name, so the land stays low, under it.
    if h < px(320) then land.first, land.weeks, land.tall = h - px(o.low and o.low > 140 and 84 or 42), 1, 0.2 end
    land.crests = Scene.paint(self.bb, land, name)
    self.SKY = Scene.ink(hour, land.look)
    return land
end
-- Stand a drawing on one of its hills, `along` from 0 to 1, if things grow in this look.
function Page:plant(land, name, along, size, week, tone, flip)
    if not require("tindle/looks").get(land.look).grows then return end
    local x = land.W * along
    Scene.stand(self.bb, name, x, land.crests[math.min(week or 9, #land.crests)][math.floor(x)] + px(5), px(size), tone or 0x4A, 250, flip)
end
function Page:header(title, name, seed, h, from, o)
    local land = self:land(h, name, seed, o)
    local room, size = self.W - 2 * self.M, from and 78 or 88
    if from then self:crumb(from) end
    while size > 48 and self:text(title, 0, 0, size, { face = "display", measure = true }) > room do size = size - 6 end
    self:text(title, self.M - px(3), px(from and 156 or 124), size, { face = "display", color = self.SKY, width = room })
    self:corner()
    return land
end
-- For a page that may live under More: where its way back goes, if it needs one.
function Page:via() return Features.underMore(self.place) and _("More") or nil end

-- The places along the bottom: a drawing and its name, with a soft patch under the one you're in.
function Page:places()
    local list, at = { { "home", _("Today") }, { "shelves", _("Library") } }, self.place
    if require("tindle/prefs").get("start", "page") == "shelves" then list[1], list[2] = list[2], list[1] end -- home comes first
    for _i, f in ipairs((Features.split())) do list[#list + 1] = f end
    list[#list + 1] = { "more", _("More") }
    if Features.underMore(at) then at = "more" end
    local y, w = self.H - Page.NAV, self.W / #list
    for i, p in ipairs(list) do
        local here, x = p[1] == at, (i - 0.5) * w
        if here then self:rect(x - px(62), y + px(2), px(124), px(66), Blitbuffer.Color8(0xDD), 33) end
        self:icon("i-" .. p[1], x, y + px(35), 50, here and 0x11 or 0x66)
        self:text(p[2], x, y + px(98), 27, { align = "center", bold = here, color = not here and self.GREY })
        self:hit((i - 1) * w, y, w, Page.NAV, "go", p[1])
    end
end

function Page:draw()
    self.bb = Blitbuffer.new(self.W, self.H, Blitbuffer.TYPE_BB8)
    self.bb:fill(self.WHITE)
    self.hits = {}
    if self.tall then -- its upper edge: a soft shadow, round corners, a handle
        self.bb:fill(self.MIST)
        Scene.round(self.bb, 0, px(4), self.W, self.H + px(60), px(40), 255)
        Scene.round(self.bb, (self.W - px(110)) / 2, px(20), px(110), px(9), px(4), 0xBB)
    end
    local ok, err = pcall(self.compose, self)
    if not ok then -- one broken page must never take the rest down with it
        self.broken = tostring(err)
        on.problem = (self.place or "page") .. ": " .. self.broken
        logger.err("Tindle:", on.problem)
        self.bb:fill(self.WHITE)
        self.hits, self.dial = {}, nil
        self:para(_("This page couldn't be drawn. Everything you've written down is safe. Sync from More; a fix may be waiting."), self.M, px(260), self.W - 2 * self.M, 46)
    end
    if self.place then self:places() end
    if self.side ~= 0 then
        local flat = self.bb
        self.bb = self:turned(flat)
        flat:free()
    end
end

-- KOReader calls these four itself, and would stop at the first error in them. So none gets out.
function Page:paintTo(bb, x, y)
    Safe.call("painting " .. (self.place or "a page"), function()
        if not self.bb then self:draw() end
        bb:blitFrom(self.bb, x, y + self.lift, 0, 0, self.bb:getWidth(), self.bb:getHeight())
    end)
end

-- Let go of the picture.
function Page:wipe()
    if self.bb then self.bb:free(); self.bb = nil end
    if self.dial then self.dial.under:free(); self.dial = nil end
end
-- Draw again. Naming the part that changed keeps the rest of the screen still.
function Page:refresh(x, y, w, h)
    self:wipe()
    x, y, w, h = self:where(x or 0, y or 0, w or self.W, h or self.H)
    local part = Geom:new{ x = math.floor(x), y = math.floor(y) + self.lift, w = math.floor(w), h = math.floor(h) }
    UIManager:setDirty(self, function() return "ui", part end)
end

function Page:onShow()
    local x, y, w, h = self:where(0, 0, self.W, self.H)
    local part = Geom:new{ x = x, y = y + self.lift, w = w, h = h }
    UIManager:setDirty(self, function() return self.tall and "ui" or "full", part end)
    self:minute()
    return true
end
function Page:onCloseWidget()
    self:still()
    self:wipe()
    if self.tall then
        local part = Geom:new{ x = 0, y = self.lift, w = self.W, h = self.H }
        UIManager:setDirty(nil, function() return "ui", part end)
    end
end
function Page:shut() UIManager:close(self) end
-- Wi-Fi or a sync has something new to say: only the corner changes.
function Page:refreshStatus() if self.place then self:refresh(self.W / 3, 0, self.W * 2 / 3, px(110)) end end

function Page:whatIsAt(ges)
    local x, y = self:finger(ges.pos.x, ges.pos.y - self.lift)
    for i = #(self.hits or {}), 1, -1 do
        local h = self.hits[i]
        if x >= h.x and x < h.x + h.w and y >= h.y and y < h.y + h.h then return h end
    end
end
-- A tap that goes wrong is noted for the website and forgotten here. KOReader itself would stop.
function Page:handleEvent(event)
    local ok, result = pcall(InputContainer.handleEvent, self, event)
    if ok then return result end
    on.problem = (self.place or "page") .. ": " .. tostring(result)
    logger.err("Tindle:", on.problem)
    return true
end
function Page:safely(fn, ...)
    if not fn then return end
    local ok, err = pcall(fn, self, ...)
    if not ok then on.problem = (self.place or "page") .. ": " .. tostring(err); logger.err("Tindle:", on.problem) end
end
function Page:onTap(_, ges)
    if self.tall and ges.pos.y < self.lift then self:shut() return true end
    local h = self:whatIsAt(ges)
    if not h then return true end
    if h.what == "back" then self:safely(self.back)
    elseif h.what == "resume" then self:safely(function() self.app:resume() end)
    elseif h.what == "power" then self:safely(function() self.app:go("setup", { what = "system" }) end)
    elseif h.what == "go" then if h.arg ~= self.place or self.deep then self:safely(function() self.app:go(h.arg) end) end
    else self:safely(self.tapped, h.what, h.arg, ges) end
    return true
end
function Page:onHold(_, ges)
    local h = self:whatIsAt(ges)
    if h then self:safely(self.held, h.what, h.arg) end
    return true
end
-- The same everywhere, and the same as KOReader has it inside a book: up or down along the left edge is the light,
-- along the right one its warmth, two fingers are the light as well, and a short slanted swipe cleans the screen.
-- Between the edges it's down from the top for More, up from the bottom for home, and to the right for back.
-- What's left over is for the page itself. A turned page reads the same swipes the way you hold it, all but the
-- light, which stays with the upright screen.
local SLANTED = { northeast = true, northwest = true, southeast = true, southwest = true }
local TURNED = { { north = "east", east = "south", south = "west", west = "north" }, { north = "west", west = "south", south = "east", east = "north" },
    { north = "south", south = "north", east = "west", west = "east" } }
function Page:onSwipe(_, ges)
    local side = self.side
    if side ~= 0 then
        local x, y = self:finger(ges.pos.x, ges.pos.y)
        ges = { pos = { x = x, y = y }, direction = TURNED[side][ges.direction] or ges.direction, distance = ges.distance }
    end
    local way, edge = ges.direction, side == 0 and Light.edge(ges) or nil
    if self.tall then
        if edge and (way == "north" or ges.pos.y < self.lift) then self:shine(edge, ges) elseif way == "south" then self:shut() end
        return true
    end
    if edge and Light.has() then self:shine(edge, ges)
    elseif SLANTED[way] and ges.distance and ges.distance <= Screen:scaleBySize(300) then UIManager:setDirty("all", "full")
    elseif way == "south" and ges.pos.y < self.H / 6 and self.place then if self.place ~= "more" or self.deep then self:safely(function() self.app:go("more") end) end
    elseif way == "north" and ges.pos.y > self.H - Page.NAV - px(40) and self.place then self:safely(function() self.app:home() end)
    elseif self.swiped then self:safely(self.swiped, way, ges)
    elseif way == "east" and (self.deep or self:via()) then self:safely(self.back) end
    return true
end
-- A finger seldom goes quite straight, and one that bends on its way is something else to KOReader: a gesture in
-- several parts. We have none of those, so it counts as where it went, unless it came back.
function Page:onMultiswipe(_, ges)
    if ges.direction and (ges.distance or 0) > Screen:getHeight() / 8 then return self:onSwipe(nil, ges) end
    return true
end
function Page:onTwoFingerSwipe(_, ges)
    if self.side == 0 and (ges.direction == "north" or ges.direction == "south") and Light.has() then self:shine("light", ges) end
    return true
end
-- A page that shows the light somewhere keeps up with the finger.
function Page:shine(what, ges)
    self:safely(function()
        if Light.along(what, ges.direction == "north", ges.distance) and self.lamps then self:lamps(what) end
    end)
end
function Page:back() if Features.underMore(self.place) then self.app:go("more") else self.app:home() end end

return Page
