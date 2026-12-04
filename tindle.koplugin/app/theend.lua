-- The last page of a book.
local Event = require("ui/event")
local Page = require("tindle/page")
local _ = require("gettext")
local px = Page.px

local TheEnd = Page:extend{ ui = nil, tall = 1 }

function TheEnd:init() self.tall = px(560); Page.init(self) end
function TheEnd:compose()
    local W, M = self.W, self.M
    self:icon("d-star", W / 2, px(110), 100, 0x55)
    self:text(_("The end."), W / 2, px(250), 76, { face = "display", align = "center" })
    self:button(_("Back to Tindle"), M, px(310), W - 2 * M, px(104), "home", nil, true, "i-home")
    local w = (W - 2 * M - px(24)) / 2
    self:button(_("Stay here"), M, px(434), w, px(92), "stay")
    self:button(_("Read it again"), M + w + px(24), px(434), w, px(92), "again")
end
function TheEnd:tapped(what)
    self:shut()
    if what == "home" then self.app:onTindleHome() elseif what == "again" then self.ui:handleEvent(Event:new("GoToBeginning")) end
end

return TheEnd
