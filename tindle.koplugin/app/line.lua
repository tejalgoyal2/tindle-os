-- How far you are, as one thin line along the very bottom of a page: dark is behind you, pale is still
-- to come. It's part of the page, so it never refreshes by itself, and it follows a book that turns
-- from right to left.
local Blitbuffer = require("ffi/blitbuffer")
local Safe = require("tindle/safe")

local Line = {}
Line.__index = Line
local DARK, PALE = Blitbuffer.Color8(0x44), Blitbuffer.Color8(0xBB)

function Line.wanted() return G_reader_settings:nilOrTrue("tindle_line") end

-- Where you are, from 0 to 1.
function Line.along(ui)
    local now, all = ui:getCurrentPage(), ui.document:getPageCount()
    if not now or not all or all < 2 then return end
    return math.max(0, math.min(1, (now - 1) / (all - 1)))
end

function Line.draw(bb, x, y, along, back)
    if not Line.wanted() then return end
    local W, H = bb:getWidth(), bb:getHeight()
    local h = math.max(3, math.floor(math.min(W, H) / 1264 * 5 + 0.5))
    local far = math.floor(W * along + 0.5)
    bb:paintRect(x, y + H - h - 2, W, 2, Blitbuffer.COLOR_WHITE) -- keeps it apart from a dark drawing
    bb:paintRect(x, y + H - h, W, h, PALE)
    bb:paintRect(back and x + W - far or x, y + H - h, far, h, DARK)
end
function Line:paintTo(bb, x, y)
    Safe.call("the progress line", function()
        local ui = self.ui
        local along = ui and ui.document and Line.along(ui)
        if along then Line.draw(bb, x, y, along, ui.paging and ui.view and ui.view.inverse_reading_order) end
    end)
end

function Line.put(ui)
    if ui.view and ui.view.registerViewModule then ui.view:registerViewModule("tindle_line", setmetatable({}, Line)) end
end

return Line
