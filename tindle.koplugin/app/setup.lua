-- The pages behind More. Everything you'd otherwise have to look for in KOReader's own menus, in as few
-- words as it takes.
local Device = require("device")
local UIManager = require("ui/uimanager")
local Facts = require("tindle/facts")
local Features = require("tindle/features")
local Job = require("tindle/job")
local Lean = require("tindle/lean")
local Library = require("tindle/library")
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
local TITLES = { calendar = _("Calendar"), reading = _("Reading"), screen = _("Sleep and light"), features = _("Pages"), wireless = _("Connection"),
    storage = _("Storage"), system = _("System"), power = _("Close or restart") }
local pages = {}

function Setup:setup()
    self.title = TITLES[self.what]
    if self.what == "storage" then self:measure() elseif self.what == "wireless" then self:bluetooth() end
end
function Setup:rows() return pages[self.what](self) end

local function flip(kind, name) return function(p) Prefs.set(kind, name, not Prefs.get(kind, name), p.app); p:refresh() end end

function pages.calendar(self)
    local trees = (Store.settings.calendar or {}).trees == true
    local rows = {
        { icon = "i-calendar", text = _("Look"), pick = Looks.list(), now = Looks.now(), set = function(v) Prefs.share("calendar", "look", v) end },
        { icon = "i-globe", text = _("More looks"), note = _("Pick one on your website, then Sync.") },
    }
    if Looks.get().grows and not Looks.get().paper then rows[#rows + 1] = { icon = "i-habits", text = _("Grow trees"), note = _("One for everything you finish."), on = trees, go = function(p) Prefs.share("calendar", "trees", not trees); p:refresh() end } end
    rows[#rows + 1] = { icon = "i-home", text = _("Show me"), go = function() self.app:go("home") end }
    return rows
end

function pages.reading(self)
    local function save(name) return function(v) Prefs.set("reading", name, v, self.app) end end
    local function now(name) return Prefs.get("reading", name) end
    return {
        { icon = "i-minus", text = _("Progress line"), note = _("A thin line at the bottom of every page."), on = now("line"), go = flip("reading", "line") },
        { icon = "i-page", text = _("Page number"), on = now("footer"), go = flip("reading", "footer") },
        { icon = "i-shelves", text = _("Manga turns"), pick = { { _("Right to left"), true }, { _("Left to right"), false } }, now = (Store.settings.manga or {}).rtl ~= false, set = function(v) Prefs.share("manga", "rtl", v) end },
        { icon = "i-right", text = _("Next page in books"), pick = { { _("Tap right"), "normal" }, { _("Tap left"), "swapped" } }, now = now("sides"), set = save("sides") },
        { head = _("New books") },
        { icon = "i-size", text = _("Text"), pick = { { _("Small"), 20 }, { _("Medium"), 22 }, { _("Large"), 27 }, { _("Huge"), 33 } }, now = now("size"), set = save("size") },
        { icon = "i-pencil", text = _("Darker text"), pick = { { _("Off"), 0 }, { _("A little"), 1 }, { _("More"), 2 }, { _("Most"), 3 } }, now = now("dark"), set = save("dark") },
        { icon = "i-list", text = _("Lines"), pick = { { _("Tight"), 90 }, { _("Normal"), 100 }, { _("Airy"), 120 } }, now = now("lines"), set = save("lines") },
        { icon = "i-book", text = _("Margins"), pick = { { _("Narrow"), 10 }, { _("Normal"), 20 }, { _("Wide"), 50 }, { _("Very wide"), 70 } }, now = now("margins"), set = save("margins") },
        { icon = "i-words", text = _("Save words I look up"), note = _("Find them on your website, under Notes."), on = now("words"), go = flip("reading", "words") },
    }
end

-- The screen while you use it, and while it sleeps.
function pages.screen(self)
    local Sleep, Light = require("tindle/sleep"), require("tindle/light")
    local light, rows, show = Store.settings.light or {}, {}, Sleep.wants().show or "mix"
    local function add(r) rows[#rows + 1] = r end
    if Sleep.can() then
        local pinned = Sleep.pinned()
        add{ icon = "i-moon", text = _("While asleep, show"), pick = { { _("Surprise me"), "mix" }, { _("Wallpapers"), "walls" }, { _("My month"), "month" }, { _("A line I marked"), "line" }, { _("My book"), "cover" } }, now = Prefs.get("sleep", "own") and show or nil,
            set = function(v) Prefs.share("sleep", "show", v); if not Prefs.get("sleep", "own") then Prefs.set("sleep", "own", true, self.app) end; Sleep.prepare() end }
        if show == "walls" and pinned then
            add{ icon = "i-refresh", text = _("Always the same one"), note = _("Off: they take turns, a new one each time."), on = true, go = function(p) Prefs.share("sleep", "wall", nil); Sleep.prepare(); p:refresh() end }
        else add{ text = _("See the next one"), note = _("It changes each time the Kindle falls asleep."), go = function(p) p.app:peek() end } end
    else add{ icon = "i-moon", text = _("While asleep"), note = _("This Kindle shows Amazon's adverts. Tindle can't change that.") } end
    add{ icon = "i-clock", text = _("Fall asleep after"), pick = { { _("5 min"), 300 }, { _("10 min"), 600 }, { _("15 min"), 900 }, { _("30 min"), 1800 }, { _("1 hour"), 3600 } }, now = Prefs.get("sleep", "after"), set = function(v) Prefs.set("sleep", "after", v, self.app) end }
    if Light.warms() then
        add{ icon = "i-warm", text = _("Warmer in the evening"), pick = { { _("Off"), 0 }, { "2", 2 }, { "4", 4 }, { "6", 6 }, { "8", 8 }, { "10", 10 } }, now = tonumber(light.evening) or 0, set = function(v) Prefs.share("light", "evening", v); Light.evening() end }
        if (tonumber(light.evening) or 0) > 0 then
            add{ text = _("From"), pick = { { Page.clock("18:00"), 18 }, { Page.clock("19:00"), 19 }, { Page.clock("20:00"), 20 }, { Page.clock("21:00"), 21 }, { Page.clock("22:00"), 22 } }, now = light.from or 20, set = function(v) Prefs.share("light", "from", v); Light.evening() end }
        end
    end
    add{ icon = "i-refresh", text = _("Clean the screen every"), pick = { { _("page"), 1 }, { _("6 pages"), 6 }, { _("12 pages"), 12 }, { _("30 pages"), 30 } }, now = Prefs.get("reading", "clean"), set = function(v) Prefs.set("reading", "clean", v, self.app) end }
    add{ icon = "i-calendar", text = _("24-hour clock"), on = Prefs.get("clock", "h24"), go = flip("clock", "h24") }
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
    local app, paired, status = self.app, Sync.paired(), self.app:status()
    local up, busy = app:wifi()
    local rows = {}
    local function add(r) rows[#rows + 1] = r end
    add{ icon = "i-wifi", text = _("Wi-Fi"), value = busy and (up and _("Joining") or _("Turning off")) or nil, note = _("Turns on for a sync, then off again."), on = up, go = function(p) p.app:toggleWifi() end }
    add{ icon = "i-search", text = _("Choose a network"), go = function() app:networks() end }
    if paired then
        add{ icon = "i-refresh", text = _("Sync now"), value = status, note = _("Also happens once a day by itself."), go = function() app:update(true) end }
        add{ icon = "i-globe", text = _("Website"), value = Sync.settings().url:gsub("^https?://", "") }
    end
    add{ icon = "i-plus", text = paired and _("Connect another website") or _("Connect your website"), note = _("Its Settings show a code. Type it here."), go = function() app:connect() end }
    if blue then add{ icon = "i-bluetooth", text = _("Bluetooth"), note = _("For a page-turner remote. Off saves battery."), on = blue > 0, go = function(p) local yes = blue == 0; blue = yes and 1 or 0; p:refresh(); p:bluetooth(yes) end } end
    return rows
end

function pages.power(self)
    local app = self.app
    return {
        { icon = "i-moon", text = _("Sleep"), go = function() UIManager:suspend() end },
        { icon = "i-refresh", text = _("Restart Tindle"), note = _("If something feels stuck. Nothing is lost."), go = function() app:sure(_("Restart Tindle? It takes a few seconds."), _("Restart"), function() app:quit(true) end) end },
        { icon = "i-door", text = _("Close Tindle"), note = _("Back to the Kindle's own screen, or to use USB."), go = function() app:leave() end },
        { icon = "i-power", text = _("Turn off the Kindle"), go = function() app:sure(_("Turn the Kindle off?"), _("Turn off"), function() UIManager:askForPowerOff() end) end },
        { head = _("KOReader, underneath") },
        { icon = "i-folder", text = _("Files"), note = _("The Tindle button there brings you back."), go = function() app:showFiles() end },
        { icon = "i-menu", text = _("All its settings"), note = _("Same button, same way back."), go = function() app:showFiles(true) end },
    }
end

-- Storage ----------------------------------------------------------------------------------

local function gb(bytes) return bytes >= 1e9 and string.format("%.1f GB", bytes / 1e9) or math.floor(bytes / 1e6 + 0.5) .. " MB" end

-- Adding up folders is slow, so that happens in another process and the numbers drop in later.
local sizes
function Setup:measure()
    if sizes and os.time() - sizes.at < 600 then return end
    local DataStorage = require("datastorage")
    Job.run("sizes", function()
        local p = io.popen("du -sk '" .. (DataStorage:getDataDir() .. "/tindle/ready"):gsub("'", "'\\''") .. "' 2>/dev/null")
        local n = p and p:read("*n")
        if p then p:close() end
        return tostring(n or 0)
    end, function(text)
        if tonumber(text) then sizes = { at = os.time(), ready = tonumber(text) * 1024 } end
        if self.bb and text then self:refresh() end
    end)
end

function pages.storage(self)
    local rows, lib = {}, Library.scan()
    local function add(r) rows[#rows + 1] = r end
    local room, whole = Facts.disk()
    if room then add{ icon = "i-disk", text = _("Free"), value = gb(room) .. " " .. _("of") .. " " .. gb(whole), bar = 1 - room / whole } end
    local all, kinds, things = 0, { books = 0, manga = 0, articles = 0 }, {}
    for _i, it in ipairs(lib.all) do local w = Library.weight(it); all, kinds[it.shelf] = all + w, kinds[it.shelf] + w end
    add{ icon = "i-shelves", text = _("Your library"), value = Library.big(all), note = _("Manga") .. " " .. Library.big(kinds.manga) .. ", " .. _("books") .. " " .. Library.big(kinds.books) .. (kinds.articles > 0 and ", " .. _("articles") .. " " .. Library.big(kinds.articles) or "") }
    add{ icon = "i-page", text = _("Tindle's own"), value = sizes and Library.big(sizes.ready) .. ", " .. _("tap to clear") or _("Counting"), note = _("Pages and covers drawn ahead, to open faster."), go = sizes and function(page)
        self.app:sure(_("Clear them? They're drawn again when needed."), _("Clear"), function()
            local dir = require("tindle/art").dir("ready")
            for name in require("libs/libkoreader-lfs").dir(dir) do if name:sub(1, 1) ~= "." then os.remove(dir .. name) end end
            sizes = nil
            page:measure()
            page:refresh()
        end)
    end }
    -- The biggest things first: tap one to look at it, and remove what you're done with.
    for _i, shelf in ipairs{ "manga", "books", "articles" } do for _j, b in ipairs(lib[shelf]) do things[#things + 1] = { b = b, w = Library.weight(b), manga = shelf == "manga" } end end
    table.sort(things, function(p, q) if p.w == q.w then return tostring(p.b.name) < tostring(q.b.name) end return p.w > q.w end)
    if #things > 0 then add{ head = _("Biggest") } end
    for i = 1, math.min(24, #things) do
        local t = things[i]
        local b = t.b
        add{ text = b.items and b.name or b.rec.title or b.name, value = Library.big(t.w), note = b.items and #b.items .. " " .. (t.manga and _("chapters") or _("books")) .. (b.done > 0 and ", " .. b.done .. " " .. _("read") or "") or nil,
            go = function(p) if t.manga then p.app:go("series", { series = b }) elseif b.items then p.app:go("shelves", { group = b }) else p.app:look(b) end end }
    end
    return rows
end

-- System -----------------------------------------------------------------------------------

local function long(days)
    if days >= 1.5 then return math.floor(days + 0.5) .. " " .. _("days") end
    local hours = math.max(1, math.floor(days * 24 + 0.5))
    return hours .. " " .. (hours == 1 and _("hour") or _("hours"))
end

function pages.system()
    local rows, p = {}, Power.now()
    local function add(r) rows[#rows + 1] = r end
    add{ icon = "i-page", text = _("Tindle OS"), value = _("Version") .. " " .. Facts.version() }
    add{ icon = "i-battery", text = _("Battery"), value = p.full .. "%" .. (p.charging and ", " .. _("charging") or ""), bar = p.full / 100 }
    add{ text = _("Lasts about"), value = p.days and long(p.days) or _("Still learning") }
    if p.hours then add{ text = _("Reading time left"), value = math.max(1, math.floor(p.hours + 0.5)) .. " " .. _("hours") } end
    add{ icon = "i-undo", text = _("Start the battery over"), note = _("Forgets the past and learns again from now."), go = function(page)
        page.app:sure(_("Forget how the battery did so far? The estimate is back in a day or so."), _("Start over"), function() Power.forget(); page:refresh() end)
    end }
    local total, free, own = Facts.memory()
    if total and free then
        add{ icon = "i-chip", text = _("Memory"), value = gb(total - free) .. " " .. _("of") .. " " .. gb(total), bar = (total - free) / total }
        if own then add{ text = _("Tindle's part"), value = gb(own), note = _("One chapter at a time. The rest is the Kindle's.") } end
    end
    local lean = Lean.on()
    add{ icon = "i-minus", text = _("Keep it light"), note = lean and Lean.count() .. " " .. _("KOReader extras are off.") or _("KOReader's extras are on. Counts from the next start."), on = lean,
        go = function(page) Safe.call("extras", Lean.set, not lean); page:refresh() end }
    local heat, up = Facts.temp(), Facts.on()
    if heat then add{ icon = "i-warm", text = _("Temperature"), value = heat .. " °C" } end
    if up then add{ icon = "i-clock", text = _("Running for"), value = long(up / 86400) } end
    add{ icon = "i-book", text = Device.model or _("Kindle"), value = Device.screen:getWidth() .. " × " .. Device.screen:getHeight() }
    return rows
end

return Setup
