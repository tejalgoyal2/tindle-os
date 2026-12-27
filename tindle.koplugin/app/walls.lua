-- The wallpapers on this Kindle: the ones from your website and the manga pages you kept. Tap one to see it
-- whole, to have it always, or to remove it. What's kept or removed here reaches the website with a sync.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local md5 = require("ffi/sha2").md5
local Art = require("tindle/art")
local Job = require("tindle/job")
local Library = require("tindle/library")
local Line = require("tindle/line")
local Page = require("tindle/page")
local Picture = require("tindle/picture")
local Prefs = require("tindle/prefs")
local Sleep = require("tindle/sleep")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Walls = Page:extend{ place = "more", deep = true, from = 1 }
local TOP, GAP, ACROSS, DOWN = px(368), px(24), 4, 3

-- Notes for the next sync: `walls_new` are here and not there yet, `walls_gone` the other way round.
local function note(which, id, value)
    local list = {}
    for k, v in pairs(Store.file:readSetting(which) or {}) do list[k] = v end
    list[id] = value
    Store.keep(which, list)
end

-- Keep the page that's open in `ui`. It's drawn anew for the whole screen, without the line on top.
function Walls.keep(app, ui)
    local w, h = Device.screen:getWidth(), Device.screen:getHeight()
    local W, H = math.min(w, h), math.max(w, h)
    local doc, leaf, state = ui.document, ui:getCurrentPage(), ui.view and ui.view.state or {}
    local item = Library.find(doc.file)
    local id = md5(table.concat({ doc.file, leaf, os.time() }, "|")):sub(1, 16)
    local file = Art.dir("walls") .. id
    Job.run("a wallpaper", function()
        local size = doc:getNativePageDimensions(leaf)
        local tile = Picture.draw(doc, leaf, Picture.snap(math.min(W / size.w, H / size.h)), state.gamma or 1, state.saturation or 1)
        local bb, tw, th = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8), math.min(W, tile.bb:getWidth()), math.min(H, tile.bb:getHeight())
        bb:fill(Blitbuffer.COLOR_WHITE)
        bb:blitFrom(tile.bb, math.floor((W - tw) / 2), math.floor((H - th) / 2), 0, 0, tw, th)
        local part = Art.dir("tmp") .. id
        Art.save(Art.settle(bb), part)
        return os.rename(part, file) and "yes" or ""
    end, function(ok)
        if ok then note("walls_new", id, (item and Line.name(item) or _("A page")) .. ", " .. _("page") .. " " .. leaf); Store.tidy() end
        app:tell(ok and _("Saved as a wallpaper. Find it under More, Wallpapers.") or _("This page couldn't be saved."))
    end)
end

