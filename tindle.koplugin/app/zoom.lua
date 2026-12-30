--[[
A closer look at a page. Hold your finger where you want to look, or tap Zoom in the reading bar. In a
corner is the whole page, small, with a frame around the part you see: move the frame, or the page itself.
When it's in the way, swipe the small page towards another corner. It stays there until you move it again.
Only the part you see is drawn, straight from the file, so it's sharp and never more than one screenful.
]]
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local UIManager = require("ui/uimanager")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Zoom = Page:extend{ ui = nil, spot = nil }
local STEPS = { 1.5, 2, 3 }
local level = 2 -- stays how you left it
local MAP, KEY = px(300), px(110)

function Zoom.can(ui) return ui.paging ~= nil and ui.document ~= nil and ui.document.renderPage ~= nil and ui.view ~= nil end

local function within(v, low, high) return math.max(low, math.min(high, v)) end

function Zoom:setup()
    for name, ges in pairs{ Pan = "pan", PanRelease = "pan_release", HoldPan = "hold_pan", HoldRelease = "hold_release", Spread = "spread", Pinch = "pinch" } do
        self.ges_events[name] = { GestureRange:new{ ges = ges, range = self.dimen, rate = (ges == "pan" or ges == "hold_pan") and 5 or nil } }
    end
    self.doc, self.leaf = self.ui.document, self.ui:getCurrentPage()
    local size = self.doc:getNativePageDimensions(self.leaf)
    self.size = size
    self.fit = math.min(self.W / size.w, self.H / size.h)
    self.mapw = MAP
    self.maph = math.floor(MAP * size.h / size.w)
    -- Where to look, from 0 to 1 across the page and down it.
    local spot = self.spot
    local state, view = self.ui.view.state or {}, self.ui.view
    if spot and state.zoom and state.offset and view.visible_area and view.getSinglePagePosition then -- where the page really is, also below the line on top
        local on_page = view:getSinglePagePosition(spot)
        spot = { x = on_page.x / size.w, y = on_page.y / size.h }
    elseif spot then
        spot = { x = 0.5 + (spot.x - self.W / 2) / (size.w * self.fit), y = 0.5 + (spot.y - self.H / 2) / (size.h * self.fit) }
    else spot = { x = self.ui.view.inverse_reading_order and 1 or 0, y = 0 } end -- where the page begins
    self:aim(spot.x, spot.y)
    self.now = self.aimed
end

-- How big the page is at this zoom, and how much of it fits on the screen.
function Zoom:extent()
    local zoom = self.fit * STEPS[level]
    local w, h = math.floor(self.size.w * zoom), math.floor(self.size.h * zoom)
    return zoom, w, h, math.min(self.W, w), math.min(self.H, h)
end
-- Point the frame at a spot; it never leaves the page.
function Zoom:aim(x, y)
    local _zoom, w, h, vw, vh = self:extent()
    self.aimed = { x = within(x, vw / 2 / w, 1 - vw / 2 / w), y = within(y, vh / 2 / h, 1 - vh / 2 / h) }
end

-- Part of the page, in dots of the page at that zoom.
function Zoom:piece(x, y, w, h, zoom)
    local rect = Geom:new{ x = x / zoom, y = y / zoom, w = w / zoom, h = h / zoom }
    rect.scaled_rect = Geom:new{ x = x, y = y, w = w, h = h }
    local state = self.ui.view.state or {}
    local tile = require("document/document").renderPage(self.doc, self.leaf, rect, zoom, 0, state.gamma or 1, state.saturation or 1, true)
    return tile and tile.bb
end

