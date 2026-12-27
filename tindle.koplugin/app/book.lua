-- A book taken off the shelf: its cover, how far you are, and what you can do with it.
local UIManager = require("ui/uimanager")
local Library = require("tindle/library")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Book = Page:extend{ item = nil, series = nil }

-- `series` is given when it's one chapter of a manga.
function Book:init() self.tall = px(836); Page.init(self) end

local function when(t)
    local days = math.floor((os.time() - t) / 86400)
    return days < 1 and _("today") or days < 2 and _("yesterday") or days < 45 and days .. " " .. _("days ago") or os.date("%B %Y", t)
end

function Book:compose()
    local W, M, item = self.W, self.M, self.item
    local rec = item.rec
    local cw, ch = px(320), px(480)
    self:cover(item.id, rec.title or item.name, M, px(66), cw, ch, true)
    Scene.stroke(self.bb, { { M, px(66) }, { M + cw, px(67) }, { M + cw - px(1), px(66) + ch }, { M, px(65) + ch }, { M, px(66) } }, px(4), 0x22, 7, px(1.4))
    self:hit(M, px(66), cw, ch, "front")
    self.app:fill({ item }, self)
    local x = M + cw + px(48)
    local room = W - M - x
    local title = self.series and require("tindle/series").called(item) or rec.title or item.name
    local h = self:para(title, x, px(66), room, 52, { face = "display", height = px(200), line = 0.12 })
    local y = px(66) + h
    local by = self.series and self.series.name or rec.author
    if by then self:text(by, x, y + px(40), 34, { color = self.GREY, width = room }); y = y + px(54) end
    local read = rec.read or 0
    y = math.max(y + px(30), px(330))
    self:rect(x, y, room, px(10), self.MIST, 5)
    if read > 0 then self:rect(x, y, math.max(px(10), room * read), px(10), self.SLATE, 5) end
    self:text((read > 0.97 and _("Finished") or read > 0 and math.floor(read * 100 + 0.5) .. "%" or _("Not started")) .. (rec.on and rec.on > 0 and ", " .. when(rec.on) or "") .. ", " .. Library.big(Library.weight(item)), x, y + px(58), 34, { color = self.GREY, width = room })
    self:button(read > 0.97 and _("Read it again") or read > 0 and _("Carry on reading") or _("Start reading"), x, px(446), room, px(104), "read", nil, true, "i-book")
    local w = (W - 2 * M - px(24)) / 2
    self:button(read > 0.97 and _("Mark as not read") or _("Mark as finished"), M, px(586), w, px(92), "mark", nil, false, "i-check")
    if self.series then self:button(_("Read up to here"), M + w + px(24), px(586), w, px(92), "upto", nil, false, "i-check")
    else self:button(_("Tags"), M + w + px(24), px(586), w, px(92), "tags", nil, false, "i-tag") end
    -- Begun, but not now: back between the others. A chapter can carry the cover of its volume. The open one
    -- can't be taken away from under you.
    local both, open = self.series ~= nil or read > 0 and read <= 0.97, self.app.ui.document
    if self.series then self:button(rec.opens and _("Not a new volume") or _("Begins a volume"), M, px(700), w, px(92), "opens", not rec.opens, false, "i-shelves")
    elseif both then
        local later = Library.isLater(item)
        self:button(later and _("Put in Reading now") or _("Put back in To read"), M, px(700), w, px(92), "later", not later, false, later and "i-book" or "i-undo")
    end
    if open and open.file == item.file then self:text(_("This is the one you have open."), both and M + w + px(24) or M, px(756), 34, { color = self.GREY, width = both and w or W - 2 * M })
    else self:button(_("Remove from the Kindle"), both and M + w + px(24) or M, px(700), both and w or W - 2 * M, px(92), "remove", nil, false, "i-bin") end
end

-- Write down that it's read, or isn't.
local function mark(item, read, on)
    local rec = {}
    for k, v in pairs(item.rec) do rec[k] = v end
    rec.read, rec.on = read, on
    item.rec = rec
    Store.put("b", item.id, rec)
end
-- Back to where it was taken from, with everything counted again.
function Book:done()
    local name = self.series and self.series.name
    Library.forget()
    self:shut()
    if name then
        for _i, s in ipairs(Library.scan().manga) do
            if s.name == name then
                if self.app.ui.document then return self.app:over("series", { series = s }) end
                return self.app:go("series", { series = s })
            end
        end
    end
    self.app:go("shelves")
end

function Book:tapped(what, arg)
    local item, app = self.item, self.app
    if what == "read" then self:shut(); app:openBook(item.file)
    elseif what == "mark" then
        mark(item, (item.rec.read or 0) > 0.97 and 0 or 1, os.time())
        Store.save()
        self:done()
    elseif what == "upto" then -- this one and everything before it
        for _i, it in ipairs(self.series.items) do
            if (it.rec.read or 0) <= 0.97 then mark(it, 1, it.rec.on and it.rec.on > 0 and it.rec.on or os.time()) end
            if it.file == item.file then break end
        end
        Store.save()
        self:done()
    elseif what == "later" then Library.putOff(item, arg); self:done()
    elseif what == "opens" then Library.opens(item, arg); Store.save(); self:done()
    elseif what == "front" then app:showCover(item)
    elseif what == "tags" then
        self:shut()
        UIManager:show(require("tindle/tagcard"):new{ app = app, thing = item, title = item.rec.title or item.name })
    elseif what == "remove" then
        app:bin(self.series and self.series.name .. ", " .. require("tindle/series").called(item) or item.rec.title or item.name, function()
            Library.remove(item)
            self:done()
        end)
    end
end

return Book
