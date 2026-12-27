-- More: what you reach for first, then the pages that aren't in the bottom bar, the light, and a way
-- to everything there is to set. All of it on one screen.
local Facts = require("tindle/facts")
local Features = require("tindle/features")
local Library = require("tindle/library")
local Light = require("tindle/light")
local Looks = require("tindle/looks")
local Power = require("tindle/power")
local Rows = require("tindle/rows")
local Sleep = require("tindle/sleep")
local Sync = require("tindle/sync")
local _ = require("gettext")
local px = Rows.px

local More = Rows:extend{ title = _("More"), deep = false }
local TOP = px(282)

local function wifi(self)
    local on, busy = self.app:wifi()
    return on and (busy and _("Joining") or _("Wi-Fi on")) or busy and _("Turning off") or _("Wi-Fi off"), on
end

function More:tiles(list, y, h)
    local gap = px(16)
    local w = (self.W - 2 * self.M - (#list - 1) * gap) / #list
    for i, t in ipairs(list) do
        local x = self.M + (i - 1) * (w + gap)
        self:rect(x, y, w, h, t.on and self.SLATE or self.MIST, 34)
        self:icon(t.icon, x + w / 2, y + h * 0.38, 58, t.on and 255 or 0x33)
        self:text(t.text, x + w / 2, y + h - px(28), 30, { align = "center", color = t.on and self.WHITE, width = w - px(16) })
        self:hit(x, y, w, h, "do", t.go)
    end
end

function More:crown()
    local land = self:header(_("More"), "more", 151, px(262), nil, { moon = { 0.56, 62, 36 } })
    self:traveller(land, 0.7)
    local net, on = wifi(self)
    self:tiles({
        { icon = "i-refresh", text = self.app:busy() or _("Sync"), go = function(p) p.app:update(true) end },
        { icon = "i-wifi", text = net, on = on, go = function(p) p.app:toggleWifi() end },
        { icon = "i-night", text = _("Dark"), on = Light.night(), go = function() Light.toggleNight() end },
        { icon = "i-wand", text = _("Clean screen"), go = function(p) p.app:clean() end },
        { icon = "i-clock", text = _("Desk clock"), go = function(p) p.app:go("desk") end },
    }, TOP, px(158))
    local _bar, more = Features.split()
    if #more == 0 then return TOP + px(170) end
    local list = {}
    for i, f in ipairs(more) do list[i] = { icon = "i-" .. f[1], text = f[2], go = function(p) p.app:go(f[1]) end } end
    if #more <= 2 then -- one or two would be odd as tall blocks
        local w = (self.W - 2 * self.M - (#more - 1) * px(20)) / #more
        for i, t in ipairs(list) do self:button(t.text, self.M + (i - 1) * (w + px(20)), TOP + px(176), w, px(104), "do", t.go, false, t.icon) end
        return TOP + px(292)
    end
    self:tiles(list, TOP + px(176), px(146))
    return TOP + px(334)
end

function More:rows()
    local list = {}
    if Light.has() then list[#list + 1] = { icon = "i-light", text = _("Light"), steps = Light.get, set = Light.set, flip = "light" } end
    if Light.warms() then list[#list + 1] = { icon = "i-warm", text = _("Warmth"), steps = Light.warmth, set = Light.setWarmth, flip = "warmth" } end
    return list
end

function More:compose()
    Rows.compose(self)
    local function open(what) return function(p) p.app:go("setup", { what = what }) end end
    local battery, status, room, walls = Power.now(), self.app:status(), (Facts.disk()), #Sleep.walls()
    -- What you change now and then first, what you hardly ever need last.
    local cells = {
        { "i-size", _("Reading"), _("Top line, text, manga"), open("reading") },
        { "i-moon", _("Sleep and light"), _("Sleep picture, evenings"), open("screen") },
        { "i-picture", _("Wallpapers"), walls > 0 and walls .. " " .. _("on this Kindle") or _("None yet"), function(p) p.app:go("walls") end },
        { "i-home", _("Home and pages"), _("What Home opens, the bar"), open("features") },
        { "i-calendar", _("Calendar"), Looks.get().title or _("How it looks"), open("calendar") },
        { "i-wifi", _("Connection"), Sync.paired() and (status and _("Synced") .. " " .. status or _("Connected")) or _("No website yet"), open("wireless") },
        { "i-disk", _("Storage"), room and Library.big(room) .. " " .. _("free") or _("What takes up room"), open("storage") },
        { "i-chip", _("System"), _("Version") .. " " .. Facts.version() .. (battery.days and ", " .. math.max(1, math.floor(battery.days + 0.5)) .. " " .. _("days left") or ""), open("system") },
        { "i-power", _("Close or restart"), _("To use USB, or when something feels stuck. KOReader's files are here too."), open("power") },
    }
    local gap = px(14)
    local w, h, y = (self.W - 2 * self.M - gap) / 2, px(112), self.low + px(10)
    for i, c in ipairs(cells) do
        local x, cy, cw = self.M + (i - 1) % 2 * (w + gap), y + math.floor((i - 1) / 2) * (h + gap), i == #cells and i % 2 == 1 and self.W - 2 * self.M or w
        self:rect(x, cy, cw, h, self.MIST, 28)
        self:icon(c[1], x + px(56), cy + h / 2, 48, 0x44)
        self:text(c[2], x + px(108), cy + px(50), 37, { width = cw - px(124) })
        self:text(c[3], x + px(108), cy + px(89), 27, { color = self.GREY, width = cw - px(124) })
        self:hit(x, cy, cw, h, "do", c[4])
    end
end

function More:refreshStatus() self:refresh() end

return More