function Zoom:compose()
    local zoom, w, h, vw, vh = self:extent()
    local x, y = math.floor(within(self.now.x * w - vw / 2, 0, w - vw)), math.floor(within(self.now.y * h - vh / 2, 0, h - vh))
    local part = self:piece(x, y, vw, vh, zoom)
    if part then self.bb:blitFrom(part, math.floor((self.W - vw) / 2), math.floor((self.H - vh) / 2), 0, 0, vw, vh) end
    if self.bare then return end

    -- The whole page, in the corner you gave it.
    local mw, mh, edge = self.mapw, self.maph, px(8)
    local right, top = Zoom.nook()
    local mx, my = right and self.W - mw - KEY - px(40) or px(28), top and px(36) or self.H - mh - px(36)
    self.map = { x = mx, y = my }
    self.box = { x = mx - edge, y = my - edge, w = mw + KEY + 2 * edge, h = mh + 2 * edge }
    self:rect(mx - edge, my - edge, mw + KEY + 2 * edge, mh + 2 * edge, self.WHITE, 14)
    self:frame(mx - edge, my - edge, mw + KEY + 2 * edge, mh + 2 * edge, 3, 14, self.GREY)
    local small = self:piece(0, 0, mw, mh, mw / self.size.w)
    if small then self.bb:blitFrom(small, mx, my, 0, 0, mw, mh) end
    local fw, fh = mw * vw / w, mh * vh / h
    local fx, fy = mx + self.aimed.x * mw - fw / 2, my + self.aimed.y * mh - fh / 2
    self:frame(fx, fy, fw, fh, 10, 0, self.WHITE)
    self:frame(fx + px(2), fy + px(2), fw - px(4), fh - px(4), 6, 0, self.BLACK)
    self:hit(mx, my, mw, mh, "map")
    -- Beside it: close, closer, further.
    local kx, tall = mx + mw + KEY / 2 + px(4), mh / 4
    local function key(n, icon, what, dim)
        self:icon(icon, kx, my + (n - 0.5) * tall, 46, dim and 0xBB or 0x22)
        self:hit(mx + mw, my + (n - 1) * tall, KEY + edge, tall, what)
    end
    key(1, "i-close", "close")
    key(2, "i-plus", "step", level == #STEPS); self.hits[#self.hits].arg = 1
    self:text(tostring(STEPS[level]) .. "×", kx, my + 2.5 * tall + px(12), 32, { align = "center", color = self.GREY })
    key(4, "i-minus", "step"); self.hits[#self.hits].arg = -1
end

-- Draw it again: all of it, or only the map while you're moving the frame.
function Zoom:show(how, x, y, w, h)
    if self.bb then self.bb:free(); self.bb = nil end
    local part = Geom:new{ x = math.floor(x or 0), y = math.floor(y or 0), w = math.floor(w or self.W), h = math.floor(h or self.H) }
    UIManager:setDirty(self, function() return how, part end)
end
function Zoom:onShow() self:show("partial") return true end
function Zoom:shut() UIManager:close(self, "partial") end

function Zoom:step(by)
    if level + by < 1 then return self:shut() end -- further than that is the page itself
    if level + by > #STEPS then return end
    level = level + by
    self:aim(self.aimed.x, self.aimed.y)
    self:settle()
end
-- The frame stands still: show what's in it.
function Zoom:settle()
    self.now, self.from = self.aimed, nil
    self:show("partial")
end

-- The corner the small page is in: is it on the right, and is it at the top?
function Zoom.nook()
    local c = Store.file:readSetting("zoom_corner")
    c = type(c) == "string" and c or "sw"
    return c:sub(2, 2) == "e", c:sub(1, 1) == "n"
end
-- How far outside the small page a finger is, in dots. Nothing when it's on it.
function Zoom:outside(pos)
    local b = self.box
    if not b then return math.huge end
    return math.max(0, b.x - pos.x, pos.x - b.x - b.w, b.y - pos.y, pos.y - b.y - b.h)
end
-- Was this a push on the small page, towards another corner? Then it goes there. A finger that only slips
-- over its edge while moving the frame doesn't count.
function Zoom:toss(from, to)
    if self.bare or not from or not to or self:outside(from) > 0 or self:outside(to) < px(70) then return false end
    local right, top = Zoom.nook()
    local dx, dy = to.x - from.x, to.y - from.y
    local far = math.max(math.abs(dx), math.abs(dy))
    if math.abs(dx) > far * 0.4 then right = dx > 0 end
    if math.abs(dy) > far * 0.4 then top = dy < 0 end
    Store.keep("zoom_corner", (top and "n" or "s") .. (right and "e" or "w"))
    self.aimed, self.from = self.now, nil -- what you were looking at stays
    self:show("ui")
    return true
end

function Zoom:onMap(pos)
    return self.map and not self.bare and pos.x >= self.map.x and pos.x < self.map.x + self.mapw and pos.y >= self.map.y and pos.y < self.map.y + self.maph
end
function Zoom:pointed(pos) self:aim((pos.x - self.map.x) / self.mapw, (pos.y - self.map.y) / self.maph) end
-- The page follows a finger that went this far.
function Zoom:pushed(dx, dy)
    local _zoom, w, h = self:extent()
    self:aim(self.now.x - dx / w, self.now.y - dy / h)
end

function Zoom:drag(ges)
    if not ges.pos then return end
    if not self.from then self.began = ges.start_pos; self.from = ges.start_pos and self:onMap(ges.start_pos) and "map" or "page" end
    local was = self.aimed
    if self.from == "map" then self:pointed(ges.pos)
    elseif ges.relative then self:pushed(ges.relative.x, ges.relative.y) end
    if self.map and not self.bare and (math.abs(was.x - self.aimed.x) > 0.01 or math.abs(was.y - self.aimed.y) > 0.01) then
        self:show("fast", self.map.x, self.map.y, self.mapw, self.maph)
    end
end
-- Let go. The last bit of the way may not have been told while moving.
function Zoom:drop(ges)
    if not self.from then return end
    if self:toss(self.began, ges.pos) then return end
    if self.from == "map" and ges.pos then self:pointed(ges.pos)
    elseif self.began and ges.pos then self:pushed(ges.pos.x - self.began.x, ges.pos.y - self.began.y) end
    self:settle()
end

local AWAY = { north = { 0, -1 }, south = { 0, 1 }, east = { 1, 0 }, west = { -1, 0 }, northeast = { 0.7, -0.7 }, northwest = { -0.7, -0.7 }, southeast = { 0.7, 0.7 }, southwest = { -0.7, 0.7 } }
function Zoom:fling(ges)
    local far, to = ges.distance or self.W / 2, ges.end_pos
    local way = AWAY[ges.direction]
    local reach = to or way and { x = ges.pos.x + way[1] * far, y = ges.pos.y + way[2] * far }
    if self:toss(ges.pos, reach) then return end
    if to and self:onMap(ges.pos) then self:pointed(to)
    elseif to then self:pushed(to.x - ges.pos.x, to.y - ges.pos.y)
    elseif way then self:pushed(way[1] * far, way[2] * far) end
    self:settle()
end

function Zoom:press(ges)
    if self.broken then return self:shut() end
    local h = self:whatIsAt(ges)
    if not h then self.bare = not self.bare; return self:show("ui") end -- the picture alone, and back
    if h.what == "close" then self:shut()
    elseif h.what == "step" then self:step(h.arg)
    else self:pointed(ges.pos); self:settle() end
end

-- Whatever a finger does ends here, not in the book underneath.
local function heard(fn) return function(self, _arg, ges) Safe.call("zoom", fn, self, ges); return true end end
Zoom.onTap = heard(Zoom.press)
Zoom.onHold = heard(function(self) self:shut() end)
Zoom.onSwipe = heard(Zoom.fling)
Zoom.onMultiswipe = heard(Zoom.fling) -- a quick drag that changed its mind on the way
Zoom.onPan = heard(Zoom.drag)
Zoom.onHoldPan = heard(Zoom.drag)
Zoom.onPanRelease = heard(Zoom.drop)
Zoom.onHoldRelease = heard(Zoom.drop)
Zoom.onSpread = heard(function(self) self:step(1) end)
Zoom.onPinch = heard(function(self) self:step(-1) end)

return Zoom
