-- The picture the Kindle will show the next time it falls asleep. Tap to put it away.
local Page = require("tindle/page")
local Sleep = require("tindle/sleep")
local _ = require("gettext")
local px = Page.px

local Peek = Page:extend{ file = nil }

function Peek:setup() Sleep.prepare(function(file) self.file = file; if self.bb then self:refresh() end end) end
function Peek:compose()
    if self.file and require("tindle/art").show(self.bb, self.file) then return end
    self:text(_("Drawing it"), self.W / 2, self.H / 2, 48, { align = "center", color = self.GREY })
end
function Peek:onTap() self:shut() return true end
function Peek:onSwipe() self:shut() return true end

return Peek
