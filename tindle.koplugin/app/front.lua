-- One picture over the whole screen: the cover of a book, or a wallpaper. The way back is top left, where
-- it always is, and what else you can do with it stands at the bottom.
local Art = require("tindle/art")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local _ = require("gettext")
local px = Page.px

-- `load` is told where to say which file to show. `keys` is a list of name, icon, what to do, and whether it's on.
local Front = Page:extend{ load = nil, keys = nil, file = nil, crop = false }

function Front:setup()
    self.load(function(file)
        self.file, self.failed = file, not file
        if self.bb then self:refresh() end
    end)
end

-- A button that can be read on any picture. Gives back how wide it is.
function Front:pill(label, icon, x, y, what, arg, on)
    local w = self:text(label, 0, 0, 36, { measure = true }) + px(112)
    self:rect(x - px(4), y - px(4), w + px(8), px(84), self.WHITE, 42)
    self:rect(x, y, w, px(76), on and self.PALE or self.WHITE, 38)
    self:frame(x, y, w, px(76), 4, 38)
    self:icon(icon, x + px(46), y + px(38), 38)
    self:text(label, x + px(78), y + px(51), 36)
    self:hit(x - px(16), y - px(16), w + px(32), px(108), what, arg)
    return w
end

function Front:compose()
    local W, H = self.W, self.H
    self:hit(0, 0, W, H, "back")
    local shown = self.file and (self.crop and Art.paint(self.bb, self.file, 0, 0, W, H, 0.3) or not self.crop and Art.show(self.bb, self.file))
    if not shown then self:text(self.failed and _("This one couldn't be opened.") or _("Drawing it"), W / 2, H / 2, 46, { align = "center", color = self.GREY }) end
    self:pill(_("Back"), "i-left", px(28), px(28), "back")
    local x = px(28)
    for i, k in ipairs(shown and self.keys or {}) do x = x + self:pill(k[1], k[2], x, H - px(110), "key", i, k[4]) + px(20) end
end

function Front:tapped(_what, i) Safe.call("a picture", self.keys[i][3], self) end
function Front:back() self:shut() end
function Front:swiped() self:shut() end

return Front
