-- Words you'll really use, and how to say them. A few new ones a day, each coming back less and
-- less often once you know it. Next to them, the sounds themselves, with where the tongue goes.
local json = require("json")
local on = require("tindle/on")
local util = require("util")
local Page = require("tindle/page")
local Store = require("tindle/store")
local _ = require("gettext")
local px = Page.px

local Words = Page:extend{ place = "words", tab = "today", from = 1, shown = false }
local WAIT = { 1, 3, 7, 16, 35, 90 } -- days until a word returns, longer each time you know it
local NEW_A_DAY = 5

local function data(name)
    local ok, list = pcall(json.decode, util.readFromFile(on.dir .. "/data/" .. name .. ".json") or "")
    return ok and type(list) == "table" and list or {}
end
function Words.deck()
    if not Words.list then
        Words.list, Words.by = data("words"), {}
        -- Words from your books join in only when you asked for them on the website.
        for id, w in pairs(Store.words) do if w.learn and not w.gone then table.insert(Words.list, 1, { w = w.word, id = id, like = w.before and (w.before .. " " .. w.word .. " " .. (w.after or "")) or nil }) end end
        for _i, w in ipairs(Words.list) do w.id = w.id or "say:" .. w.w; Words.by[w.id] = w end
    end
    return Words.list
end
function Words:onCloseWidget() Words.list, Words.by = nil, nil; Page.onCloseWidget(self) end

