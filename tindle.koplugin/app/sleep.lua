--[[
What the Kindle shows while it sleeps. Never a to-do: only pictures and lines from books.
  mix    a bit of everything      walls  your wallpapers      month  your month
  line   something you marked     cover  the book you're in
Each time it falls asleep it's another one's turn. The next picture is chosen the moment it sleeps and,
if it isn't there yet, drawn in another process after it wakes. So falling asleep is always instant.
]]
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Device = require("device")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local md5 = require("ffi/sha2").md5
local util = require("util")
local Art = require("tindle/art")
local Library = require("tindle/library")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px, Screen = Page.px, Device.screen

local Sleep = {}

function Sleep.wants() return Store.settings.sleep or { show = "mix" } end
-- Some Kindles show Amazon's own pictures whatever anybody wants: the ones sold with adverts.
function Sleep.can() return not Device:isKindle() or Device:supportsScreensaver() ~= false end

local function size() local w, h = Screen:getWidth(), Screen:getHeight() return math.min(w, h), math.max(w, h) end
local function canvas()
    local p = setmetatable({}, { __index = Page })
    p.W, p.H = size()
    p.M, p.hits = px(48), {}
    p.bb = Blitbuffer.new(p.W, p.H, Blitbuffer.TYPE_BB8)
    p.bb:fill(p.WHITE)
    return p
end

