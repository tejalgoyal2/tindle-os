--[[
What the Kindle shows while it sleeps. Never a to-do: only pictures and lines from books.
  month  the valley you grew      walls  your wallpapers
  cover  the book you're in       line   something you highlighted
  mix    a different one each day
It's drawn only when it would look different, in another process, so falling asleep is instant.
]]
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Screen = require("device").screen
local ffiutil = require("ffi/util")
local json = require("json")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local Art = require("tindle/art")
local Library = require("tindle/library")
local Page = require("tindle/page")
local Safe = require("tindle/safe")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local px = Page.px

local Sleep = {}

function Sleep.file() return DataStorage:getDataDir() .. "/tindle/asleep.png" end
function Sleep.wants() return Store.settings.sleep or { show = "mix" } end

local function canvas()
    local p = setmetatable({}, { __index = Page })
    p.W, p.H = math.min(Screen:getWidth(), Screen:getHeight()), math.max(Screen:getWidth(), Screen:getHeight())
    p.M, p.hits = px(48), {}
    p.bb = Blitbuffer.new(p.W, p.H, Blitbuffer.TYPE_BB8)
    p.bb:fill(p.WHITE)
    return p
end

local function walls()
    local all = {}
    for name in lfs.dir(Art.dir("walls")) do if name:sub(1, 1) ~= "." and not name:match("%.part$") then all[#all + 1] = name end end
    table.sort(all)
    return all
end

local draw = {}

-- This month's valley over the whole screen, with everything that grew in it. `sky` is how far
-- down the hills begin. The desk clock stands in the same place.
function Sleep.valley(p, name, sky)
    local now = os.date("*t")
    local lead = os.date("*t", os.time{ year = now.year, month = now.month, day = 1, hour = 12 }).wday - 1
    local days = os.date("*t", os.time{ year = now.year, month = now.month + 1, day = 0, hour = 12 }).day
    local weeks, hour = math.ceil((lead + days) / 7), Scene.hour(now.hour)
    local dark = hour == "night" or hour == "dusk"
    local Looks = require("tindle/looks")
    local look = Looks.get().paper and "valley" or Looks.now() -- a page of paper is no place to sleep
    local land = { W = p.W, M = 0, H = p.H, look = look, lead = lead, days = days, year = now.year, month = now.month, weeks = weeks, first = sky, pitch = math.floor((p.H - sky - px(40)) / weeks), hour = hour, day = now.day, tall = 1.5, melt = 1,
        cold = now.month > 10 or now.month < 4, moon = dark and Scene.moon(os.time()) or nil, moon_x = math.floor(p.W * 0.76), moon_y = px(name == "desk" and 680 or 330), moon_r = px(name == "desk" and 58 or 96), size = 1.9 }
    land.crests = Scene.paint(p.bb, land, name)
    local col = p.W / 7
    for d = 1, days do
        local slot = lead + d - 1
        Scene.day(p.bb, land, string.format("%04d-%02d-%02d", now.year, now.month, d), slot % 7 * col, col, math.floor(slot / 7) + 1, true)
    end
    return land
end

-- No "today" on it: the Kindle may sleep past midnight, and a wrong date is worse than none.
function draw.month(p)
    local land = Sleep.valley(p, "asleep", px(720))
    local ink = Scene.ink(land.hour, land.look)
    p:text(os.date("%B"), px(64), px(230), 150, { face = "display", color = ink })
    p:text(os.date("%Y"), px(70), px(300), 48, { face = "display", color = ink })
    return true
end

local function full(p, file) return Art.paint(p.bb, file, 0, 0, p.W, p.H, 0.3) end

function draw.walls(p, turn)
    local all = walls()
    if #all == 0 then return false end
    local pick = all[turn % #all + 1]
    for _, name in ipairs(all) do if name == Sleep.wants().wall then pick = name end end
    return full(p, Art.dir("walls") .. pick)
end

function draw.cover(p)
    local file = G_reader_settings:readSetting("lastfile")
    local item = file and Library.find(file)
    return item and full(p, Library.coverFile(item.id)) or false
end

function draw.line(p, turn)
    local all = {}
    for id, h in pairs(Store.highlights) do if not h.gone and #h.text >= 40 and #h.text <= 420 then all[#all + 1] = id end end
    if #all == 0 then return false end
    table.sort(all)
    local h = Store.highlights[all[turn % #all + 1]]
    local text = h.text:gsub("%s+", " ")
    local size = #text < 90 and 104 or #text < 180 and 84 or #text < 300 and 68 or 58
    local w, M = p.W - 2 * px(96), px(96)
    -- Written in the sky, with the valley far below.
    local land = Page.land(p, p.H, "line", 173, { weeks = 3, low = 420, pitch = 150, tall = 1.3, melt = 1, moon = { 0.8, 210, 60 } })
    local ink = Scene.ink(land.hour, land.look)
    local tall = p:para(text, M, 0, w, size, { face = "read", line = 0.28, measure = true })
    local top = math.max(px(120), math.floor((p.H - px(560) - tall) * 0.6))
    p:para(text, M, top, w, size, { face = "read", line = 0.28, color = ink, clear = true })
    p:text(h.book or "", M, top + tall + px(110), 40, { bold = true, width = w, color = ink })
    if h.author then p:text(h.author, M, top + tall + px(160), 36, { color = ink, width = w }) end
    return true
end

function Sleep.render(turn)
    local wants, p = Sleep.wants(), canvas()
    local order = wants.show == "cover" and { "cover", "month" } or { "month", "walls", "line" }
    if wants.show ~= "mix" then table.insert(order, 1, wants.show)
    else for _ = 1, turn % #order do table.insert(order, table.remove(order, 1)) end end
    for _, name in ipairs(order) do
        p.bb:fill(p.WHITE)
        if draw[name] and draw[name](p, math.floor(turn / (wants.show == "mix" and #order or 1))) then return p.bb end
    end
    return p.bb
end

-- What the picture depends on. While this stays the same, the one we have is still right.
local function reason()
    local wants, day = Sleep.wants(), Store.today()
    local done = Store.score(day)
    local r = Store.reading[day] or {}
    return table.concat({ require("tindle/on").n, require("tindle/looks").now(), day, done, Scene.hour(tonumber(os.date("%H"))), wants.show or "", wants.wall or "", table.concat(walls(), ","), tostring(r.id), (r.seconds or 0) >= 60 and "read" or "",
        G_reader_settings:readSetting("lastfile") or "" }, "|")
end

function Sleep.prepare(now)
    if Sleep.busy or Store.file:isFalse("sleep_screen") then return end
    if not Store.file:has("sleep_screen") then Sleep.turnOn() end
    local why = reason()
    if not now and Store.file:readSetting("asleep_for") == why and lfs.attributes(Sleep.file(), "mode") == "file" then return end
    local y, m, d = Store.parse(Store.today())
    local turn = math.floor(os.time{ year = y, month = m, day = d, hour = 12 } / 86400)
    local pid = ffiutil.runInSubProcess(function()
        local ok, err = pcall(function()
            Art.save(Sleep.render(turn), Sleep.file())
            -- While at it, the rest of today's skies, so opening Tindle this evening is quick too.
            for _, hour in ipairs(require("tindle/looks").get().paper and { "day" } or Scene.HOURS) do Scene.ready(require("tindle/home").view(Screen:getWidth(), y, m, hour), "today") end
        end)
        if not ok then logger.warn("Tindle sleep screen:", err) end
    end)
    if not pid then return end
    Sleep.busy = true
    local function poll()
        if not ffiutil.isSubProcessDone(pid) then Safe.later(1, "sleep picture", poll) return end
        Sleep.busy = false
        Store.keep("asleep_for", why)
    end
    Safe.later(1, "sleep picture", poll)
end

-- Uses KOReader's own "show this picture" setting, and gives the old choice back when turned off.
function Sleep.turnOn()
    if G_reader_settings:readSetting("screensaver_document_cover") ~= Sleep.file() then
        Store.file:saveSetting("old_sleep", { type = G_reader_settings:readSetting("screensaver_type"), cover = G_reader_settings:readSetting("screensaver_document_cover"),
            message = G_reader_settings:readSetting("screensaver_show_message") })
    end
    G_reader_settings:saveSetting("screensaver_type", "document_cover")
    G_reader_settings:saveSetting("screensaver_document_cover", Sleep.file())
    G_reader_settings:saveSetting("screensaver_show_message", false)
    Store.file:saveSetting("sleep_screen", true)
    Store.file:flush()
end
function Sleep.turnOff()
    local old = Store.file:readSetting("old_sleep") or {}
    G_reader_settings:saveSetting("screensaver_type", old.type or "disable")
    if old.cover then G_reader_settings:saveSetting("screensaver_document_cover", old.cover) else G_reader_settings:delSetting("screensaver_document_cover") end
    G_reader_settings:saveSetting("screensaver_show_message", old.message or false)
    Store.file:saveSetting("sleep_screen", false)
    Store.file:flush()
end

Sleep.walls = walls
return Sleep
