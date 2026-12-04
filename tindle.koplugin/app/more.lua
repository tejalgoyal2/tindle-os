-- More: the light first, because that's what you reach for, then everything there is to set.
local UIManager = require("ui/uimanager")
local Light = require("tindle/light")
local Power = require("tindle/power")
local Rows = require("tindle/rows")
local Sync = require("tindle/sync")
local _ = require("gettext")
local px = Rows.px

local More = Rows:extend{ title = _("More"), deep = false }

function More:crown()
    local land = self:header(_("More"), "more", 151, px(262), nil, { moon = { 0.56, 62, 36 } })
    self:traveller(land, 0.7)
    -- Four things you'd want without looking for them.
    local tiles = {
        { "i-refresh", self.app:busy() or _("Sync"), function(p) p.app:update(true) end },
        { "i-wifi", self.app:wifiOn() and _("Wi-Fi on") or _("Wi-Fi off"), function(p) p.app:toggleWifi() end, self.app:wifiOn() },
        { "i-night", _("Dark"), function() Light.toggleNight() end, Light.night() },
        { "i-clock", _("Desk clock"), function(p) p.app:go("desk") end },
    }
    local gap = px(20)
    local w = (self.W - 2 * self.M - 3 * gap) / 4
    for i, t in ipairs(tiles) do
        local x, y = self.M + (i - 1) * (w + gap), px(282)
        self:rect(x, y, w, px(166), t[4] and self.SLATE or self.MIST, 34)
        self:icon(t[1], x + w / 2, y + px(62), 62, t[4] and 255 or 0x33)
        self:text(t[2], x + w / 2, y + px(134), 30, { align = "center", color = t[4] and self.WHITE, width = w - px(16) })
    end
    self.tiles = { w = w, gap = gap, list = tiles }
    return px(462)
end

function More:compose()
    Rows.compose(self)
    for i, t in ipairs(self.tiles.list) do self:hit(self.M + (i - 1) * (self.tiles.w + self.tiles.gap), px(282), self.tiles.w, px(166), "do", t[3]) end
end

function More:rows()
    local function open(what) return function(p) p.app:go("setup", { what = what }) end end
    local list, battery, status = {}, Power.now(), self.app:status()
    local function add(r) list[#list + 1] = r end
    if Light.has() then add{ icon = "i-light", text = _("Light"), slide = Light.get(), max = Light.max(), set = Light.set } end
    if Light.warms() then add{ icon = "i-warm", text = _("Warmth"), slide = Light.warmth(), max = 10, set = Light.setWarmth } end
    add{ icon = "i-calendar", text = _("Calendar"), note = _("How the month looks"), go = open("calendar") }
    add{ icon = "i-size", text = _("Reading"), note = _("Text, margins, page turns"), go = open("reading") }
    add{ icon = "i-moon", text = _("Sleep"), note = _("When it sleeps, and what it shows then"), go = open("sleep") }
    add{ icon = "i-battery", text = _("System"), value = battery.full .. "%", note = _("Battery, memory and storage"), go = open("system") }
    add{ icon = "i-globe", text = _("Your website"), value = Sync.paired() and (status and _("Synced") .. " " .. status) or _("Not connected"), note = Sync.paired() and Sync.settings().url:gsub("^https?://", "") or nil, go = open("website") }
    add{ icon = "i-power", text = _("Restart, turn off or leave"), go = open("power") }
    return list
end

function More:refreshStatus() self:refresh(0, px(270), self.W, px(190)) end

return More
