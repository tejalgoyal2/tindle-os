-- The pages behind More. Everything you'd otherwise have to look for in KOReader's own menus, in as few
-- words as it takes.
local Device = require("device")
local UIManager = require("ui/uimanager")
local Clock = require("tindle/clock")
local Facts = require("tindle/facts")
local Features = require("tindle/features")
local Job = require("tindle/job")
local Lean = require("tindle/lean")
local Library = require("tindle/library")
local Looks = require("tindle/looks")
local Map = require("tindle/map")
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
local TITLES = { calendar = _("Calendar"), reading = _("Reading"), screen = _("Sleep and light"), features = _("Home and pages"), wireless = _("Connection"),
    storage = _("Storage"), system = _("System"), power = _("Close or restart") }
local pages = {}

function Setup:setup()
    self.title = TITLES[self.what]
    if self.what == "storage" then self:measure() elseif self.what == "wireless" then self:bluetooth() end
end
function Setup:rows() return pages[self.what](self) end
-- Wi-Fi was switched, or a sync has something to say: here that's in the rows, not only in the corner.
function Setup:refreshStatus() if self.what == "wireless" then self:refresh() else Rows.refreshStatus(self) end end

local function flip(kind, name) return function(p) Prefs.set(kind, name, not Prefs.get(kind, name), p.app); p:refresh() end end