function Words.due()
    local today, old, new, started = Store.today(), {}, {}, 0
    for _i, w in ipairs(Words.deck()) do
        local s = Store.words[w.id] or {}
        if s.first == today then started = started + 1 end
        if not s.due then new[#new + 1] = w.id elseif s.due <= today then old[#old + 1] = w.id end
    end
    table.sort(old, function(a, b)
        local x, y = Store.words[a].at or 0, Store.words[b].at or 0
        if x == y then return a < b end
        return x < y
    end)
    for i = 1, math.min(#new, math.max(0, NEW_A_DAY - started)) do old[#old + 1] = new[i] end
    return old
end

function Words.answer(id, knew)
    local today, w = Store.today(), {}
    for k, v in pairs(Store.words[id] or { word = Words.by and Words.by[id] and Words.by[id].w or id:gsub("^say:", ""), deck = true }) do w[k] = v end
    w.first = w.first or today
    if knew then
        w.step = math.min((w.step or 0) + 1, #WAIT)
        w.due = Store.shift(today, WAIT[w.step])
    else w.step, w.due = 0, today end
    Store.put("w", id, w)
    if knew and #Words.due() == 0 then Store.autoDone("words", today) end
    Store.save()
end

-- "KUMF-ter-bul", with the loud beat dark and the rest soft.
function Words.said(page, say, x, y, size, room)
    local function long(sz) return page:text(say, 0, 0, sz, { bold = true, measure = true }) end
    while size > 34 and long(size) > room do size = size - 4 end
    for part in say:gmatch("[^%-%s]+[%-%s]*") do
        local loud = part:match("%u%u") or #part:gsub("%A", "") == 1 and part:match("%u")
        x = x + page:text(part, x, y, size, { bold = loud ~= nil, color = loud and page.INK or page.GREY })
    end
    return x
end

function Words:compose()
    self:header(_("Words"), "words", 113, px(262), self:via(), { moon = { 0.72, 62, 36 } })
    self:chips(self.M, px(276), self.W - 2 * self.M, { { _("Today"), "today" }, { _("Sounds"), "sounds" }, { _("All words"), "all" } }, self.tab, "tab")
    self[self.tab .. "Tab"](self, px(376), self.H - Page.NAV)
end

function Words:todayTab(y, bottom)
    local W, M = self.W, self.M
    local due = Words.due()
    if #due == 0 then
        local known = 0
        for _i, w in ipairs(Words.deck()) do if (Store.words[w.id] or {}).step and Store.words[w.id].step > 0 then known = known + 1 end end
        self:icon("d-star", W / 2, y + px(260), 220, 0x55)
        self:text(_("Done for today."), W / 2, y + px(460), 64, { face = "display", align = "center" })
        self:text(known .. " " .. _("of") .. " " .. #Words.deck() .. " " .. _("words so far"), W / 2, y + px(530), 38, { align = "center", color = self.GREY })
        self:button(_("Practise a sound"), W / 2 - px(260), y + px(600), px(520), px(104), "tab", "sounds", false, "i-sound")
        return
    end
    local w = Words.by[due[1]]
    self:text(#due .. " " .. _("to go"), W - M, y - px(50), 34, { align = "right", color = self.GREY })
    local size = 150
    while size > 60 and self:text(w.w, 0, 0, size, { face = "display", measure = true }) > W - 2 * M do size = size - 8 end
    self:text(w.w, M - px(4), y + px(170), size, { face = "display" })
    local bw, by = (W - 2 * M - px(24)) / 2, bottom - px(136)
    if not self.shown then
        self:text(_("How would you say it? Try it out loud first."), M, y + px(270), 40, { color = self.GREY })
        if w.like and not w.say then self:para("“" .. w.like .. "”", M, y + px(330), W - 2 * M, 46, { face = "read", height = px(420) }) end
        self:button(_("Show me"), M, by, W - 2 * M, px(112), "show", nil, true)
        self:hit(0, y, W, by - y - px(20), "show")
        return
    end
    y = y + px(268)
    if w.say then
        self:icon("i-sound", M + px(30), y - px(20), 56, 0x44)
        Words.said(self, w.say, M + px(84), y, 66, W - 2 * M - px(84))
        self:text(w.ipa or "", M + px(84), y + px(52), 36, { color = self.GREY })
        y = y + px(124)
    end
    if w.means then y = y + self:para(w.means:gsub("^%l", string.upper) .. ".", M, y, W - 2 * M, 46, { line = 0.25 }) + px(34) end
    if w.like then y = y + self:para("“" .. w.like .. "”", M, y, W - 2 * M, 48, { face = "read", line = 0.25, color = self.INK, height = not w.say and px(420) or nil }) + px(40) end
    if w.tip and y < by - px(200) then
        self:rect(M, y, W - 2 * M, px(40) + self:para(w.tip, 0, 0, W - 2 * M - px(130), 38, { measure = true, line = 0.25 }), self.MIST, 28)
        self:icon("i-bulb", M + px(50), y + px(46), 52, 0x33)
        self:para(w.tip, M + px(98), y + px(18), W - 2 * M - px(130), 38, { line = 0.25, back = self.MIST })
    end
    if not w.say then self:button(_("Look it up"), M, by - px(130), W - 2 * M, px(104), "look", w.w, false, "i-book") end
    self:button(_("Show me again"), M, by, bw, px(112), "answer", { w.id, false }, false, "i-refresh")
    self:button(_("Got it"), M + bw + px(24), by, bw, px(112), "answer", { w.id, true }, true, "i-check")
end

function Words:soundsTab(y, bottom)
    local list, W, M = data("sounds"), self.W, self.M
    local h, cols = px(178), 2
    local rows = math.floor((bottom - y - px(60)) / h)
    local per = rows * cols
    if self.from > #list then self.from = 1 end
    local w = (W - 2 * M - px(24)) / cols
    for i = self.from, math.min(#list, self.from + per - 1) do
        local s, n = list[i], i - self.from
        local x, cy = M + n % cols * (w + px(24)), y + math.floor(n / cols) * h
        self:rect(x, cy, w, h - px(18), self.MIST, 28)
        self:icon("m-" .. s.mouth, x + px(80), cy + px(80), 122, 0x33)
        self:para(s.name, x + px(158), cy + px(20), w - px(176), 36, { bold = true, height = px(84), line = 0.15, back = self.MIST })
        self:text(s.short, x + px(158), cy + px(136), 30, { color = self.GREY, width = w - px(176) })
        self:hit(x, cy, w, h - px(10), "sound", s.id)
    end
    self:pager(bottom, #list, per)
end

function Words:allTab(y, bottom)
    local list, W, M = Words.deck(), self.W, self.M
    local h = px(82)
    local per = math.floor((bottom - y - px(60)) / h)
    if self.from > #list then self.from = 1 end
    for i = self.from, math.min(#list, self.from + per - 1) do
        local w = list[i]
        local step = (Store.words[w.id] or {}).step or 0
        for k = 1, 3 do self:rect(M + (k - 1) * px(18), y + px(34), px(12), px(12), step >= k * 2 - 1 and self.SLATE or self.PALE, 6) end
        self:text(w.w, M + px(76), y + px(54), 44, { face = "display", width = px(520) })
        self:text(w.say or "", W - M, y + px(54), 34, { align = "right", color = self.GREY, width = px(520) })
        self:hit(0, y, W, h, "word", w.id)
        y = y + h
    end
    self:pager(bottom, #list, per)
end

function Words:pager(bottom, n, per)
    if n <= per then return end
    local at, pages = math.floor((self.from - 1) / per) + 1, math.ceil(n / per)
    self:text(at .. " " .. _("of") .. " " .. pages, self.W / 2, bottom - px(16), 34, { align = "center", color = self.GREY })
    self:icon("i-left", self.W / 2 - px(130), bottom - px(28), 40, at == 1 and 0xCC or 0x33)
    self:icon("i-right", self.W / 2 + px(130), bottom - px(28), 40, at == pages and 0xCC or 0x33)
    self:hit(0, bottom - px(66), self.W / 2, px(70), "turn", -per)
    self:hit(self.W / 2, bottom - px(66), self.W / 2, px(70), "turn", per)
    self.per, self.n = per, n
end

function Words:tapped(what, arg)
    if what == "tab" then self.tab, self.from, self.shown = arg, 1, false
    elseif what == "show" then self.shown = true
    elseif what == "answer" then Words.answer(arg[1], arg[2]); self.shown = false
    elseif what == "turn" then
        if self.from + arg < 1 or self.from + arg > self.n then return end
        self.from = self.from + arg
    elseif what == "look" then self.app.ui.dictionary:onLookupWord(arg, true) return
    elseif what == "sound" then self.app:go("sound", { id = arg, from = self.from }) return
    elseif what == "word" then
        require("ui/uimanager"):show(require("tindle/wordcard"):new{ app = self.app, word = Words.by[arg] })
        return
    end
    self:refresh(0, px(262), self.W, self.H - Page.NAV - px(262))
end
function Words:swiped(way)
    if self.tab == "today" or not self.per then return end
    if way == "west" then self:tapped("turn", self.per) elseif way == "east" then self:tapped("turn", -self.per) end
end

Words.data = data
return Words
