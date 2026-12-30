-- A page made of rows: links, switches, steps and choices. Every settings page is one of these,
-- so they all look alike and none can run off the bottom of the screen.
local Page = require("tindle/page")
local _ = require("gettext")
local px = Page.px

local Rows = Page:extend{ place = "more", deep = true, title = "", from = 1 }

function Rows:rows() return {} end
function Rows:back() self.app:go("more") end
function Rows:crown() self:header(self.title, "more", 151, px(262), _("More"), { moon = { 0.72, 62, 36 } }) return px(274) end

local function tall(self, r)
    if r.head then return px(84) end
    if r.steps then return px(104) end
    if r.pick then return px(84) + self:chips(0, -9999, self.W - 2 * self.M - px(92), r.pick, nil, "") + px(26) end
    if r.bar then return px(150) end
    return r.note and px(134) or px(102)
end

function Rows:compose()
    local W, M, y = self.W, self.M, self:crown()
    local crown = self.hits
    local rows, bottom = self:rows(), self.H - Page.NAV - px(8)
    local last, used = #rows, y
    for i = self.from, #rows do
        used = used + tall(self, rows[i])
        if used > bottom - (i < #rows and px(64) or 0) then last = i - 1 break end
    end
    for i = #crown, 1, -1 do if crown[i].what == "" then table.remove(crown, i) end end -- measuring chips left some behind
    if last < self.from then last = self.from end
    for i = self.from, last do
        local r = rows[i]
        local h, x = tall(self, r), M + px(92)
        for j = #self.hits, 1, -1 do if self.hits[j].what == "" then table.remove(self.hits, j) end end
        if r.head then self:text(r.head, M, y + px(64), 44, { face = "display" })
        else
            local off = r.flip and r.steps() == 0
            if r.flip then self:rect(M, y + px(14), px(286), px(76), self.MIST, 30) end -- its name is the button
            if r.icon then self:icon(r.icon, M + px(r.flip and 46 or 30), y + px(r.steps and 52 or 48), r.flip and 48 or 54, off and 0xAA or 0x44) end
            local right = W - M
            if r.on ~= nil then self:switch(right - px(96), y + px(46), r.on); right = right - px(120) end
            if r.value then right = right - self:text(r.value, right, y + px(60), 34, { align = "right", color = self.GREY, width = W * 0.5 }) - px(24) end
            self:text(r.text, x, y + px(r.steps and 66 or 60), r.steps and 40 or 42, { width = r.steps and px(180) or right - x, color = off and self.GREY })
            if r.note then self:text(r.note, x, y + px(103), 30, { color = self.GREY, width = W - M - x }) end
            if r.go then self:hit(0, y, W, h, "do", r.go) end
            -- Its name on the left, the blocks beside it.
            if r.steps then r.strip = y; self:steps(M + px(310), y + px(52), W - 2 * M - px(310), r.steps(), i) end
            if r.flip then self:hit(0, y, M + px(288), h, "flip", r) end
            if r.pick then self:chips(x, y + px(88), W - M - x, r.pick, r.now, i) end
            if r.bar then
                local long = W - M - x
                self:rect(x, y + px(92), long, px(30), self.MIST, 15)
                self:rect(x, y + px(92), math.max(px(30), long * math.max(0, math.min(1, r.bar))), px(30), self.GREY, 15)
            end
        end
        y = y + h
    end
    self.shown, self.low = rows, y
    if last < #rows or self.from > 1 then
        self:text(last < #rows and _("More below") or _("Back to the top"), W / 2, bottom - px(12), 34, { align = "center", color = self.GREY })
        self:hit(W / 4, bottom - px(60), W / 2, px(68), "turn", last < #rows and last + 1 or 1)
    end
end

function Rows:tapped(what, arg)
    if what == "do" then arg(self)
    elseif what == "turn" then self.from = arg; self:refresh()
    elseif what == "flip" then require("tindle/light").flip(arg.flip); self:refresh(0, arg.strip, self.W, px(104))
    elseif type(what) == "number" and self.shown[what] then
        local r = self.shown[what]
        r.set(arg, self)
        if r.steps then self:refresh(0, r.strip, self.W, px(104)) -- only its own strip
        else self:refresh(0, px(262), self.W, self.H - Page.NAV - px(262)) end
    end
end
-- The light was changed by a finger along the edge.
function Rows:lamps(what)
    for _i, r in ipairs(self.shown or {}) do if r.flip == what and r.strip then return self:refresh(0, r.strip, self.W, px(104)) end end
end
function Rows:swiped(way)
    if way == "north" then for _i, h in ipairs(self.hits) do if h.what == "turn" and h.arg > 1 then self.from = h.arg; return self:refresh() end end
    elseif way == "south" and self.from > 1 then self.from = 1; self:refresh()
    elseif way == "east" and self.deep then self:back() end
end

return Rows