function pages.calendar(self)
    local trees = (Store.settings.calendar or {}).trees == true
    local rows = {
        { icon = "i-calendar", text = _("Look"), pick = Looks.list(), now = Looks.now(), set = function(v) Prefs.share("calendar", "look", v) end },
        { icon = "i-globe", text = _("More looks"), note = _("Pick one on your website, then Sync.") },
    }
    if Looks.get().name == "valley" then rows[#rows + 1] = { icon = "i-habits", text = _("Grow trees"), note = _("One for everything you finish."), on = trees, go = function(p) Prefs.share("calendar", "trees", not trees); p:refresh() end } end
    rows[#rows + 1] = { icon = "i-home", text = _("Show me"), go = function() self.app:go("home") end }
    return rows
end

-- The time is always in the corner. This is about the line around it.
local SHOWN = { { _("On"), "top" }, { _("Only the time"), "off" } }
function pages.reading(self)
    local function save(name) return function(v) Prefs.set("reading", name, v, self.app) end end
    local function now(name) return Prefs.get("reading", name) end
    return {
        { icon = "i-book", text = _("Line on top of books"), pick = SHOWN, now = now("books"), set = save("books") },
        { icon = "i-shelves", text = _("Line on top of manga"), pick = SHOWN, now = now("manga"), set = save("manga") },
        { icon = "i-turn", text = _("Manga turns"), pick = { { _("Right to left"), true }, { _("Left to right"), false } }, now = (Store.settings.manga or {}).rtl ~= false, set = function(v) Prefs.share("manga", "rtl", v) end },
        { icon = "i-right", text = _("Next page in books"), pick = { { _("Tap right"), "normal" }, { _("Tap left"), "swapped" } }, now = now("sides"), set = save("sides") },
        { icon = "i-refresh", text = _("Clean the screen every"), pick = { { _("page"), 1 }, { _("6 pages"), 6 }, { _("12 pages"), 12 }, { _("30 pages"), 30 } }, now = now("clean"), set = save("clean") },
        { head = _("New books") },
        { icon = "i-size", text = _("Text"), pick = { { _("Small"), 20 }, { _("Medium"), 22 }, { _("Large"), 27 }, { _("Huge"), 33 } }, now = now("size"), set = save("size") },
        { icon = "i-pencil", text = _("Darker text"), pick = { { _("Off"), 0 }, { _("A little"), 1 }, { _("More"), 2 }, { _("Most"), 3 } }, now = now("dark"), set = save("dark") },
        { icon = "i-list", text = _("Lines"), pick = { { _("Tight"), 90 }, { _("Normal"), 100 }, { _("Airy"), 120 } }, now = now("lines"), set = save("lines") },
        { icon = "i-page", text = _("Margins"), pick = { { _("Narrow"), 10 }, { _("Normal"), 20 }, { _("Wide"), 50 }, { _("Very wide"), 70 } }, now = now("margins"), set = save("margins") },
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
        add{ icon = "i-moon", text = _("While asleep, show"), pick = { { _("Surprise me"), "mix" }, { _("Wallpapers"), "walls" }, { _("My month"), "month" }, { _("A line I marked"), "line" }, { _("Cover of my book"), "cover" } }, now = Prefs.get("sleep", "own") and show or nil,
            set = function(v) Prefs.share("sleep", "show", v); if not Prefs.get("sleep", "own") then Prefs.set("sleep", "own", true, self.app) end; Sleep.prepare() end }
        if show ~= "cover" and not (show == "walls" and pinned) then add{ text = _("See the next one"), note = _("It changes each time the Kindle falls asleep."), go = function(p) p.app:peek() end } end
        add{ icon = "i-picture", text = _("Wallpapers"), value = show == "walls" and pinned and _("Always the same one") or tostring(#Sleep.walls()), go = function(p) p.app:go("walls") end }
    else add{ icon = "i-moon", text = _("While asleep"), note = _("This Kindle shows Amazon's adverts. Tindle can't change that.") } end
    add{ icon = "i-clock", text = _("Fall asleep after"), pick = { { _("2 min"), 120 }, { _("5 min"), 300 }, { _("10 min"), 600 }, { _("15 min"), 900 }, { _("30 min"), 1800 } }, now = Prefs.get("sleep", "after"), set = function(v) Prefs.set("sleep", "after", v, self.app) end }
    if Light.warms() then
        add{ icon = "i-warm", text = _("Warmer in the evening"), pick = { { _("Off"), 0 }, { "2", 2 }, { "4", 4 }, { "6", 6 }, { "8", 8 }, { "10", 10 } }, now = tonumber(light.evening) or 0, set = function(v) Prefs.share("light", "evening", v); Light.evening() end }
        if (tonumber(light.evening) or 0) > 0 then
            local function hours(from, to) local list = {}; for h = from, to do list[#list + 1] = { (Page.clock(h .. ":00"):gsub(":00 ", " ")), h } end return list end
            add{ text = _("From"), pick = hours(17, 23), now = light.from or 20, set = function(v) Prefs.share("light", "from", v); Light.evening() end }
            add{ text = _("Until"), pick = hours(5, 9), now = light.till or 7, set = function(v) Prefs.share("light", "till", v); Light.evening() end }
        end
    end
    return rows
end

-- What Home opens, and which pages there are. The same choices are on the website.
function pages.features(self)
    local rows = { { icon = "i-home", text = _("Home opens"), pick = { { _("Today"), "home" }, { _("The whole month"), "month" }, { _("Library"), "shelves" } }, now = Prefs.get("start", "page"), set = function(v) Prefs.set("start", "page", v, self.app) end } }
    local bar = (Features.split())
    for _j, f in ipairs(Features.LIST) do
        local at, inbar = Features.where(f[1]), false
        for _i, b in ipairs(bar) do if b == f then inbar = true end end
        rows[#rows + 1] = { icon = "i-" .. f[1], text = f[2], pick = { { _("Bottom bar"), "bar" }, { _("Under More"), "more" }, { _("Off"), "off" } }, now = at == "bar" and not inbar and "more" or at,
            set = function(v, p)
                if v == "bar" and #bar >= 3 and not inbar then
                    UIManager:show(require("ui/widget/infomessage"):new{ text = _("Three fit in the bar. Take one out first."), timeout = 3 })
                    return
                end
                Prefs.share("features", f[1], v)
                p:refresh()
            end }
    end
    rows[#rows + 1] = { icon = "i-clock", text = _("24-hour clock"), on = Prefs.get("clock", "h24"), go = flip("clock", "h24") }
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
        add{ icon = "i-refresh", text = _("Sync now"), value = status, go = function() app:update(true) end }
        add{ icon = "i-clock", text = _("By itself"), pick = { { _("Never"), 0 }, { _("Every few hours"), 4 }, { _("Once a day"), 1 }, { _("Once a week"), 7 }, { _("Once a month"), 30 } }, now = Prefs.get("sync", "auto"), set = function(v) Prefs.set("sync", "auto", v, app) end }
        add{ icon = "i-globe", text = _("Website"), value = Sync.settings().url:gsub("^https?://", "") }
    end
    add{ icon = "i-plus", text = paired and _("Connect another website") or _("Connect your website"), note = _("It shows you a code. Type it here."), go = function() app:connect() end }
    if blue then add{ icon = "i-bluetooth", text = _("Bluetooth"), note = _("For a page-turner remote. Off saves battery."), on = blue > 0, go = function(p) local yes = blue == 0; blue = yes and 1 or 0; p:refresh(); p:bluetooth(yes) end } end
    return rows
end

function pages.power(self)
    local app = self.app
    return {
        { icon = "i-moon", text = _("Sleep"), go = function() UIManager:suspend() end },
        { icon = "i-refresh", text = _("Restart Tindle"), note = _("If something feels stuck. Nothing is lost."), go = function() app:sure(_("Restart Tindle? It takes a few seconds."), _("Restart"), function() app:quit(true) end) end },
        { icon = "i-door", text = _("Close Tindle"), note = _("Back to the Kindle's own screen, or to use USB."), go = function() app:leave() end },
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
        local p = io.popen("cd '" .. (DataStorage:getDataDir() .. "/tindle"):gsub("'", "'\\''") .. "' && { du -sk ready; du -sk big; } 2>/dev/null | awk '{ n += $1 } END { print n }'")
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
    -- One line for each kind, with the names of what's in it.
    for _i, k in ipairs{ { "manga", _("Manga"), "i-shelves" }, { "books", _("Books"), "i-book" }, { "articles", _("Articles"), "i-list" }, { "artifacts", _("Artifacts"), "i-grid" } } do
        local list, weight, names = lib[k[1]], 0, {}
        for _j, b in ipairs(list) do
            weight = weight + Library.weight(b)
            if #names < 12 then names[#names + 1] = b.items and b.name or b.rec.title or b.name end
        end
        if #list > 0 then add{ icon = k[3], text = k[2], value = Library.big(weight), note = table.concat(names, ", "), go = function(p) p.app:go("shelves") end } end
    end
    add{ icon = "i-page", text = _("Tindle's own"), value = sizes and Library.big(sizes.ready) .. ", " .. _("tap to clear") or _("Counting"), note = _("Pages and covers drawn ahead, to open faster."), go = sizes and function(page)
        self.app:sure(_("Clear them? They're drawn again when needed."), _("Clear"), function()
            for _j, name in ipairs{ "ready", "big" } do
                local dir = require("tindle/art").dir(name)
                for file in require("libs/libkoreader-lfs").dir(dir) do if file:sub(1, 1) ~= "." then os.remove(dir .. file) end end
            end
            sizes = nil
            page:measure()
            page:refresh()
        end)
    end }
    return rows
end

-- System -----------------------------------------------------------------------------------

local function long(days)
    if days >= 1.5 then return math.floor(days + 0.5) .. " " .. _("days") end
    local hours = math.max(1, math.floor(days * 24 + 0.5))
    return hours .. " " .. (hours == 1 and _("hour") or _("hours"))
end

-- 1.2 and 0.4, but 12
local function some(n) return n < 9.95 and string.format("%.1f", n):gsub("%.0$", "") or tostring(math.floor(n + 0.5)) end

function pages.system()
    local rows, p = {}, Power.now()
    local function add(r) rows[#rows + 1] = r end
    add{ icon = "i-page", text = _("Tindle OS"), value = _("Version") .. " " .. Facts.version() }
    add{ icon = "i-battery", text = _("Battery"), value = p.full .. "%" .. (p.charging and ", " .. _("charging") or ""), bar = p.full / 100 }
    add{ text = _("Lasts about"), value = p.days and long(p.days) .. (p.reading and p.reading >= 1 and ", " .. some(p.reading) .. " " .. _("h of reading") or "") or _("Still learning, a day or so") }
    if p.hour or p.asleep then
        add{ text = _("It uses"), value = (p.hour and some(p.hour) .. "% " .. _("an hour awake") or "") .. (p.hour and p.asleep and ", " or "") .. (p.asleep and some(p.asleep) .. "% " .. _("a day asleep") or ""),
            note = _("Awake") .. " " .. some(p.up) .. " " .. _("h a day lately. It also counts the minutes before it falls asleep.") }
    end
    local moved = Clock.moved()
    add{ icon = "i-clock", text = _("The clock"), value = Page.clock(os.date("%H:%M")), pick = { { _("An hour back"), -60 }, { _("As it is"), 0 }, { _("An hour ahead"), 60 } }, now = moved, set = function(v) Clock.move(v) end }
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
    local updates = Map.updates()
    if updates ~= nil then add{ icon = "i-globe", text = _("Amazon's updates"), value = updates and _("On") or _("Off"), note = updates and _("One could remove all this. In KUAL: Rename OTA Binaries, Rename.") or _("Its updater can't start.") } end
    if Device:isKindle() then
        add{ icon = "i-folder", text = _("Map of this Kindle"), note = _("Every folder and what it's for, as a text file you can read over USB."), go = function(page)
            page.app:tell(_("Looking around. This takes a moment."))
            Map.make(function(ok) page.app:tell(ok and _("Saved. Over USB it's called tindle-map.txt.") or _("That didn't work.")) end)
        end }
    end
    add{ icon = "i-undo", text = _("Reset battery estimates"), note = _("Forgets how the battery did so far and learns it again. Changes nothing else."), go = function(page)
        page.app:sure(_("Reset the battery estimates? “Lasts about” is back in a day or so."), _("Reset"), function() Power.forget(); page:refresh() end)
    end }
    return rows
end

return Setup