function Walls.drop(id)
    os.remove(Art.dir("walls") .. id)
    local ready = Art.dir("ready")
    for name in lfs.dir(ready) do if name:sub(1, #id) == id then os.remove(ready .. name) end end
    if (Store.file:readSetting("walls_new") or {})[id] ~= nil then note("walls_new", id, nil) else note("walls_gone", id, true) end
    if Sleep.wants().wall == id then Prefs.share("sleep", "wall", nil) end
    Store.tidy()
    Sleep.prepare()
end

function Walls:compose()
    local W, M = self.W, self.M
    self:header(_("Wallpapers"), "more", 151, px(262), _("More"), { moon = { 0.72, 62, 36 } })
    local all, only, show = Sleep.walls(), Sleep.pinned(), Prefs.get("sleep", "own") and (Sleep.wants().show or "mix") or "off"
    local says = only and show == "walls" and _("While asleep: always the one with the frame.") or show == "walls" and _("While asleep: these take turns.")
        or show == "mix" and _("While asleep: these take turns with the other pictures.") or _("Not shown while asleep now. Change that in Sleep and light.")
    if #all == 0 then
        self:icon("d-plant", W / 2, px(560), 240, 0x55)
        self:para(_("No wallpapers yet. Add your own on the website, or keep a manga page: tap the bottom of the page, More, Wallpaper."), M + px(80), px(740), W - 2 * M - px(160), 42, { align = "center", color = self.GREY })
        return
    end
    self:text(#all .. " " .. (#all == 1 and _("wallpaper") or _("wallpapers")) .. ". " .. says, M, px(330), 34, { color = self.GREY, width = W - 2 * M })
    local per = ACROSS * DOWN
    if self.from > #all then self.from = 1 end
    local w = math.floor((W - 2 * M - (ACROSS - 1) * GAP) / ACROSS)
    local h, last, missing = math.floor(w * self.dimen.h / self.dimen.w), math.min(#all, self.from + per - 1), {}
    for i = self.from, last do
        local at = i - self.from
        local x, y, file = M + at % ACROSS * (w + GAP), TOP + math.floor(at / ACROSS) * (h + GAP), Art.dir("walls") .. all[i]
        if Art.has(file, w, h) then Art.paint(self.bb, file, x, y, w, h, 0.3)
        else self:rect(x, y, w, h, self.MIST); missing[#missing + 1] = file end
        self:frame(x, y, w, h, 2, 0, self.GREY)
        if all[i] == only and show == "walls" then
            self:frame(x - px(9), y - px(9), w + px(18), h + px(18), 6, 12)
            self:rect(x + w - px(62), y + h - px(62), px(50), px(50), self.INK, 25)
            self:icon("i-check", x + w - px(37), y + h - px(37), 34, 255)
        end
        self:hit(x - GAP / 2, y, w + GAP, h + GAP, "wall", all[i])
    end
    if #all > per then
        local y = self.H - Page.NAV - px(26)
        self:text(last < #all and _("More below") or _("Back to the first"), W / 2, y, 34, { align = "center", color = self.GREY })
        self:hit(W / 4, y - px(50), W / 2, px(76), "turn", last < #all and last + 1 or 1)
    end
    -- Making small ones out of big ones takes a while, so the page is up first. Each only once.
    if #missing > 0 and not self.asked then
        self.asked = true
        Job.run("small wallpapers", function()
            for _i, file in ipairs(missing) do pcall(function() local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8); Art.paint(bb, file, 0, 0, w, h, 0.3); bb:free() end) end
            return "yes"
        end, function() if self.bb then self:refresh(0, TOP - GAP, W, self.H - Page.NAV - TOP + GAP) end end)
    end
end

function Walls:look(id)
    local always = Sleep.pinned() == id and Sleep.wants().show == "walls"
    UIManager:show(require("tindle/front"):new{ app = self.app, crop = true, load = function(say) say(Art.dir("walls") .. id) end, keys = {
        { always and _("Let them take turns") or _("Always this one"), "i-moon", function(front)
            Prefs.share("sleep", "wall", not always and id or nil)
            if Sleep.wants().show ~= "walls" then Prefs.share("sleep", "show", "walls") end
            if not Prefs.get("sleep", "own") then Prefs.set("sleep", "own", true, self.app) end
            Sleep.prepare()
            front:shut()
            self:refresh()
        end },
        { _("Remove"), "i-bin", function(front)
            self.app:sure(_("Remove this wallpaper? It also goes from your website with the next sync."), _("Remove"), function()
                Walls.drop(id)
                front:shut()
                self:refresh()
            end)
        end },
    } })
end

function Walls:turn(to) self.from, self.asked = to, nil; self:refresh() end
function Walls:tapped(what, arg) if what == "turn" then self:turn(arg) else self:look(arg) end end
function Walls:swiped(way)
    local all, per = #Sleep.walls(), ACROSS * DOWN
    if (way == "north" or way == "west") and self.from + per <= all then self:turn(self.from + per)
    elseif (way == "south" or way == "east") and self.from > 1 then self:turn(math.max(1, self.from - per))
    elseif way == "east" then self:back() end
end
function Walls:back() self.app:go("more") end

return Walls
