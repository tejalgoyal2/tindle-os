-- The tags of one book or series: tap one to put it on or take it off, or make a new one.
local UIManager = require("ui/uimanager")
local Page = require("tindle/page")
local Tags = require("tindle/tags")
local _ = require("gettext")
local px = Page.px

local TagCard = Page:extend{ thing = nil, title = "" }

function TagCard:init() self.tall = px(760); Page.init(self) end

function TagCard:compose()
    local W, M, key = self.W, self.M, Tags.key(self.thing)
    self:text(_("Tags for"), M, px(96), 34, { color = self.GREY })
    self:text(self.title, M, px(160), 56, { face = "display", width = W - 2 * M })
    local x, y, all = M, px(206), Tags.all()
    for _i, name in ipairs(all) do
        local on = Tags.has(name, key)
        local w = self:text(name, 0, 0, 38, { measure = true }) + px(on and 108 or 60)
        if x + w > W - M then x, y = M, y + px(100) end
        if y > self.H - px(240) then break end
        self:rect(x, y, w, px(82), on and self.SLATE or self.MIST, 41)
        if on then self:icon("i-check", x + px(44), y + px(41), 34, 255) end
        self:text(name, x + px(on and 74 or 30), y + px(54), 38, { color = on and self.WHITE })
        self:hit(x, y - px(8), w, px(98), "flip", name)
        x = x + w + px(16)
    end
    if #all == 0 then self:para(_("A tag is a name of your own, like Study or Favourites. The library can then show only those."), M, y, W - 2 * M, 36, { color = self.GREY }) end
    local half = (W - 2 * M - px(24)) / 2
    self:button(_("New tag"), M, self.H - px(136), half, px(100), "new", nil, false, "i-plus")
    self:button(_("Done"), M + half + px(24), self.H - px(136), half, px(100), "done", nil, true, "i-check")
end

function TagCard:tapped(what, name)
    if what == "flip" then Tags.flip(name, Tags.key(self.thing)); self:refresh()
    elseif what == "done" then
        self:shut()
        self.app:tagged()
    else self:ask() end
end

function TagCard:ask()
    local dialog
    dialog = require("ui/widget/inputdialog"):new{ title = _("New tag"), buttons = { {
        { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
        { text = _("Add"), is_enter_default = true, callback = function()
            local name = Tags.clean(dialog:getInputText())
            UIManager:close(dialog)
            if name ~= "" and not Tags.has(name, Tags.key(self.thing)) then Tags.flip(name, Tags.key(self.thing)) end
            if self.bb then self:refresh() end
        end },
    } } }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

return TagCard
