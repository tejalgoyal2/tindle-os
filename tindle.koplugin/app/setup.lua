-- The pages behind More. Everything you'd otherwise have to look for in KOReader's own menus.
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local Facts = require("tindle/facts")
local Features = require("tindle/features")
local Job = require("tindle/job")
local Lean = require("tindle/lean")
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
local TITLES = { reading = _("Reading"), calendar = _("Calendar"), screen = _("Screen and sleep"), features = _("What's on it"), wireless = _("Wi-Fi and Bluetooth"),
    system = _("System"), website = _("Your website"), power = _("Restart or leave") }
local pages = {}

function Setup:setup()
    self.title = TITLES[self.what]
    if self.what == "system" then self:measure() elseif self.what == "wireless" then self:bluetooth() end
end
function Setup:rows() return pages[self.what](self) end

local function flip(kind, name) return function(p) Prefs.set(kind, name, not Prefs.get(kind, name), p.app); p:refresh() end end

function pages.calendar(self)
    local trees = (Store.settings.calendar or {}).trees == true
    local rows = {
        { icon = "i-calendar", text = _("How it looks"), pick = Looks.list(), now = Looks.now(), set = function(v) Prefs.share("calendar", "look", v) end },
        { icon = "i-globe", text = _("More looks"), note = _("On your website, on the Kindle page. Pick one there, then Sync.") },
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
        { icon = "i-pencil", text = _("Darker text"), pick = { { _("Off"), 0 }, { _("A little"), 1 }, { _("More"), 2 }, { _("Most"), 3 } }, now = now("dark"), set = save("dark") },
        { icon = "i-list", text = _("Room between lines"), pick = { { _("Tight"), 90 }, { _("Normal"), 100 }, { _("Airy"), 120 } }, now = now("lines"), set = save("lines") },
        { icon = "i-book", text = _("Margins"), pick = { { _("Narrow"), 10 }, { _("Normal"), 20 }, { _("Wide"), 50 }, { _("Very wide"), 70 } }, now = now("margins"), set = save("margins") },
        { icon = "i-right", text = _("Tap to go forward in books"), pick = { { _("Right side"), "normal" }, { _("Left side"), "swapped" } }, now = now("sides"), set = save("sides") },
        { icon = "i-shelves", text = _("Manga pages turn"), pick = { { _("Right to left"), true }, { _("Left to right"), false } }, now = (Store.settings.manga or {}).rtl ~= false, set = function(v) Prefs.share("manga", "rtl", v) end },
        { icon = "i-minus", text = _("Page number at the bottom"), on = now("footer"), go = flip("reading", "footer") },
        { icon = "i-words", text = _("Keep the words I look up"), note = _("They wait on your website, under Notes."), on = now("words"), go = flip("reading", "words") },
    }
end