function Sleep.walls()
    local all = {}
    for name in lfs.dir(Art.dir("walls")) do if name:sub(1, 1) ~= "." and not name:match("%.%a+$") then all[#all + 1] = name end end
    table.sort(all)
    return all
end
-- The one you pinned, if it's here.
function Sleep.pinned()
    local want = Sleep.wants().wall
    if want then for _, name in ipairs(Sleep.walls()) do if name == want then return name end end end
end

-- Drawing them ------------------------------------------------------------------------------

-- This month over the whole screen. `sky` is how far down the weeks begin. The desk clock stands in
-- the same place, with `more` to say about it.
function Sleep.valley(p, name, sky, hour, more)
    local now = os.date("*t")
    local lead = os.date("*t", os.time{ year = now.year, month = now.month, day = 1, hour = 12 }).wday - 1
    local days = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local weeks = math.ceil((lead + days) / 7)
    hour = hour or Scene.hour(now.hour)
    local dark = hour == "night" or hour == "dusk"
    local Looks = require("tindle/looks")
    local look = "valley" -- the other looks are a page to write on; this is a place to be
    local land = { W = p.W, M = 0, H = p.H, look = look, lead = lead, days = days, year = now.year, month = now.month, weeks = weeks, first = sky, pitch = math.floor((p.H - sky - px(40)) / weeks), hour = hour, day = now.day, tall = 1.5,
        cold = now.month > 10 or now.month < 4, moon = dark and Scene.moon(os.time()) or nil, moon_x = math.floor(p.W * 0.76), moon_y = px(330), moon_r = px(96), size = 1.9 }
    for k, v in pairs(more or {}) do land[k] = v end
    land.crests = Scene.paint(p.bb, land, name)
    local col = p.W / 7
    for d = 1, days do
        local slot = lead + d - 1
        Scene.day(p.bb, land, string.format("%04d-%02d-%02d", now.year, now.month, d), slot % 7 * col, col, math.floor(slot / 7) + 1, true)
    end
    return land
end

local draw = {}

-- No "today" on it: the Kindle may sleep past midnight, and a wrong date is worse than none.
function draw.month(p)
    local look = require("tindle/looks").get()
    if look.asleep then look.asleep(p, os.date("*t")) return true end
    local land = Sleep.valley(p, "asleep", px(720), "night")
    local ink = Scene.ink(land.hour, land.look)
    p:text(os.date("%B"), px(64), px(230), 150, { face = "display", color = ink })
    p:text(os.date("%Y"), px(70), px(300), 48, { face = "display", color = ink })
    return true
end
function draw.walls(p, name) return Art.paint(p.bb, Art.dir("walls") .. name, 0, 0, p.W, p.H, 0.3) end
-- Out of the book itself, so it's as sharp as the screen. A cover you chose on the website is a small picture.
function draw.cover(p, from)
    local bb = from:sub(1, 1) ~= "/" and Art.open(Library.coverFile(from)) or from:sub(1, 1) == "/" and require("tindle/big").read(from)
    if not bb then return false end
    bb = Art.settle(Art.fill(bb, p.W, p.H, 0.3))
    p.bb:blitFrom(bb, 0, 0, 0, 0, p.W, p.H)
    bb:free()
    return true
end
function draw.line(p, id)
    local h = Store.highlights[id]
    local text = h.text:gsub("%s+", " ")
    local big = #text < 90 and 104 or #text < 180 and 84 or #text < 300 and 68 or 58
    local w, M = p.W - 2 * px(96), px(96)
    -- Written in the sky, with the land far below.
    local land = Page.land(p, p.H, "line", 173, { weeks = 3, low = 420, pitch = 150, tall = 1.3, moon = { 0.8, 210, 60 } })
    local ink = Scene.ink(land.hour, land.look)
    local tall = p:para(text, M, 0, w, big, { face = "read", line = 0.28, measure = true })
    local top = math.max(px(120), math.floor((p.H - px(560) - tall) * 0.6))
    p:para(text, M, top, w, big, { face = "read", line = 0.28, color = ink, clear = true })
    p:text(h.book or "", M, top + tall + px(110), 40, { bold = true, width = w, color = ink })
    if h.author then p:text(h.author, M, top + tall + px(160), 36, { color = ink, width = w }) end
    return true
end

-- Whose turn it is ----------------------------------------------------------------------------

-- What there is of each kind: what it's drawn from, and what its picture depends on.
local kinds = {}
function kinds.walls()
    local out, only = {}, Sleep.pinned()
    for _, name in ipairs(only and { only } or Sleep.walls()) do
        local a = lfs.attributes(Art.dir("walls") .. name) or {}
        out[#out + 1] = { "walls", name, (a.size or 0) .. "-" .. (a.modification or 0) }
    end
    return out
end
function kinds.month()
    local day, Looks = Store.today(), require("tindle/looks")
    local r = Store.reading[day] or {}
    return { { "month", "", table.concat({ require("tindle/on").n, Looks.now(), Looks.missing() and "x" or "", day, Store.score(day), (r.seconds or 0) >= 60 and "read" or "" }, "|") } }
end
function kinds.line()
    local out = {}
    for id, h in pairs(Store.highlights) do if not h.gone and h.text and #h.text >= 40 and #h.text <= 420 then out[#out + 1] = { "line", id, require("tindle/looks").now() } end end
    table.sort(out, function(a, b) return a[2] < b[2] end)
    return out
end
-- The book you're in. For a manga that's the cover of the volume, or the one you chose for the series.
function kinds.cover()
    local file = G_reader_settings:readSetting("lastfile")
    local item, own = file and Library.find(file), nil
    if item and item.shelf == "manga" then
        for _, s in ipairs(Library.scan().manga) do
            if s.name == item.series then
                local _id, chosen, opener = Library.front(s)
                item, own = opener, chosen and lfs.attributes(Library.coverFile(chosen), "mode") == "file" and chosen
            end
        end
    end
    if not item then return {} end
    return { { "cover", own or item.file, tostring(lfs.attributes(own and Library.coverFile(own) or item.file, "modification") or 0) } }
end

-- The card whose turn it is. When what you asked for isn't there (no wallpapers yet), it's your month.
function Sleep.card(turn)
    local show = Sleep.wants().show
    show = kinds[show] and { show } or { "walls", "month", "line" }
    local have = {}
    for _, name in ipairs(show) do local all = kinds[name](); if #all > 0 then have[#have + 1] = all end end
    if #have == 0 then have[1] = kinds.month() end
    local all = have[turn % #have + 1]
    local c = all[math.floor(turn / #have) % #all + 1]
    local w, h = size()
    return { kind = c[1], what = c[2], file = Art.dir("asleep") .. md5(table.concat(c, "|") .. "|" .. w .. "x" .. h):sub(1, 16) .. ".png" }
end
function Sleep.turn() return Store.file:readSetting("asleep_turn") or 0 end

local function here(file) return (lfs.attributes(file, "size") or 0) > 0 end
local function use(file) G_reader_settings:saveSetting("screensaver_document_cover", file) end

-- A wallpaper that has the screen's exact size was made for it (the website does that), so not one
-- pixel of it is touched.
local function exact(file, w, h)
    local f = io.open(file, "rb")
    if not f then return end
    local head = f:read(24)
    f:close()
    if not head or #head < 24 or head:sub(2, 4) ~= "PNG" then return end
    local function n(at) local a, b, c, d = head:byte(at, at + 3) return ((a * 256 + b) * 256 + c) * 256 + d end
    return n(17) == w and n(21) == h
end
-- The picture for a card. Whoever asks frees it.
function Sleep.draw(card)
    local p = canvas()
    if not draw[card.kind](p, card.what) then p.bb:fill(p.WHITE); draw.month(p) end
    return p.bb
end
function Sleep.render(card)
    local w, h = size()
    local from = card.kind == "walls" and Art.dir("walls") .. card.what
    if from and exact(from, w, h) then
        util.writeToFile(util.readFromFile(from, "rb"), card.file .. ".tmp")
        os.rename(card.file .. ".tmp", card.file)
        return
    end
    local bb = Sleep.draw(card)
    Art.save(bb, card.file)
    bb:free()
end

-- The last dozen stay, so wallpapers that take turns are only ever made once.
local function sweep(keep)
    local all, dir = {}, Art.dir("asleep")
    for name in lfs.dir(dir) do if name:sub(1, 1) ~= "." then all[#all + 1] = { dir .. name, lfs.attributes(dir .. name, "modification") or 0 } end end
    table.sort(all, function(a, b) return a[2] > b[2] end)
    for i = 25, #all do if all[i][1] ~= keep then os.remove(all[i][1]) end end
end

-- Falling asleep: the picture that's up now has had its turn. If the next one is ready it's put in
-- place at once, so even waking it for a second gets you another.
function Sleep.next()
    if Store.file:isFalse("sleep_screen") then return end
    Store.keep("asleep_turn", Sleep.turn() + 1)
    local card = Sleep.card(Sleep.turn())
    if here(card.file) then use(card.file) end
end

-- Have the picture whose turn it is ready. `done` hears when it is.
function Sleep.prepare(done)
    if Store.file:isFalse("sleep_screen") then return end
    if not Store.file:has("sleep_screen") then Sleep.turnOn() end
    if Sleep.busy then Sleep.again = done or true return end
    local card = Sleep.card(Sleep.turn())
    if here(card.file) then use(card.file); if type(done) == "function" then done(card.file) end return end
    local pid = ffiutil.runInSubProcess(function()
        local ok, err = pcall(Sleep.render, card)
        if not ok then logger.warn("Tindle sleep screen:", err) end
    end)
    if not pid then return end
    Sleep.busy = true
    local function poll()
        if not ffiutil.isSubProcessDone(pid) then Safe.later(0.7, "sleep picture", poll) return end
        Sleep.busy = false
        if here(card.file) then
            use(card.file)
            sweep(card.file)
            if type(done) == "function" then done(card.file) end
        end
        if Sleep.again then local d = Sleep.again; Sleep.again = nil; Sleep.prepare(d) end -- chosen anew meanwhile
    end
    Safe.later(0.7, "sleep picture", poll)
end

-- Is it the cover of what you're reading now? The reading bar switches that on, and back to what it was.
function Sleep.covers() return not Store.file:isFalse("sleep_screen") and Sleep.wants().show == "cover" end
function Sleep.toggleCover(app)
    local Prefs = require("tindle/prefs")
    if Sleep.covers() then Prefs.share("sleep", "show", Store.file:readSetting("asleep_before") or "mix")
    else
        if Sleep.wants().show ~= "cover" then Store.keep("asleep_before", Sleep.wants().show or "mix") end
        Prefs.share("sleep", "show", "cover")
        if not Prefs.get("sleep", "own") then Prefs.set("sleep", "own", true, app) end
    end
    Sleep.prepare()
end

-- Uses KOReader's own "show this picture" setting, and gives the old choice back when turned off.
local function ours(file) return type(file) == "string" and file:find("/tindle/asleep", 1, true) ~= nil end
function Sleep.turnOn()
    local s = G_reader_settings
    if not ours(s:readSetting("screensaver_document_cover")) then
        Store.file:saveSetting("old_sleep", { type = s:readSetting("screensaver_type"), cover = s:readSetting("screensaver_document_cover"), message = s:readSetting("screensaver_show_message") })
    end
    s:saveSetting("screensaver_type", "document_cover")
    local card = Sleep.card(Sleep.turn())
    if here(card.file) then use(card.file) end
    s:saveSetting("screensaver_show_message", false)
    Store.file:saveSetting("sleep_screen", true)
    Store.file:flush()
end
function Sleep.turnOff()
    local old, s = Store.file:readSetting("old_sleep") or {}, G_reader_settings
    s:saveSetting("screensaver_type", old.type or "disable")
    if old.cover then s:saveSetting("screensaver_document_cover", old.cover) else s:delSetting("screensaver_document_cover") end
    s:saveSetting("screensaver_show_message", old.message or false)
    Store.file:saveSetting("sleep_screen", false)
    Store.file:flush()
end

return Sleep
