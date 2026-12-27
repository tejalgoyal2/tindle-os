-- What a manga page shows besides itself: one line along the top with its name, the time, the page and
-- the battery, just as KOReader gives a book. Or only the time and the page, small, in the bottom corner,
-- or nothing. It's part of the page, so it never refreshes by itself, and it follows a book that turns
-- from right to left.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Prefs = require("tindle/prefs")
local Safe = require("tindle/safe")

local Line = {}
Line.__index = Line
local DARK, PALE = Blitbuffer.Color8(0x33), Blitbuffer.Color8(0xBB)

-- "Blue Season, Chapter 12"
function Line.name(item) return item.series .. (item.label and ", " .. require("tindle/series").called(item) or "") end

local function pen(bb)
    local Page = require("tindle/page")
    return setmetatable({ bb = bb }, { __index = Page }), Page.px, Page.clock(os.date("%H:%M"))
end

function Line.strip(bb, x, y, it)
    local p, px, now = pen(bb)
    local W, h, side = bb:getWidth(), px(42), px(22)
    bb:paintRect(x, y, W, h, Blitbuffer.COLOR_WHITE)
    local full = tonumber(Device:getPowerDevice():getCapacity()) or 0
    local right = x + W - side
    right = right - p:text(full .. "%", right, y + px(28), 25, { align = "right", color = DARK }) - px(30)
    right = right - p:text(it.page .. " / " .. it.count, right, y + px(28), 25, { align = "right", color = DARK }) - px(30)
    right = right - p:text(now, right, y + px(28), 25, { align = "right", color = DARK, bold = true }) - px(30)
    p:text(it.name, x + side, y + px(28), 25, { color = DARK, width = right - x - side })
    -- How far you are: dark is behind you.
    local long, thick = W - 2 * side, math.max(2, px(4))
    local far = math.floor(long * (it.count > 1 and (it.page - 1) / (it.count - 1) or 1) + 0.5)
    bb:paintRect(x + side, y + h - px(6), long, thick, PALE)
    bb:paintRect(it.back and x + side + long - far or x + side, y + h - px(6), far, thick, DARK)
end

function Line.corner(bb, x, y, it)
    local p, px, now = pen(bb)
    local right, low, text = x + bb:getWidth(), y + bb:getHeight(), now .. "   " .. it.page .. "/" .. it.count
    local w, h = p:text(text, 0, 0, 24, { measure = true }) + px(14), px(34)
    bb:paintRect(right - w, low - h, w, h, Blitbuffer.COLOR_WHITE)
    p:text(text, right - px(7), low - px(9), 24, { align = "right", color = DARK })
end

function Line.draw(bb, x, y, it)
    local how = Prefs.get("reading", "manga")
    if not it.page or not it.count or how == "off" then return end
    if how == "small" then Line.corner(bb, x, y, it) else Line.strip(bb, x, y, it) end
end

function Line:paintTo(bb, x, y)
    Safe.call("the line on a page", function()
        local ui = self.ui
        local name = ui and ui.document and ui.view and ui.view.tindle_name -- only a manga has one
        if name then Line.draw(bb, x, y, { name = name, page = ui:getCurrentPage(), count = ui.document:getPageCount(), back = ui.view.inverse_reading_order }) end
    end)
end

function Line.put(ui)
    if ui.view and ui.view.registerViewModule then ui.view:registerViewModule("tindle_line", setmetatable({}, Line)) end
end

return Line