-- The screen while you use it, and while it sleeps.
function pages.screen(self)
    local Sleep, Light = require("tindle/sleep"), require("tindle/light")
    local light, rows = Store.settings.light or {}, {}
    local function add(r) rows[#rows + 1] = r end
    if Light.warms() then
        add{ icon = "i-warm", text = _("Warmer in the evening"), pick = { { _("Off"), 0 }, { "2", 2 }, { "4", 4 }, { "6", 6 }, { "8", 8 }, { "10", 10 } }, now = tonumber(light.evening) or 0, set = function(v) Prefs.share("light", "evening", v); Light.evening() end }
        if (tonumber(light.evening) or 0) > 0 then
            add{ icon = "i-clock", text = _("From"), pick = { { "18", 18 }, { "19", 19 }, { "20", 20 }, { "21", 21 }, { "22", 22 } }, now = light.from or 20, set = function(v) Prefs.share("light", "from", v); Light.evening() end }
        end
    end
    add{ icon = "i-refresh", text = _("Clean the screen every"), pick = { { _("page"), 1 }, { _("6 pages"), 6 }, { _("12 pages"), 12 }, { _("30 pages"), 30 } }, now = Prefs.get("reading", "clean"), set = function(v) Prefs.set("reading", "clean", v, self.app) end }
    add{ icon = "i-clock", text = _("24-hour clock"), on = Prefs.get("clock", "h24"), go = flip("clock", "h24") }
    add{ icon = "i-moon", text = _("Fall asleep after"), pick = { { _("5 min"), 300 }, { _("10 min"), 600 }, { _("15 min"), 900 }, { _("30 min"), 1800 }, { _("1 hour"), 3600 } }, now = Prefs.get("sleep", "after"), set = function(v) Prefs.set("sleep", "after", v, self.app) end }
    add{ icon = "i-home", text = _("Show Tindle while asleep"), on = Prefs.get("sleep", "own"), go = flip("sleep", "own") }
    add{ icon = "d-star", text = _("While asleep, show"), pick = { { _("A bit of everything"), "mix" }, { _("My month"), "month" }, { _("Wallpapers"), "walls" }, { _("A line I marked"), "line" }, { _("My book"), "cover" } }, now = Sleep.wants().show or "mix",
        set = function(v) Prefs.share("sleep", "show", v); Sleep.prepare(true) end }
    return rows
end

-- Which pages there are. The same choice is on the website.
function pages.features()
    local rows = {}
    local bar = (Features.split())
    for i, f in ipairs(Features.LIST) do
        local at, inbar = Features.where(f[1]), false
        for _i, b in ipairs(bar) do if b == f then inbar = true end end
        rows[i] = { icon = "i-" .. f[1], text = f[2], pick = { { _("Bottom bar"), "bar" }, { _("Under More"), "more" }, { _("Off"), "off" } }, now = at == "bar" and not inbar and "more" or at,
            set = function(v, p)
                if v == "bar" and #bar >= 3 and not inbar then
                    UIManager:show(require("ui/widget/infomessage"):new{ text = _("Three fit in the bar. Take one out first."), timeout = 3 })
                    return
                end
                Prefs.share("features", f[1], v)
                p:refresh()
            end }
    end
    return rows
end

-- Bluetooth belongs to the Kindle's own software. It's asked in another process, and when this Kindle
-- doesn't answer there is simply no switch.
local blue
function Setup:bluetooth(set)
    if not Device:isKindle() then return end
    Job.run("bluetooth", function()
        if set ~= nil then os.execute("lipc-set-prop com.lab126.btfd BTenable '" .. (set and "1:1" or "0:1") .. "' 2>/dev/null; sleep 2") end
        local p = io.popen("lipc-get-prop com.lab126.btfd BTstate 2>/dev/null")
        local text = p and p:read("*a") or ""
        if p then p:close() end
        return text:match("%d+")
    end, function(text)
        blue = text and tonumber(text)
        if self.bb and self.what == "wireless" then self:refresh() end
    end, 10)
end

function pages.wireless(self)
    local app = self.app
    local on, busy = app:wifi()
    local rows = {
        { icon = "i-wifi", text = _("Wi-Fi"), value = busy and (on and _("Joining") or _("Turning off")) or nil, note = _("Goes on by itself for a sync, and off again after."), on = on, go = function(p) p.app:toggleWifi() end },
        { icon = "i-search", text = _("Choose a Wi-Fi network"), go = function() app:networks() end },
    }
    if blue then
        rows[3] = { icon = "i-bluetooth", text = _("Bluetooth"), note = _("For Amazon's audiobooks and page-turner remotes. Off saves battery."), on = blue > 0, go = function(p) local yes = blue == 0; blue = yes and 1 or 0; p:refresh(); p:bluetooth(yes) end }
    else
        rows[3] = { icon = "i-bluetooth", text = _("Bluetooth"), note = _("This Kindle doesn't let Tindle switch it. Use the Kindle's own settings.") }
    end
    rows[4] = { icon = "i-sound", text = _("Sound"), note = _("The Kindle has no speaker. Words are spoken on your website.") }
    return rows
end

function pages.website(self)
    local app, paired, status = self.app, Sync.paired(), self.app:status()
    local rows = {}
    if paired then
        rows[1] = { icon = "i-refresh", text = _("Sync now"), value = status, note = _("To-dos, books, wallpapers and new features. Also by itself, once a day."), go = function() app:update(true) end }
        rows[2] = { icon = "i-globe", text = _("Connected to"), value = Sync.settings().url:gsub("^https?://", "") }
    end
    rows[#rows + 1] = { icon = "i-plus", text = paired and _("Connect again") or _("Connect your website"), note = _("Get a code from the website's settings and type it here."), go = function() app:connect() end }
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

local function mb(kb) return kb >= 1048576 and string.format("%.1f GB", kb / 1048576) or math.floor(kb / 1024 + 0.5) .. " MB" end

-- Adding up folders is slow, so that happens in another process and the numbers drop in later.
local sizes
function Setup:measure()
    if sizes and os.time() - sizes.at < 600 then return end
    local Library, DataStorage = require("tindle/library"), require("datastorage")
    Job.run("sizes", function()
        local function du(dir) local p = io.popen("du -sk '" .. dir:gsub("'", "'\\''") .. "' 2>/dev/null"); local n = p and p:read("*n"); if p then p:close() end return n or 0 end
        return du(Library.home()) .. " " .. du(DataStorage:getDataDir() .. "/tindle/ready")
    end, function(text)
        local a, b = (text or ""):match("(%d+) (%d+)")
        if a then sizes = { at = os.time(), books = tonumber(a), ready = tonumber(b) } end
        if a and self.bb then self:refresh() end
    end)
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
    local total, free, own = Facts.memory()
    if total and free then
        add{ icon = "i-chip", text = _("Memory"), value = mb((total - free) / 1024) .. " " .. _("of") .. " " .. mb(total / 1024) .. " " .. _("in use"), bar = (total - free) / total }
        if own then add{ text = _("Of that, Tindle and KOReader"), value = mb(own / 1024), note = _("The rest is the Kindle's own software.") } end
    end
    local lean = Lean.on()
    add{ text = _("Keep KOReader light"), value = lean and Lean.count() .. " " .. _("extras off") or nil, note = _("From the next start"), on = lean,
        go = function(page) Safe.call("extras", Lean.set, not lean); page:refresh() end }
    local room, size = Facts.disk()
    if room then
        add{ icon = "i-disk", text = _("Storage"), value = mb(room / 1024) .. " " .. _("free of") .. " " .. mb(size / 1024), bar = 1 - room / size }
        add{ text = _("Room for about"), value = math.floor(room / 1e7 / 10) * 10 .. " " .. _("more manga chapters") }
    end
    add{ text = _("Your books"), value = sizes and mb(sizes.books) or _("Adding up") }
    add{ text = _("Pages drawn ahead"), value = sizes and mb(sizes.ready) .. ", " .. _("tap to clear") or _("Adding up"), note = _("Backgrounds and covers made ready, so pages open at once."), go = sizes and function(page)
        self.app:sure(_("Clear what Tindle has drawn ahead? It's drawn again when needed, a little slower the first time."), _("Clear"), function()
            local dir = require("tindle/art").dir("ready")
            for name in require("libs/libkoreader-lfs").dir(dir) do if name:sub(1, 1) ~= "." then os.remove(dir .. name) end end
            sizes = nil
            page:measure()
            page:refresh()
        end)
    end }
    local load, heat, up = Facts.load(), Facts.temp(), Facts.on()
    if load then add{ icon = "i-clock", text = _("How busy it is"), value = load < 0.4 and _("Resting") or load < 1.2 and _("Working") or _("Working hard") } end
    if heat then add{ text = _("Temperature"), value = heat .. " °C" } end
    if up then add{ text = _("On since"), value = long(up / 86400) .. " " .. _("ago") } end
    add{ text = _("Kindle"), value = (Device.model or "") .. ", " .. Device.screen:getWidth() .. " × " .. Device.screen:getHeight() }
    return rows
end

return Setup
