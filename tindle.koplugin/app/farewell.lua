-- The last thing on the screen as Tindle closes. E-ink keeps it there until the Kindle's own software
-- has drawn something, which can take a while, so it says what's going on.
local Page = require("tindle/page")
local _ = require("gettext")
local px = Page.px

local Farewell = Page:extend{ again = false }

function Farewell:compose()
    local W = self.W
    self:icon("d-plane", W / 2, self.H * 0.4, 190, 0x33)
    self:text(self.again and _("Starting again") or _("See you soon"), W / 2, self.H * 0.4 + px(190), 76, { face = "display", align = "center" })
    self:text(self.again and _("A few seconds.") or os.getenv("STOP_FRAMEWORK") == "yes" and _("The Kindle's own screen starts up now. About a minute.") or _("The Kindle's own screen comes up in a moment."),
        W / 2, self.H * 0.4 + px(260), 38, { align = "center", color = self.GREY, width = W - 2 * self.M })
end

return Farewell
