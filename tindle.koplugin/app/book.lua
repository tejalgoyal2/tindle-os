-- A book taken off the shelf: its cover, how far you are, and what you can do with it.
local UIManager = require("ui/uimanager")
local Library = require("tindle/library")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Book = Page:extend{ item = nil, under = nil }

function Book:init() self.tall = px(720); Page.init(self) end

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
    self.app:fill({ item }, self)
    local x = M + cw + px(48)
    local room = W - M - x
    local title = rec.title or item.name
    local h = self:para(title, x, px(66), room, 52, { face = "display", height = px(200), line = 0.12 })
    local y = px(66) + h
    if rec.author then self:text(rec.author, x, y + px(40), 34, { color = self.GREY, width = room }); y = y + px(54) end
    local read = rec.read or 0
    y = math.max(y + px(30), px(330))
    self:rect(x, y, room, px(10), self.MIST, 5)
    if read > 0 then self:rect(x, y, math.max(px(10), room * read), px(10), self.SLATE, 5) end
    self:text((read > 0.97 and _("Finished") or read > 0 and math.floor(read * 100 + 0.5) .. "%" or _("Not started")) .. (rec.on and rec.on > 0 and ", " .. when(rec.on) or ""), x, y + px(58), 34, { color = self.GREY, width = room })
    self:button(read > 0.97 and _("Read it again") or read > 0 and _("Carry on reading") or _("Start reading"), x, px(446), room, px(104), "read", nil, true, "i-book")
    local w = (W - 2 * M - px(24)) / 2
    self:button(read > 0.97 and _("Mark as not read") or _("Mark as finished"), M, px(586), w, px(92), "mark", nil, false, "i-check")
    self:button(_("Remove"), M + w + px(24), px(586), w, px(92), "remove", nil, false, "i-close")
end

function Book:tapped(what)
    local item, app = self.item, self.app
    if what == "read" then self:shut(); app:openBook(item.file)
    elseif what == "mark" then
        local rec = {}
        for k, v in pairs(item.rec) do rec[k] = v end
        rec.read, rec.on = (rec.read or 0) > 0.97 and 0 or 1, os.time()
        Store.put("b", item.id, rec)
        Store.save()
        Library.forget()
        self:shut()
        app:go("shelves")
    elseif what == "remove" then
        app:sure(_("Delete this from the Kindle?") .. "\n\n" .. (item.rec.title or item.name), _("Delete"), function()
            self:shut()
            Library.remove(item)
            app:go("shelves")
        end)
    end
end

return Book
