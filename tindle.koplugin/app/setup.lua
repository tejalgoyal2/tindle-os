-- The pages behind More. Everything you'd otherwise have to look for in KOReader's own menus.
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Looks = require("tindle/looks")
local Page = require("tindle/page")
local Power = require("tindle/power")
local Prefs = require("tindle/prefs")
local Rows = require("tindle/rows")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local Sync = require("tindle/sync")
local _ = require("gettext")
local px = Page.px

local Setup = Rows:extend{ what = "reading" }
local TITLES = { reading = _("Reading"), calendar = _("Calendar"), sleep = _("Sleep"), system = _("System"), website = _("Your website"), power = _("Leave") }
local pages = {}

function Setup:setup() self.title = TITLES[self.what]; if self.what == "system" then self:measure() end end
function Setup:rows() return pages[self.what](self) end

local function flip(kind, name) return function(p) Prefs.set(kind, name, not Prefs.get(kind, name), p.app); p:refresh() end end

function pages.calendar(self)
    local trees = (Store.settings.calendar or {}).trees == true
    local rows = {
        { icon = "i-calendar", text = _("How it looks"), pick = Looks.list(), now = Looks.now(), set = function(v) Prefs.share("calendar", "look", v) end },
        { icon = "i-globe", text = _("More looks"), note = _("On your website, under My Kindle. Pick one there, then Sync.") },
    }
    if Looks.get().grows and not Looks.get().paper then rows[#rows + 1] = { icon = "i-habits", text = _("Trees on the calendar"), note = _("What you finish grows next to the day. Off keeps it clean."), on = trees, go = function(p) Prefs.share("calendar", "trees", not trees); p:refresh() end } end
    rows[#rows + 1] = { icon = "i-home", text = _("See it"), go = function() self.app:go("home") end }
    return rows
end

-- Sizes and margins new books start with. A book you've changed by hand keeps its own.
function pages.reading(self)
    local function save(name) return function(v) Prefs.set("reading", name, v, self.app) end end
    local function now(name) return Prefs.get("reading", name) end
    return {
        { icon = "i-size", text = _("Text size for new books"), pick = { { _("Small"), 20 }, { _("Medium"), 22 }, { _("Large"), 27 }, { _("Huge"), 33 } }, now = now("size"), set = save("size") },
        { icon = "i-list", text = _("Room between lines"), pick = { { _("Tight"), 90 }, { _("Normal"), 100 }, { _("Airy"), 120 } }, now = now("lines"), set = save("lines") },
        { icon = "i-book", text = _("Margins"), pick = { { _("Narrow"), 10 }, { _("Normal"), 20 }, { _("Wide"), 50 }, { _("Very wide"), 70 } }, now = now("margins"), set = save("margins") },
        { icon = "i-minus", text = _("Page number and time at the bottom"), on = now("footer"), go = flip("reading", "footer") },
        { icon = "i-refresh", text = _("Clean the screen every"), pick = { { _("page"), 1 }, { _("6 pages"), 6 }, { _("12 pages"), 12 }, { _("30 pages"), 30 } }, now = now("clean"), set = save("clean") },
        { icon = "i-words", text = _("Keep the words I look up"), note = _("They wait on your website, under Notes."), on = now("words"), go = flip("reading", "words") },
    }
end

function pages.sleep(self)
    local Sleep = require("tindle/sleep")
    return {
        { icon = "i-clock", text = _("Fall asleep after"), pick = { { _("5 min"), 300 }, { _("10 min"), 600 }, { _("15 min"), 900 }, { _("30 min"), 1800 }, { _("1 hour"), 3600 } }, now = Prefs.get("sleep", "after"), set = function(v) Prefs.set("sleep", "after", v, self.app) end },
        { icon = "i-moon", text = _("Show Tindle while asleep"), on = Prefs.get("sleep", "own"), go = flip("sleep", "own") },
        { icon = "d-star", text = _("Show"), pick = { { _("A bit of everything"), "mix" }, { _("My month"), "month" }, { _("Wallpapers"), "walls" }, { _("A line I marked"), "line" }, { _("My book"), "cover" } }, now = Sleep.wants().show or "mix",
          set = function(v) Prefs.share("sleep", "show", v); Sleep.prepare(true) end },
    }
end

function pages.website(self)
    local app, paired, status = self.app, Sync.paired(), self.app:status()
    local rows = {}
    if paired then
        rows[1] = { icon = "i-refresh", text = _("Sync now"), value = status, note = _("To-dos, books, wallpapers and new features. Also by itself, once a day."), go = function() app:update(true) end }
        rows[2] = { icon = "i-globe", text = _("Connected to"), value = Sync.settings().url:gsub("^https?://", "") }
    end
    rows[#rows + 1] = { icon = "i-plus", text = paired and _("Connect again") or _("Connect your website"), note = _("Get a code from the website's settings and type it here."), go = function() app:connect() end }
    rows[#rows + 1] = { icon = "i-wifi", text = _("Choose a Wi-Fi network"), go = function() app:networks() end }
    rows[#rows + 1] = { icon = "i-book", text = _("How everything works"), note = _("There's a guide on your website, under Guide.") }
    return rows
end

function pages.power(self)
    local app = self.app
    return {
        { icon = "i-moon", text = _("Sleep now"), go = function() UIManager:suspend() end },
        { icon = "i-refresh", text = _("Restart Tindle"), note = _("If something feels slow or stuck. Nothing is lost."), go = function() app:sure(_("Restart now? It takes a few seconds."), _("Restart"), function() UIManager:restartKOReader() end) end },
        { icon = "i-door", text = _("Leave for the Kindle's own screen"), note = _("For connecting it by USB."), go = function() app:leave() end },
        { icon = "i-power", text = _("Turn the Kindle off"), go = function() UIManager:askForPowerOff() end },
        { head = _("Under the hood") },
        { icon = "i-folder", text = _("Files"), note = _("Moving and deleting. The Tindle button there brings you back."), go = function() app:showFiles() end },
        { icon = "i-menu", text = _("KOReader's own menu"), note = _("Tindle runs on KOReader. Its rarer settings live here."), go = function() app:openMenu() end },
    }
end

-- System -----------------------------------------------------------------------------------

local function read(file) local f = io.open(file, "r"); if not f then return end; local t = f:read("*a"); f:close(); return t end
local function mb(kb) return kb >= 1048576 and string.format("%.1f GB", kb / 1048576) or math.floor(kb / 1024 + 0.5) .. " MB" end

-- Adding up folders is slow, so that happens in another process and the numbers drop in later.
local sizes
function Setup:measure()
    if sizes and os.time() - sizes.at < 600 then return end
    local ffiutil, Library, DataStorage = require("ffi/util"), require("tindle/library"), require("datastorage")
    local out = require("tindle/art").dir("tmp") .. "sizes" -- never in KOReader's cache folder: it keeps a list of what's there
    os.remove(out)
    local pid = ffiutil.runInSubProcess(function()
        local function du(dir) local p = io.popen("du -sk '" .. dir:gsub("'", "'\\''") .. "' 2>/dev/null"); local n = p and p:read("*n"); if p then p:close() end return n or 0 end
        local f = io.open(out .. ".tmp", "w")
        f:write(du(Library.home()), " ", du(DataStorage:getDataDir() .. "/tindle/ready"), " ", du(DataStorage:getDataDir() .. "/tindle"))
        f:close()
        os.rename(out .. ".tmp", out)
    end)
    if not pid then return end
    local tries = 0
    local function look()
        tries = tries + 1
        if not ffiutil.isSubProcessDone(pid) then
            if tries < 60 then Safe.later(1, "sizes", look) else ffiutil.terminateSubProcess(pid) end
            return
        end
        local a, b, c = (read(out) or ""):match("(%d+) (%d+) (%d+)")
        os.remove(out)
        if a then sizes = { at = os.time(), books = tonumber(a), ready = tonumber(b), tindle = tonumber(c) } end
        if a and self.bb then self:refresh() end
    end
    Safe.later(1, "sizes", look)
end

local function long(days)
    if days >= 1.5 then return math.floor(days + 0.5) .. " " .. _("days") end
    local hours = math.max(1, math.floor(days * 24 + 0.5))
    return hours .. " " .. (hours == 1 and _("hour") or _("hours"))
end

function pages.system(self)
    local rows, p = {}, Power.now()
    local function add(r) rows[#rows + 1] = r end
    add{ icon = "i-battery", text = _("Battery"), value = p.full .. "%" .. (p.charging and ", " .. _("charging") or ""), bar = p.full / 100 }
    add{ text = _("Lasts about"), value = p.days and long(p.days) .. " " .. _("the way you use it") or _("Still learning, look again tomorrow") }
    if p.hours then add{ text = _("Reading time left"), value = _("about") .. " " .. math.max(1, math.floor(p.hours + 0.5)) .. " " .. _("hours") } end
    local mem = read("/proc/meminfo") or ""
    local total, free = tonumber(mem:match("MemTotal:%s+(%d+)")), tonumber(mem:match("MemAvailable:%s+(%d+)") or mem:match("MemFree:%s+(%d+)"))
    if total and free then
        add{ icon = "i-chip", text = _("Memory"), value = mb(total - free) .. " " .. _("of") .. " " .. mb(total) .. " " .. _("in use"), bar = (total - free) / total }
        local own = tonumber((read("/proc/self/status") or ""):match("VmRSS:%s+(%d+)"))
        if own then add{ text = _("Of that, Tindle and KOReader"), value = mb(own) } end
    end
    local util, Library = require("util"), require("tindle/library")
    local ok, disk = pcall(util.diskUsage, Library.home())
    if ok and disk and disk.total and disk.total > 0 then
        add{ icon = "i-disk", text = _("Storage"), value = mb(disk.available / 1024) .. " " .. _("free of") .. " " .. mb(disk.total / 1024), bar = 1 - disk.available / disk.total }
    end
    add{ text = _("Your books"), value = sizes and mb(sizes.books) or _("Adding up") }
    add{ text = _("Pictures kept ready"), value = sizes and mb(sizes.ready) .. ", " .. _("tap to clear") or _("Adding up"), go = sizes and function(page)
        self.app:sure(_("Clear the pictures Tindle keeps ready? They're drawn again when needed."), _("Clear"), function()
            local dir = require("tindle/art").dir("ready")
            for name in require("libs/libkoreader-lfs").dir(dir) do if name:sub(1, 1) ~= "." then os.remove(dir .. name) end end
            sizes = nil
            page:measure()
            page:refresh()
        end)
    end }
    local load, heat, up = (read("/proc/loadavg") or ""):match("^([%d%.]+)"), tonumber(read("/sys/class/thermal/thermal_zone0/temp") or ""), tonumber((read("/proc/uptime") or ""):match("^([%d%.]+)"))
    if load then add{ icon = "i-clock", text = _("How busy it is"), value = tonumber(load) < 0.4 and _("Resting") or tonumber(load) < 1.2 and _("Working") or _("Working hard") } end
    if heat and heat > 1000 then add{ text = _("Temperature"), value = math.floor(heat / 1000 + 0.5) .. " °C" } end
    if up then add{ text = _("On since"), value = long(up / 86400) .. " " .. _("ago") } end
    add{ text = _("Kindle"), value = (Device.model or "") .. ", " .. Device.screen:getWidth() .. " × " .. Device.screen:getHeight() }
    return rows
end

return Setup
