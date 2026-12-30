--[[
What a page shows besides itself. The time is always there, in the top right corner. Around it there can be a
line along the top: the name, the page, the battery and how far you are. Switch it off and only the time stays.
In a manga the line is ours, and the page is made to fit below it, so it never covers anything. In a book the line
is KOReader's own, which the text makes room for, and without it the time is ours. A PDF only has the time.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local Clock = require("tindle/clock")
local Prefs = require("tindle/prefs")
local Safe = require("tindle/safe")

local Line = {}
Line.__index = Line
local DARK, PALE = Blitbuffer.Color8(0x33), Blitbuffer.Color8(0xBB)

-- "Blue Season, Chapter 12"
function Line.name(item) return item.series .. (item.label and ", " .. require("tindle/series").called(item) or "") end

-- Which kind the open one is, if it's one we draw on.
local function kind(ui)
    if not ui or not ui.document or not ui.view then return end
    return ui.view.tindle_name and "manga" or ui.rolling and "books" or ui.paging and "papers" or nil
end
-- Is the time ours to draw, or does KOReader's line have it?
local function ours(ui, what) return what ~= "books" or (ui.document.configurable or {}).status_line ~= 0 end
function Line.on(what) return Prefs.get("reading", what) ~= "off" end
-- How much of the top the line takes from a manga page.
function Line.high(ui) return Line.on("manga") and not (ui and ui.view and ui.view.page_scroll) and require("tindle/page").px(42) or 0 end

local function pen(bb)
    local Page = require("tindle/page")
    return setmetatable({ bb = bb }, { __index = Page }), Page.px, Page.clock(os.date("%H:%M"))
end
-- Where the time goes: the corner, or beside its fold when the page is marked.
local function edge(bb, ui, px)
    local fold = ui and ui.view and ui.view.dogear_visible and (ui.view.dogear and tonumber(ui.view.dogear.dogear_size) or px(80)) or 0
    return bb:getWidth() - fold - px(20)
end
-- The time on its bit of white. Gives back where it begins.
local function time(bb, ui)
    local p, px, now = pen(bb)
    local right = edge(bb, ui, px)
    local w = p:text(now, 0, 0, 25, { bold = true, measure = true })
    bb:paintRect(right - w - px(12), 0, w + px(32), px(35), Blitbuffer.COLOR_WHITE)
    p:text(now, right, px(28), 25, { align = "right", color = DARK, bold = true })
    return right - w - px(12), px(35)
end

local function strip(bb, it, ui)
    local p, px = pen(bb)
    local W, h, side = bb:getWidth(), px(42), px(22)
    bb:paintRect(0, 0, W, h, Blitbuffer.COLOR_WHITE)
    local right = time(bb, ui) - px(18)
    right = right - p:text((tonumber(Device:getPowerDevice():getCapacity()) or 0) .. "%", right, px(28), 25, { align = "right", color = DARK }) - px(30)
    right = right - p:text(it.page .. " / " .. it.count, right, px(28), 25, { align = "right", color = DARK }) - px(30)
    p:text(it.name, side, px(28), 25, { color = DARK, width = right - side })
    -- How far you are: dark is behind you.
    local long, thick = W - 2 * side, math.max(2, px(4))
    local far = math.floor(long * (it.count > 1 and (it.page - 1) / (it.count - 1) or 1) + 0.5)
    bb:paintRect(side, h - px(6), long, thick, PALE)
    bb:paintRect(it.back and side + long - far or side, h - px(6), far, thick, DARK)
end

function Line.draw(bb, it, ui)
    if it.page and it.count and Line.high(ui) > 0 then strip(bb, it, ui) else time(bb, ui) end
end

function Line:paintTo(bb)
    Safe.call("the line on a page", function()
        local ui = self.ui
        local what = kind(ui)
        if what == "manga" then Line.draw(bb, { name = ui.view.tindle_name, page = ui:getCurrentPage(), count = ui.document:getPageCount(), back = ui.view.inverse_reading_order }, ui)
        elseif what and ours(ui, what) then time(bb, ui) end
    end)
end

-- The time moves on while you read: once a minute, that small spot and nothing else. A book with KOReader's
-- line does this by itself.
local tock
function Line.still() if tock then UIManager:unschedule(tock); tock = nil end end
function Line.wait(ui)
    Line.still()
    tock = Safe.later(60.5 - os.time() % 60, "the time on a page", function()
        tock = nil
        local what = kind(ui)
        if not what then return end
        Clock.set()
        local top = UIManager:getTopmostVisibleWidget()
        if (top == ui or top == ui.dialog) and ours(ui, what) then
            local bb = Device.screen.bb
            local x, h = time(bb, ui)
            local part = Geom:new{ x = math.floor(x), y = 0, w = math.floor(bb:getWidth() - x), h = h }
            UIManager:setDirty(nil, function() return "ui", part end)
        end
        Line.wait(ui)
    end)
end

function Line.put(ui)
    if not (ui.view and ui.view.registerViewModule) then return end
    ui.view:registerViewModule("tindle_line", setmetatable({}, Line))
    Line.wait(ui)
end

-- Between KOReader and how it lays out a manga page: what the line takes, the page doesn't get.
function Line.under(ui)
    local view, zooming = ui.view, ui.zooming
    local function shorter(this, less, fn, ...)
        local dimen = this.dimen
        if less == 0 or not dimen then return fn(this, ...) end
        this.dimen = Geom:new{ x = dimen.x, y = dimen.y, w = dimen.w, h = dimen.h - less }
        local ok, a, b, c = pcall(fn, this, ...)
        this.dimen = dimen
        if not ok then error(a, 0) end
        return a, b, c
    end
    local zoom, lay = zooming.getZoom, view.recalculate
    zooming.getZoom = function(this, ...) return shorter(this, Line.high(ui), zoom, ...) end
    if not lay then return end
    view.recalculate = function(this, ...)
        local less = Line.high(ui)
        shorter(this, less, lay, ...)
        local at = this.state and this.state.offset
        if at and less > 0 then at.y = at.y + less end
    end
end

-- On or off for the page that's open right now.
function Line.turn(app, ui, yes)
    local what = kind(ui)
    if what ~= "manga" and what ~= "books" then return end
    Prefs.set("reading", what, yes and "top" or "off", app)
    if what == "books" then
        if ui.document.configurable then ui.document.configurable.status_line = yes and 0 or 1 end
        ui:handleEvent(Event:new("SetStatusLine", yes and 0 or 1))
    elseif ui.zooming and ui.zooming.setZoom then ui.zooming:setZoom() end
end

return Line
