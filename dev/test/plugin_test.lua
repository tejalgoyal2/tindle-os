-- Tindle's rules, without a screen. Run by dev/ko.sh test, inside the KOReader container.
dofile("setupkoenv.lua")
table.insert(package.loaders, 2, function(name) -- as main.lua does it
    local file = name:match("^tindle/(%w+)$")
    return file and assert(loadfile("/ko/tested/app/" .. file .. ".lua")) or nil
end)
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
package.loaded["datastorage"] = { getSettingsDir = function() return dir end, getDataDir = function() return dir end }
local on = { dir = "/ko/tested/app", n = 3, builds = dir .. "/tindle/builds" }
package.loaded["tindle/on"] = on
package.loaded["tindle/page"] = { NAV = 0, px = function(n) return n end, extend = function(_, t) return t end }
package.loaded["ui/uimanager"] = { scheduleIn = function() end, getRefreshRate = function() return 6, 6 end, setRefreshRate = function() end }
os.execute("mkdir -p " .. dir .. "/tindle/looks && cp -R /ko/looks/*/ " .. dir .. "/tindle/looks/")
package.loaded["device"] = { isKindle = function() return false end, getPowerDevice = function() return { getCapacity = function() return 80 end, isCharging = function() return false end } end }
package.loaded["ui/renderimage"] = {}
package.loaded["docsettings"] = {}
package.loaded["ui/network/manager"] = {}
local Store = require("tindle/store").open()
local real_time, clock = os.time, nil
os.time = function(t) return t and real_time(t) or clock end
local function at(day, hour) local y, m, d = Store.parse(day); clock = real_time{ year = y, month = m, day = d, hour = hour or 10 } end
local n = 0
local function is(got, want, what) n = n + 1; if got ~= want then error(what .. ": got " .. tostring(got) .. ", wanted " .. tostring(want), 2) end end
local function has(day, id) for _, t in ipairs(Store.list(day)) do if t.id == id then return true end end return false end

at("2026-12-20")
local bread = Store.add("Buy bread")
at("2026-12-22")
is(has("2026-12-22", bread.id), true, "an unfinished to-do follows you")
is(has("2026-12-20", bread.id), false, "and isn't left behind")
Store.setDone(bread.id, "2026-12-22", true)
is(has("2026-12-22", bread.id), true, "a finished one stays on the day you did it")
is(has("2026-12-23", bread.id), false, "and doesn't follow any more")
is(Store.count("2026-12-22"), 1, "the day counts it")
Store.setDone(bread.id, "2026-12-22", false)
is(Store.count("2026-12-22"), 0, "unticking takes it back")

at("2026-12-01")
local gym = Store.add("Gym", "habit", "2026-12-01", { on = "246" }) -- Mon Wed Fri
is(has("2026-12-03", gym.id), false, "not on a Thursday")
for _, d in ipairs{ "02", "04", "07", "09" } do Store.setDone(gym.id, "2026-12-" .. d, true) end
is(Store.streak(gym.id, "2026-12-09"), 4, "days off don't break a run")
is(Store.streak(gym.id, "2026-12-11"), 4, "a day in progress isn't lost yet")
is(Store.streak(gym.id, "2026-12-14"), 0, "a missed Friday is")
local read = Store.add("Read before bed", "habit")
is(read.auto, "read", "a reading habit counts itself")
is(Store.add("Get bread", "habit").auto, nil, "bread is not reading")
Store.setDone(read.id, "2026-12-01", false)
Store.autoDone("read", "2026-12-01")
is(Store.isDone(read.id, "2026-12-01"), false, "unticking by hand sticks")
Store.autoDone("read", "2026-12-02")
is(Store.isDone(read.id, "2026-12-02"), true, "otherwise it ticks itself")
Store.remove(gym.id)
is(has("2026-11-30", gym.id), false, "nothing before it began")

is(Store.shift("2026-12-31", 1), "2027-01-01", "new year")
is(Store.shift("2028-03-01", -1), "2028-02-29", "leap day")
is(Store.shift("2026-03-08", 1), "2026-03-09", "clock change")

-- Sync
local sent = Store.changes()
assert(#sent > 5, "changes wait to be sent")
at("2026-12-01", 11)
Store.setDone(bread.id, "2026-12-01", true) -- changes while the sync is on its way
Store.accept(sent, { rev = 9, changes = { { key = "t:web1", at = clock, data = { id = "web1", text = "From web", kind = "todo", day = "2026-12-01", at = clock } },
    { key = "t:" .. bread.id, at = 5, data = { id = bread.id, text = "older", kind = "todo", day = "2026-12-20", at = 5 } } } })
is(Store.rev, 9, "remembers how far it got")
is(Store.things.web1.text, "From web", "takes what's new")
is(Store.things[bread.id].text, "Buy bread", "refuses what's older")
local left = Store.changes()
is(#left, 1, "only the late change is still waiting")
is(left[1].key, "m:" .. bread.id .. "|2026-12-01", "and it's the right one")
Store.accept({}, { rev = 10, changes = { { key = "e:x", at = 1, data = { text = "Dentist", day = "2026-12-01", time = "10:30" } } } })
is(Store.list("2026-12-01")[1].text, "Dentist", "events come first")
is(select(3, Store.score("2026-12-01")), 1, "and aren't scored")

-- Pull the plug: everything so far must come back from the journal.
local function reopen()
    local fresh = {}
    for k, v in pairs(Store) do if type(v) == "function" then fresh[k] = v end end
    for k in pairs(Store) do Store[k] = nil end
    for k, v in pairs(fresh) do Store[k] = v end
    Store.rev = 0
    return Store.open()
end
local late = Store.add("Written just before the battery died")
local torn = io.open(Store.journal, "a"); torn:write('{"k":"t","i":"torn","d":{"te'); torn:close()
reopen()
is(Store.things[late.id].text, "Written just before the battery died", "the journal survives a crash")
is(Store.things.torn, nil, "a half-written line is ignored")
is(Store.dirty["t:" .. late.id], true, "and still knows it has to be sent")
is(Store.rev, 10, "sync carries on where it was")
Store.tidy()
is(io.open(Store.journal), nil, "tidying empties the journal")
reopen()
is(Store.things[late.id] ~= nil, true, "and loses nothing")
is(Store.count("2026-12-01"), 1, "counts are the same after a restart")

-- Words
local Words = require("tindle/words")
is(#Words.deck() > 100, true, "there are words to learn")
is(#Words.due(), 5, "five new words a day at most")
local first = Words.due()[1]
Words.answer(first, true)
is(#Words.due(), 4, "a known word leaves")
is(Store.words[first].due, "2026-12-02", "and is back tomorrow")
Words.answer(Words.due()[1], false)
is(#Words.due(), 4, "an unknown one stays")
at("2026-12-02")
Words.answer(first, true)
is(Store.words[first].due, "2026-12-05", "then in three days")
Store.put("w", "serendipity", { word = "serendipity", added = 1 })
Words.list = nil; is(Words.by and Words.deck() and Words.by.serendipity, nil, "looked-up words stay out")
Store.put("w", "serendipity", { word = "serendipity", added = 1, learn = true })
Words.list = nil; is(Words.deck()[1].w, "serendipity", "until you ask for them")
for _, w in ipairs(Words.data("words")) do is(w.w ~= "" and w.say ~= "" and w.means ~= "" and w.like ~= "", true, w.w .. " is complete") end
for _, x in ipairs(Words.data("sounds")) do
    is(io.open("/ko/tested/app/art/m-" .. x.mouth .. ".svg") ~= nil, true, x.id .. " has its drawing")
    for _, w in ipairs(x.words) do is(w.say ~= nil and w.say ~= "", true, w.w .. " says how") end
end

-- How long the battery lasts: a Kindle made up to use 1.4 % an hour awake and 0.9 % a day asleep
local Power = require("tindle/power")
do
    local was = clock
    Store.file:saveSetting("power_days", {})
    is(Power.habits(), nil, "says nothing before it knows")
    local days = {}
    for i = 1, 14 do
        local up = i % 4 + 0.5
        days[Store.shift(Store.today(), -i)] = { up = up * 3600, upuse = up * 1.4, down = (24 - up) * 3600, downuse = (24 - up) / 24 * 0.9 }
    end
    Store.file:saveSetting("power_days", days)
    local h = Power.habits()
    is(math.abs(h.hour - 1.4) < 0.1, true, "what an hour awake costs"); is(math.abs(h.asleep - 0.9) < 0.15, true, "and a day asleep")
    is(math.abs(h.up - 2) < 0.3, true, "and how long it's awake"); is(math.abs(h.day - Power.cost(h.hour, h.asleep, h.up)) < 1e-9, true, "which makes a day")
    Store.file:saveSetting("power_days", nil)
    clock = was
end

-- File names, by the same list the website is held to
local Library = require("tindle/library")
local f = io.open("/ko/names/names.json"); local cases = require("json").decode(f:read("*a")); f:close()
for _, c in ipairs(cases) do
    local got = Library.readName(c[1], c[2])
    is(got.series, c[3], c[1])
    if type(c[4]) == "number" then is(got.number, c[4], c[1]); is(got.label, c[5], c[1]) else is(got.number, nil, c[1]) end
end

-- The valley: the same hills, moon and hours as the website's, by the same list
local Scene = require("tindle/scene")
f = io.open("/ko/names/hills.json"); cases = require("json").decode(f:read("*a")); f:close()
for _, c in ipairs(cases) do
    local far, weeks = Scene.shape{ M = 48, look = c.look, W = 1264, first = 420, pitch = 124, weeks = c.weeks, year = c.year, month = c.month }
    local all = { far[1], far[2], unpack(weeks) }
    for i, line in ipairs(all) do for j, x in ipairs(c.at) do is(math.abs(line[x] - c.lines[i][j]) < 0.02, true, c.year .. "-" .. c.month .. " hill " .. i .. " at " .. x) end end
end
is(math.abs(Scene.moon(1798075680) - 0.5) < 0.02, true, "full moon on 24 December 2026")
is(Scene.hour(4) .. Scene.hour(5) .. Scene.hour(8) .. Scene.hour(17) .. Scene.hour(20), "nightdawndaydusknight", "the hours of the sky")
local Looks, lfs = require("tindle/looks"), require("libs/libkoreader-lfs")
do -- every look, every shape of month, at the start, in the middle and at the end, and on a page without a month
    local BB = require("ffi/blitbuffer")
    package.loaded["ui/renderimage"].renderSVGImageFile = function() end
    for _, look in ipairs{ "valley", "notebook", "rooftops", "manga", "plum", "tearoff", "week", "shelf", "playbook", "crossword" } do
        is(Looks.get(look).name, look, look .. " is there")
        for weeks = 4, 6 do for upto = 0, 28, 14 do
            local bb = BB.new(1264, 1100, BB.TYPE_BB8)
            bb:fill(BB.COLOR_WHITE)
            local o = { W = 1264, M = 48, H = 1000, look = look, lead = ({ 0, 2, 6 })[weeks - 3], days = weeks == 6 and 31 or 28, weeks = weeks, first = 420, pitch = 100, year = 2027, month = weeks, hour = "night", moon = 0.3, moon_x = 900, moon_y = 100, moon_r = 40, upto = upto, now = true, k = 1 }
            if Looks.get(look).view then Looks.get(look).view(o) end
            local far, lines = Scene.shape(o)
            is(#lines, weeks, look .. " has a line for every week")
            Looks.get(look).paint(bb, o, lines, far)
            bb:free()
        end end
        local bb = BB.new(1264, 300, BB.TYPE_BB8)
        bb:fill(BB.COLOR_WHITE)
        local o = { W = 1264, M = 48, H = 236, look = look, weeks = 1, first = 190, pitch = 60, year = 2027, month = 4, hour = "day", tall = 0.2, k = 1 }
        local far, lines = Scene.shape(o)
        Looks.get(look).paint(bb, o, lines, far)
        for x = 0, 700, 7 do is(bb:getPixel(x, 40).a, 255, look .. " leaves room for the page's name") end
        bb:free()
    end
    -- Crossword: a sentence exactly as long as each month.
    for m, n in ipairs{ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 } do is(#Looks.get("crossword").SAYS[m], n, "the sentence of month " .. m) end
end

-- Looks: the one you chose, or the valley when it isn't there or is broken
is(Looks.get("rooftops").title, "Rooftops", "a look from the website")
is(Looks.get("nowhere").name, "valley", "one that hasn't arrived")
is(Looks.get("../../etc").name, "valley", "or isn't one")
util_write = function(path, text) local w = io.open(path, "w"); w:write(text); w:close() end
os.execute("mkdir -p " .. dir .. "/tindle/looks/bad " .. dir .. "/tindle/looks/worse")
util_write(dir .. "/tindle/looks/bad/look.lua", "this is not code")
util_write(dir .. "/tindle/looks/worse/look.lua", "return { title = 'Worse', shape = function() error('no') end, paint = function() end }")
is(Looks.get("bad").name, "valley", "a damaged one makes way")
do
    local BB = require("ffi/blitbuffer")
    local bb, o = BB.new(320, 300, BB.TYPE_BB8), { W = 320, H = 300, M = 12, look = "worse", year = 2027, month = 1, weeks = 4, first = 110, pitch = 30, hour = "day" }
    is(#Scene.paint(bb, o, "test"), 4, "one that fails while drawing does too")
    is(o.look .. Looks.get("worse").name, "valleyvalley", "and isn't tried again")
    bb:free()
end
Store.put("s", "calendar", { look = "rooftops" }); is(Looks.now(), "rooftops", "what you chose"); is(Looks.missing(), false, "it's here")
Store.put("s", "calendar", { look = "moon" }); is(Looks.missing(), true, "this one has to come along")
is(Looks.list()[#Looks.list()][2], "moon", "and shows as coming")
Store.put("s", "calendar", {})

-- Settings: a choice made on the website wins over what the Kindle merely has, but not over a newer one
local Prefs = require("tindle/prefs")
do
    local real, set = G_reader_settings, {}
    G_reader_settings = { readSetting = function(_, k) return set[k] end, saveSetting = function(_, k, v) set[k] = v end, isFalse = function(_, k) return set[k] == false end, isTrue = function(_, k) return set[k] == true end, nilOrTrue = function(_, k) return set[k] ~= false end, delSetting = function(_, k) set[k] = nil end, flush = function() end }
    Store.settings.reading, Store.settings.sleep = nil, { show = "month", at = 500 }
    Prefs.tell()
    is(Store.settings.reading.size .. "|" .. Store.settings.reading.at, "22|1", "what it merely has is told with an old date")
    is(Store.settings.sleep.after .. "|" .. Store.settings.sleep.at .. "|" .. Store.settings.sleep.show, "900|500|month", "new questions don't make an old answer newer")
    is(Store.accept({}, { rev = 5, changes = { { key = "s:reading", at = 900, data = { size = 33, lines = 90, books = "top", manga = "off", margins = "wide", clean = -4 } } } }), 1, "a choice from the website arrives")
    Prefs.apply()
    is(set.copt_font_size .. "|" .. set.copt_line_spacing .. "|" .. set.copt_status_line .. "|" .. set.reader_footer_mode, "33|90|0|0", "and KOReader has it")
    is(Store.file:readSetting("manga_line"), "off", "nothing on a manga page, as asked"); is(set.copt_h_page_margins, nil, "nonsense is left alone")
    Store.settings.reading.margins, Store.settings.reading.clean = nil, nil
    Store.accept({}, { rev = 6, changes = { { key = "s:sleep", at = 950, data = { show = "month", after = 300 } } } })
    Prefs.tell() -- came in while an older version was running, which didn't know what to do with it
    is(set.auto_suspend_timeout_seconds .. "|" .. Store.settings.sleep.at, "300|950", "a choice nobody acted on yet isn't thrown away")
    Prefs.tell()
    is(Store.settings.reading.at, 900, "telling it back changes nothing")
    set.copt_font_size = 27 -- changed in KOReader's own menu
    Prefs.tell()
    is(Store.settings.reading.size == 27 and Store.settings.reading.at > 900, true, "a change here is new again")
    G_reader_settings = real
    Store.settings.reading = nil
end

-- A sync brings the look along, checked, and lets the one before it go
do
    local Sync, Link, sha2, json = require("tindle/sync"), require("tindle/link"), require("ffi/sha2"), require("json")
    local real, asked = Link.call, 0
    local body = json.encode{ ["look.lua"] = "return { title = 'Fog', shape = function() end, paint = function() end }", ["dog.svg"] = "<svg/>" }
    Link.call = function(_, url) asked = asked + 1; is(url, "https://x/api/kindle/look/fog", "asks for the one you chose"); return 200, body end
    local site, reply = { url = "https://x", key = "k" }, { looks = { fog = sha2.sha256(body) }, changes = {} }
    is(Sync.look(site, reply, "fog"), "fog", "a look arrives"); is(Looks.get("fog").title, "Fog", "and is there")
    is(Sync.look(site, reply, "fog") or asked, 1, "but only once"); is(Looks.get("fog").name .. tostring(lfs.attributes(Looks.dir("rooftops"), "mode")), "fognil", "one at a time")
    is(Sync.look(site, { looks = { fog = "0" }, changes = {} }, "fog"), nil, "a damaged one is refused"); is(io.open(Looks.dir("fog") .. "/look.lua") ~= nil, true, "and the good one stays")
    is(Sync.look(site, reply, "valley"), nil, "our own need no fetching"); is(asked, 2, "nor asking"); is(reply.look_gone, nil, "and never go away")
    is(Sync.look(site, reply, "moons"), nil, "a look the website dropped"); is(reply.look_gone, "moons", "is told, so the valley can take its place"); is(asked, 2, "without asking for it")
    Link.call = real
end

local Harvest = require("tindle/harvest")
local before, after = Harvest.sentence("his ledger.\n Paragraph 4. The", "keeper polished the lamp. Then he")
is(before .. "|" .. after, "The|keeper polished the lamp.", "a word keeps only its own sentence")
before, after = Harvest.sentence("she asked \"why?\" and the", "answer went on without an end")
is(before .. "|" .. after, "and the|answer went on without an end", "with no full stop in reach, it keeps what there is")

-- Sudoku
local Sudoku = require("tindle/sudoku")
math.randomseed(4)
local slowest = 0
for _, givens in ipairs{ 38, 31, 26, 26, 26 } do
    local t = os.clock()
    local puzzle, full, left_over = Sudoku.make(givens)
    slowest = math.max(slowest, os.clock() - t)
    local count = 0
    for i = 1, 81 do
        if puzzle[i] > 0 then count = count + 1; is(puzzle[i], full[i], "givens match the answer") end
        for j = 1, 81 do
            local r, c = math.floor((i - 1) / 9), (i - 1) % 9
            local R, C = math.floor((j - 1) / 9), (j - 1) % 9
            local box = math.floor(r / 3) == math.floor(R / 3) and math.floor(c / 3) == math.floor(C / 3)
            if i ~= j and (r == R or c == C or box) and full[i] == full[j] then error("broken sudoku") end
        end
    end
    is(count, left_over, "counts its givens")
    assert(count <= givens + 4, "close to the level: " .. count)
end
-- Play one through the screen's own taps: a wrong number, a note, a lock, undo, a hint, then the rest.
at("2026-12-10")
local habit = Store.add("Sudoku", "habit")
local game = setmetatable({ W = 1272, H = 1696, refresh = function() end }, { __index = Sudoku })
game:setup(); game:start(1)
local g, first = game.game, nil
for i = 1, 81 do if g.given[i] == 0 then first = first or i end end
local wrong = g.answer[first] % 9 + 1
game:tapped("cell", first); game:tapped("number", wrong)
is(g.cells[first], wrong, "a wrong number goes in"); is(g.slips, 1, "and is counted")
is(game:think().wrong, true, "a hint points at the mistake first")
game:tapped("undo"); is(g.cells[first], 0, "undo takes it back")
game:tapped("pencil"); game:tapped("number", g.answer[first]); is(g.cells[first], 0, "a note isn't an answer"); game:tapped("pencil")
for i = 1, 81 do if g.given[i] > 0 then game:tapped("cell", i); game:tapped("number", g.given[i] % 9 + 1); is(g.cells[i], g.given[i], "printed numbers stay") break end end
game:held("number", 5); is(game.lock, 5, "holding a number locks it")
for i = 1, 81 do if g.given[i] == 0 and g.answer[i] == 5 then game:tapped("cell", i); is(g.cells[i], 5, "a locked number goes where you tap") end end
game:held("number", 5); is(game.lock, nil, "and lets go again")
local steps = 0
while not g.done and steps < 81 do -- hints alone must be able to finish it, and never be wrong
    local h = game:think()
    is(h.digit, g.answer[h.at], "a hint is right"); is(#h.text > 10, true, "and says why")
    game:tapped("hint"); game:tapped("apply"); steps = steps + 1
end
is(g.done, true, "solved")
is(Store.isDone(habit.id, "2026-12-10"), true, "and the habit ticks itself")
is((Store.file:readSetting("sudoku_stats") or {}).solved[1], 1, "and it's counted")
game:start(0); local a1 = table.concat(game.game.given); game:start(0); is(table.concat(game.game.given), a1, "today's puzzle is the same all day")
Store.file:saveSetting("sudoku", { given = { 1 }, cells = {} }); game:setup(); is(game.game, nil, "a damaged save is dropped, not opened")

-- Books that were on the Kindle before Tindle
local lfs, util = require("libs/libkoreader-lfs"), require("util")
local home = dir .. "/BUKS"
local settings = { home_dir = home }
G_reader_settings = { readSetting = function(_, k) return settings[k] end, isTrue = function(_, k) return settings[k] == true end }
package.loaded["docsettings"].hasSidecarFile = function() return false end
for _, file in ipairs{ "Paper Kites_ A Brief History.epub", "Harbour/Ferryman -- Ada Wren -- 2013.epub", "Harbour/Lanterns -- Wren.epub", "Harbour/.folder.jpg", "Harbour/cover.jpg",
    "Solo/Only one.epub", "Solo/Only one.sdr/metadata.epub.lua", "Comics/Saga 2.cbz", "Comics/Saga 10.cbz", "Tindle/Books/Sent.epub", "Tindle/Manga/Paper Harbour/Paper Harbour - Chapter 12.cbz" } do
    util.makePath((home .. "/" .. file):match("^(.*)/")); util.writeToFile("x", home .. "/" .. file)
end
Library.forget()
local lib = Library.scan()
is(#lib.all, 8, "finds every book, and nothing that isn't one")
local shelf = {}
for _, it in ipairs(lib.books) do shelf[it.name] = it end
is(#shelf.Harbour.items, 2, "a folder of books is one group")
is(shelf["Only one.epub"] ~= nil, true, "a folder with one book is that book")
is(shelf["Paper Kites_ A Brief History.epub"].rec.title, "Paper Kites A Brief History", "a readable title from a file name")
is(shelf.Harbour.items[1].rec.title, "Ferryman", "only the title")
is(#lib.manga, 2, "comics go with the manga")
for _, s in ipairs(lib.manga) do if s.name == "Comics" then is(s.items[1].number, 2, "in reading order") end end
for _, it in ipairs(lib.all) do
    local again = Library.find(it.file)
    is(again.id, it.id, "the same book however it's found"); is(again.shelf, it.shelf, "on the same shelf"); is(again.series, it.series, "in the same group")
end
is(Library.find("/somewhere/else.epub"), nil, "files elsewhere are left alone")
is(Library.scan(), lib, "looks at the folders once")
Library.forget()
is(#Library.scan().all, 8, "and again after a change")
Store.put("b", shelf["Only one.epub"].id, { name = "Only one.epub", shelf = "books", remove = true })
package.loaded["docsettings"].open = function() return { purge = function() end, readSetting = function() end } end
Library.clear()
is(lfs.attributes(home .. "/Solo/Only one.epub"), nil, "removing on the website removes the file")
is(#Library.scan().all, 7, "and only that one")

-- Reading KOReader counted before Tindle came
local sql = require("lua-ljsqlite3/init").open(dir .. "/statistics.sqlite3")
sql:exec("CREATE TABLE book (id INTEGER, title TEXT); CREATE TABLE page_stat_data (id_book INTEGER, start_time INTEGER, duration INTEGER)")
sql:exec("INSERT INTO book VALUES (1, 'Ferryman'), (2, 'Gone book'), (3, 'a1B2c3D4e5F6g7H8i9J0k1L2m3N4o5P6q7R8s9T0u1V')")
at("2026-06-10")
for _, r in ipairs{ { 1, 5, 300 }, { 2, 5, 100 }, { 2, 6, 90 }, { 3, 7, 200 }, { 1, 8, 20 }, { 1, 10, 500 } } do
    sql:exec(string.format("INSERT INTO page_stat_data VALUES (%d, %d, %d)", r[1], real_time{ year = 2026, month = 6, day = r[2], hour = 9 }, r[3]))
end
sql:close()
local June = require("tindle/harvest")
June.history()
is(Store.reading["2026-06-05"].title, "Ferryman", "the day belongs to the book with the most time")
is(Store.reading["2026-06-05"].seconds, 400, "with all the reading of that day")
is(Store.reading["2026-06-05"].id, shelf.Harbour.items[1].id, "and finds its cover")
is(Store.reading["2026-06-06"].id, nil, "a book that's gone still counts")
is(Store.reading["2026-06-07"].title, "Manga", "a file name isn't a title")
is(Store.reading["2026-06-08"], nil, "a glance isn't reading")
is(Store.reading["2026-06-10"], nil, "today isn't over")
Store.put("r", "2026-06-05", { title = "mine", seconds = 1 })
Store.file:saveSetting("history", 0); June.history()
is(Store.reading["2026-06-05"].title, "mine", "never writes over what Tindle knows")

-- Closing a book writes down how far you got, in both kinds of book
local Reading, here = require("tindle/reading"), shelf.Harbour.items[1]
Library.forget()
for kind, far in pairs{ rolling = 0.42, paging = 0.77 } do
    Reading.finish({ document = { file = here.file }, doc_props = { display_title = "Ferryman", authors = "Ada Wren" }, [kind] = { getLastPercent = function() return far end } }, 90)
    is(Store.books[here.id].read, far, "progress moves, " .. kind)
end
is(Store.reading[Store.today()].seconds, 180, "sittings add up")
-- and what was read outside Tindle catches up
package.loaded["readhistory"] = { hist = { { file = here.file, text = "x" } } }
local DS = package.loaded["docsettings"]
DS.findSidecarFile = function() return here.file end
DS.open = function() return { readSetting = function(_, k) return k == "percent_finished" and 0.9 or nil end, purge = function() end } end
June.highlights()
is(Store.books[here.id].read, 0.9, "progress made elsewhere is picked up")

-- Is it really our website answering?
local Link
do
    Link = require("tindle/link")
    local function cert(...) local names = { ... } return { extensions = function() return { ["2.5.29.17"] = { dNSName = names } } end } end
    is(Link.belongs(cert("tindle.example.com"), "tindle.example.com"), true, "its own certificate")
    is(Link.belongs(cert("*.example.com"), "tindle.example.com"), true, "one for all of the domain")
    is(Link.belongs(cert("example.com"), "tindle.example.com"), false, "somebody else's")
    is(Link.belongs(cert("*.example.com"), "a.b.example.com"), false, "a star stands for one name")
    is(Link.belongs(cert("*.me"), "tindle.example.com"), false, "and not for two")
    is(Link.belongs(nil, "tindle.example.com"), false, "none at all")
end

-- Wi-Fi: only for as long as it takes, and never touching what you turned on yourself
local later, wifi, log = {}, false, {}
local Net, UI = package.loaded["ui/network/manager"], package.loaded["ui/uimanager"]
UI.scheduleIn = function(_, _s, fn, ...) local args = { ... }; later[#later + 1] = function() fn(unpack(args)) end end
UI.unschedule = function() end
local function run(steps, each) for i = 1, steps do local now = later; later = {}; for _, f in ipairs(now) do f() end; if each then each(i) end; if #later == 0 then return i end end end
package.loaded["device"].hasWifiToggle = function() return true end
package.loaded["device"].hasWifiRestore = function() return true end
Net.isConnected = function() return wifi end
local radio -- what the Kindle says about the radio itself, which is always a little late
Net.isWifiOn = function() if radio == nil then return wifi end return radio end
Net.queryNetworkState = function() end
Net.restoreWifiAsync = function() log[#log + 1] = "on" end
Net.turnOffWifi = function() log[#log + 1] = "off"; wifi = false end
local told
wifi = true; Link.up(function(ok) told = ok end); is(told, true, "already on"); Link.down(); is(#log, 0, "yours stays as you left it")
wifi, told = false, nil; Link.up(function(ok) told = ok end); is(told, nil, "waits for it")
run(9, function(i) if i == 3 then wifi = true end end); is(told, true, "joins"); is(table.concat(log), "on", "without asking you"); Link.down(); is(table.concat(log), "onoff", "and off again after")
run(5); log, told = {}, nil; Link.up(function(ok) told = ok end); is(run(60) < 45, true, "gives up in time"); is(told, false, "and says so"); is(table.concat(log), "onoff", "with Wi-Fi off")

-- The switch says what was asked for, also while the Kindle is still busy doing it
do
    run(30); local heard = 0
    Link.heard = function() heard = heard + 1 end
    Net.toggleWifiOff = function() log[#log + 1] = "off" end
    Net.toggleWifiOn = function() log[#log + 1] = "on" end
    local function now() local yes, busy = Link.wifi() return (yes and "on" or "off") .. (busy and " soon" or "") end
    wifi, radio, log = false, false, {}
    is(now(), "off", "off")
    Link.up(function() end); is(now(), "on soon", "a sync raises it"); is(Link.toggle(), false, "and the switch waits for the sync")
    radio, wifi = true, true; run(3); is(now(), "on", "joined")
    Net.turnOffWifi = function() log[#log + 1] = "off"; wifi = false end -- the radio itself still says on
    heard = 0; Link.down(); is(now(), "off soon", "off after the sync, whatever the radio says"); is(heard > 0, true, "and the switch hears it")
    log = {}; is(Link.toggle(), true, "one tap"); is(table.concat(log), "on", "turns it on, not off a second time"); is(now(), "on soon", "and says so")
    wifi = true; run(3); is(now(), "on", "until it's true")
    log = {}; Link.toggle(); is(table.concat(log), "off", "the next tap turns it off"); is(now(), "off soon", "at once")
    local before = clock; clock = clock + 26; is(now(), "on", "a radio that won't is believed in the end"); clock = before
    radio, wifi = false, false; run(30); is(now(), "off", "off")
    Link.up(function() end, "live"); Link.up(function() end); wifi, radio = true, true; run(3); log = {}
    Link.down(); is(#log, 0, "somebody else still needs it"); Link.down("live"); is(table.concat(log), "off", "the last one out turns it off")
    radio = nil; run(30); Link.heard = nil
end

-- Names for groups of books
do
    local Tags = require("tindle/tags")
    is(Tags.clean("  Sci|Fi:  now\n"), "Sci Fi now", "a name without signs"); is(#Tags.clean(("é"):rep(40)) <= 24, true, "short, and never half a letter")
    is(Tags.clean(("é"):rep(40)), ("é"):rep(12), "whole letters only"); is(Tags.clean(" | "), "", "nothing is nothing")
    Tags.flip("Study", "abc"); Tags.flip("Study", "=Blue Lock"); Tags.flip("art", "abc")
    is(table.concat(Tags.all(), ","), "art,Study", "in order"); is(Tags.has("Study", "=Blue Lock"), true, "a series wears one"); is(Tags.key{ name = "Blue Lock", items = {} }, "=Blue Lock", "by its name")
    Tags.flip("Study", "abc"); is(Tags.has("Study", "abc"), false, "and off again"); is(Tags.set("Study")["=Blue Lock"], true, "the other stays")
    Store.settings["tag:art"] = { gone = true, ids = { "abc" } }; is(Tags.has("art", "abc"), false, "a tag removed on the website"); is(#Tags.all(), 1, "is gone")
    Store.settings["tag:Study"], Store.settings["tag:art"], Store.settings["tag:odd"] = nil, nil, { ids = "nonsense" }
    is(Tags.has("odd", "x"), false, "nonsense is no trouble"); Store.settings["tag:odd"] = nil
end

-- Which pages there are
do
    local Features = require("tindle/features")
    local function where() local bar, more = Features.split(); local t = {}; for _i, f in ipairs(bar) do t[#t + 1] = f[1] end; t[#t + 1] = "|"; for _i, f in ipairs(more) do t[#t + 1] = f[1] end return table.concat(t, " ") end
    is(where(), "habits words puzzles | focus", "unless you say")
    Store.settings.features = { habits = "off", words = "bar", sudoku = "bar", focus = "bar", music = "bar", claude = "more" }
    is(where(), "words puzzles focus | music claude", "three in the bar, the rest under More"); is(Features.off("habits"), true, "off is off")
    Store.settings.features = { habits = "sideways", words = 3 }; is(where(), "habits words puzzles | focus", "nonsense means as usual"); is(Features.off("home"), false, "home is always there")
    Store.settings.features = nil
end

-- The focus timer survives naps and restarts
do
    local Timer, rang, was = require("tindle/timer"), {}, clock
    package.loaded["pluginshare"] = {}
    Timer.heard = function(worked) rang[#rang + 1] = worked and "work" or "rest" end
    at("2026-12-21", 10); Store.settings.focus = { work = 25, rest = 5 }
    Timer.start("Buy bread"); local t, left = Timer.now(); is(t.what .. left, "Buy bread1500", "25 minutes")
    is(package.loaded["pluginshare"].pause_auto_suspend, true, "it doesn't fall asleep meanwhile")
    clock = clock + 600; Timer.arm(); is(select(2, Timer.now()), 900, "a restart loses nothing"); is(#rang, 0, "and nothing rings early")
    clock = clock + 900; Timer.arm(); is(table.concat(rang), "work", "it rings"); is(Timer.now().kind, "rest", "then a break"); is(Timer.today(), 1, "and it counts")
    clock = clock + 301; Timer.arm(); is(table.concat(rang, " "), "work rest", "the break ends"); is(Timer.now(), nil, "and it waits for you")
    is(package.loaded["pluginshare"].pause_auto_suspend, false, "and may fall asleep again")
    Timer.start(); clock = clock + 7200; Timer.arm(); is(Timer.now(), nil, "hours later there's no break to take"); is(Timer.today(), 2, "but it was done")
    Timer.start(); clock = clock - 5000; is(select(2, Timer.now()), 1500, "a clock turned back can't make it longer"); Timer.stop(); is(Timer.today(), 2, "stopping doesn't count")
    Store.settings.focus = { work = 0, rest = "x" }; local w, r = Timer.plan(); is(w .. "," .. r, "25,5", "nonsense means as usual")
    Store.settings.focus, Timer.heard, clock = nil, nil, was
end

-- By itself, once a day
package.loaded["ui/widget/container/widgetcontainer"] = { extend = function(_, t) t.__index = t; return t end }
package.loaded["ui/widget/infomessage"], package.loaded["dispatcher"], package.loaded["ui/event"] = {}, {}, {}
local power, charging = 80, false
package.loaded["device"].getPowerDevice = function() return { getCapacity = function() return power end, isCharging = function() return charging end } end
local App, went = require("tindle/app"), 0
local app = setmetatable({ update = function(_, asked) went = went + 1; is(asked, false, "nobody asked") end }, { __index = App })
at("2026-12-20", 9); Store.file:saveSetting("synced", clock - 86400)
app:daily(); is(went, 0, "not without a website")
Store.file:saveSetting("website", { url = "https://x", key = "k" })
app:daily(); is(went, 1, "the first time you open it that day")
app:daily(); is(went, 1, "not again right away when that failed")
clock = clock + 3700; app:daily(); clock = clock + 3700; app:daily(); clock = clock + 3700; app:daily(); clock = clock + 3700; app:daily()
is(went, 3, "three tries at most")
at("2026-12-21", 9); power = 10; app:daily(); is(went, 3, "not on an empty battery"); charging = true; app:daily(); is(went, 4, "unless it's charging")
Store.file:saveSetting("synced", clock); at("2026-12-21", 22); app:daily(); is(went, 4, "once it worked, that's it for the day")

-- A new version on its way over
local Sync, sha256 = require("tindle/sync"), require("ffi/sha2").sha256
local json = require("json")
local served, asked = {}, 0
local function offer(files, build)
    local list = {}
    served, asked = {}, 0
    for name, text in pairs(files) do list[#list + 1] = { name = name, sha = sha256(text), size = #text }; served[sha256(text)] = text end
    Link.call = function(_, url)
        local sha = url:match("/app/(%w+)$")
        if not sha then return 200, json.encode({ build = build, files = list }) end
        asked = asked + 1
        return served[sha] and 200 or 404, served[sha] or ""
    end
end
local site, same = { url = "https://x", key = "k" }, util.readFromFile(on.dir .. "/link.lua")
offer({ ["app.lua"] = "return 1", ["link.lua"] = same, ["fonts/A.ttf"] = "font" }, 4)
is(Sync.stage(site, 4), 4, "a whole version is put in place")
is(util.readFromFile(on.builds .. "/4/fonts/A.ttf"), "font", "folders and all")
is(asked, 2, "and only what changed is fetched")
offer({ ["app.lua"] = "return 1" }, 5)
for k in pairs(served) do served[k] = "return 2" end
is(Sync.stage(site, 5), nil, "a damaged file stops it")
is(lfs.attributes(on.builds .. "/5"), nil, "and nothing is put in place")
offer({ ["app.lua"] = "return (" }, 5); is(Sync.stage(site, 5), nil, "so does code that doesn't read as code")
offer({ ["link.lua"] = "return 1" }, 5); is(Sync.stage(site, 5), nil, "or a missing heart")
offer({ ["app.lua"] = "return 1", ["../../evil.lua"] = "x" }, 5); is(Sync.stage(site, 5), nil, "or a name that climbs out of its folder")
offer({ ["app.lua"] = "return 1" }, 6); is(Sync.stage(site, 5), nil, "or a list for another version")

-- Light and warmth in whole steps, 0 to 10
do
    local lit, on_ = 0, false
    local p = { fl_min = 0, fl_max = 24, isFrontlightOn = function() return on_ end, isFrontlightOff = function() return not on_ end, turnOffFrontlight = function() on_ = false end,
        setIntensity = function(_, v) lit, on_ = v, v > 0 end, frontlightIntensity = function() return lit end }
    package.loaded["device"].getPowerDevice = function() return p end
    local Light = require("tindle/light")
    for _, max in ipairs{ 10, 12, 24, 2399 } do
        p.fl_max = max
        local last = 0
        for level = 1, 10 do
            Light.set(level)
            is(lit > last and lit <= max, true, "level " .. level .. " of " .. max .. " is a step of its own")
            is(Light.get(), level, "and reads back, " .. level .. " of " .. max)
            last = lit
        end
        is(last, max, "ten is all of it")
        for level = 9, 1, -1 do Light.set(level); is(Light.get(), level, "and on the way down") end
        Light.set(0); is(on_, false, "nought is off"); is(Light.get(), 0, "and reads as nought")
        on_, lit = true, 1; is(Light.get(), 1, "the dimmest the Kindle has is still level 1")
    end
    p.fl_max, lit, on_ = 24, 13, true
    is(Light.get(), 7, "a light set elsewhere reads as the nearest level")
end

-- The real pages, with their lettering left out
local drawn = {}
package.loaded["device"].screen = { getWidth = function() return 1272 end, getHeight = function() return 1696 end, scaleBySize = function(_, v) return v end }
package.loaded["ui/geometry"], package.loaded["ui/gesturerange"], package.loaded["ui/font"] = { new = function(_, t) return t end }, {}, { getFace = function() return {} end }
package.loaded["ui/widget/container/inputcontainer"] = { extend = function(self, t) t.__index = t; t.extend = self.extend; return setmetatable(t, self) end }
package.loaded["ui/widget/textboxwidget"] = {}
package.loaded["ui/widget/textwidget"] = { new = function() return { getSize = function() return { w = 100, h = 30 } end, paintTo = function() end, free = function() end, getBaseline = function() return 20 end } end }
package.loaded["ui/renderimage"].renderSVGImageFile = function() end
package.loaded["tindle/page"], package.loaded["tindle/scene"] = nil, nil
local Page = require("tindle/page")
Page.text = function(_, str, _x, _y, _size, o) if not (o and o.measure) then drawn[#drawn + 1] = str end return 100 end
Page.para = function() return 40 end
Page.icon = function() end
do
    local BB = require("ffi/blitbuffer")
    local bar = setmetatable({ bb = BB.new(1272, 200, BB.TYPE_BB8), hits = {} }, { __index = Page })
    local function tap(at, x)
        bar.hits = {}
        bar:steps(100, 100, 1100, at, "light")
        local h = Page.whatIsAt(bar, { pos = { x = x, y = 100 } })
        return h and h.arg
    end
    local function block(n) bar.hits = {}; bar:steps(100, 100, 1100, 0, "light"); local h = bar.hits[n]; return h.x + h.w / 2 end
    for n = 1, 10 do is(tap(4, block(n)), n, "a tap on block " .. n) end
    is(tap(1, block(1)), 0, "the only filled block empties"); is(tap(2, block(1)), 1, "with more filled it's level one")
    is(tap(4, 120), 3, "one less"); is(tap(0, 120), 0, "not below nought")
    local plus = bar.hits[#bar.hits]; is(plus.w >= 85 and plus.h >= 100, true, "big enough to hit")
    is(tap(4, plus.x + plus.w / 2), 5, "one more"); is(tap(10, plus.x + plus.w / 2), 10, "not above ten")
    for _, h in ipairs(bar.hits) do is(h.y == 100 - Page.px(50) and h.h == Page.px(100) and h.x >= 0 and h.x + h.w <= 1272, true, "all on the screen") end
    bar.bb:free()
end

-- KOReader's extras: switched off once, and given back exactly
do
    local real, set = G_reader_settings, {}
    G_reader_settings = { readSetting = function(_, k) return set[k] end, saveSetting = function(_, k, v) set[k] = v end, flush = function() end }
    local Lean = require("tindle/lean")
    local function same(t, want) local out = {}; for k, v in pairs(t) do out[#out + 1] = k .. "=" .. tostring(v) end table.sort(out); return table.concat(out, " ") == want end
    set.plugins_disabled = { hello = true, gestures = true }
    Lean.start()
    is(Lean.count(), 30, "31 extras, one of them already off by you")
    is(set.plugins_disabled.statistics or set.plugins_disabled.autosuspend or set.plugins_disabled.autowarmth, nil, "what Tindle needs stays")
    Lean.set(false); is(same(set.plugins_disabled, "gestures=true hello=true"), true, "off gives back exactly what was there")
    Lean.start(); is(Lean.count(), 0, "and it isn't done a second time")
    Lean.set(true); Lean.set(true); is(Lean.count(), 30, "on again")
    Lean.words(true); is(set.plugins_disabled.vocabbuilder, nil, "looked-up words bring their extra back"); is(Lean.count(), 29, "and it isn't counted")
    set.vocabulary_builder = { enabled = true }; Lean.set(false); Lean.set(true); is(set.plugins_disabled.vocabbuilder, nil, "which stays while you keep words")
    set.vocabulary_builder = nil; Lean.words(false); is(set.plugins_disabled.vocabbuilder, true, "and goes when you stop")
    Lean.set(false); is(same(set.plugins_disabled, "gestures=true hello=true"), true, "the same table again")
    Lean.words(false); is(set.plugins_disabled.vocabbuilder, nil, "switched off, it leaves everything alone")
    set = {}; set.vocabulary_builder = { enabled = true }; Lean.start(); is(Lean.count(), 30, "a first start with words kept")
    G_reader_settings = real
end

-- What the website hears about the Kindle, also when things are missing
do
    local Facts = require("tindle/facts")
    local real = G_reader_settings
    G_reader_settings = { readSetting = function(_, k) return k == "home_dir" and dir .. "/BUKS" or nil end, isTrue = function() return false end }
    local device = package.loaded["device"]
    device.getPowerDevice = function() error("no battery here") end
    device.hasFrontlight = function() return false end
    Library.forget()
    local d = Facts.device()
    is(d.battery, nil, "no battery, no number"); is(d.light, nil, "no light, none"); is(d.warmth, nil, "nor warmth"); is(d.model, nil, "nor a model")
    is(d.w, 1272, "the rest still comes"); is(d.night, false, "night or not"); is(d.lean, 0, "extras off"); is(d.ram > d.ramfree and d.memory > 1e6, true, "memory in bytes")
    is(d.size >= d.free and d.free > 0, true, "storage in bytes"); is(d.up >= 0 and d.up < 3600, true, "since KOReader started: " .. tostring(d.up))
    is(d.have.books + d.have.manga + d.have.articles + d.have.artifacts, #Library.scan().all, "what's on it")
    device.screen, device.model = nil, ("x"):rep(60)
    device.hasFrontlight, device.hasNaturalLight = function() return true end, function() return false end
    device.getPowerDevice = function() return { getCapacity = function() return 55 end, isCharging = function() return true end, isFrontlightOn = function() return false end } end
    d = Facts.device()
    is(d.w, nil, "a missing screen leaves only itself out"); is(d.battery, 55, "battery"); is(d.charging, true, "charging"); is(d.light, 0, "light off"); is(d.warmth, nil, "a Kindle without warmth"); is(#d.model, 40, "names are kept short")
    is(require("json").encode(d):match("problem"), nil, "and it all goes into a sync")
    device.screen = { getWidth = function() return 1272 end, getHeight = function() return 1696 end }
    G_reader_settings = real
end

-- Artifacts: a folder and a shelf of their own, and shown whole
do
    local real, mine = G_reader_settings, dir .. "/ART"
    G_reader_settings = { readSetting = function(_, k) return k == "home_dir" and mine or nil end, isTrue = function() return false end }
    Library.forget()
    is(Library.placeFor{ name = "Bird quiz.pdf", shelf = "artifacts" }, "Artifacts/Bird quiz.pdf", "where one goes")
    is(Library.placeFor{ name = "x.pdf", shelf = "nonsense" }, "Books/x.pdf", "a shelf it doesn't know is the books")
    util.makePath(mine .. "/Tindle/Articles"); util.writeToFile("x", mine .. "/Tindle/Artifacts/Bird quiz.pdf"); util.writeToFile("x", mine .. "/Tindle/Articles/News.epub"); util.makePath(mine .. "/Artifacts"); util.writeToFile("x", mine .. "/Artifacts/Own.pdf")
    local s = Library.scan()
    is(#s.artifacts, 1, "one artifact"); is(s.artifacts[1].shelf, "artifacts", "on its shelf"); is(s.artifacts[1].name, "Bird quiz.pdf", "that one"); is(#s.articles, 1, "the article isn't one"); is(#s.books, 1, "a folder of yours with that name is still books")
    G_reader_settings = real; Library.forget()
end

-- Manga on the shelf, three ways
do
    local BB = require("ffi/blitbuffer")
    local mine = dir .. "/SHELF"
    settings.home_dir = mine
    G_reader_settings = { readSetting = function(_, k) return settings[k] end, isTrue = function(_, k) return settings[k] == true end }
    for name, chapters in pairs{ One = 1, Seven = 7, Many = 120 } do
        util.makePath(mine .. "/Tindle/Manga/" .. name)
        for i = 1, chapters do util.writeToFile("x", mine .. "/Tindle/Manga/" .. name .. "/" .. name .. " - Chapter " .. i .. ".cbz") end
    end
    Library.forget()
    local by = {}
    for _, s in ipairs(Library.scan().manga) do by[s.name] = s end
    local first, picture = by.Many.items[1].id, "0123456789abcdef"
    local Shelves = require("tindle/shelves")
    local wanted
    local function show(style, fronts, at_)
        Store.settings.manga = style and { style = style, fronts = fronts, at = at_ } or nil
        local page = setmetatable({ W = 1272, H = 1696, M = 48, hits = {}, bb = BB.new(1272, 1696, BB.TYPE_BB8), app = { fill = function(_, items) wanted = items end, busy = function() end, currentBook = function() end } }, { __index = Shelves })
        page:setup()
        drawn = {}
        page:compose()
        page.bb:free()
        local things = {}
        for _, plank in ipairs(page.planks) do for _, t in ipairs(plank.things) do
            is(t.x >= 48 and t.x + t.w <= 1272 - 48, true, tostring(style) .. ": " .. t.name .. " is on its shelf")
            if t.set then things[t.name] = t end
        end end
        return things, page
    end
    local t = show(nil); is(t.One.kind .. t.Seven.kind .. t.Many.kind, "boxboxbox", "boxes unless you say")
    is(show("nonsense").Many.kind, "box", "or say something odd")
    t = show("cover"); is(t.One.kind .. t.Many.kind, "stackstack", "covers face out")
    is(t.One.behind, 0, "one volume, nothing behind"); is(t.Many.behind, 3, "many, a few edges")
    t = show("spines"); is(t.One.kind, "run", "spines")
    is(t.One.n .. "," .. t.Seven.n .. "," .. t.Many.n, "1,7,7", "seven at most")
    local all = " " .. table.concat(drawn, " ") .. " "
    is(all:find(" +113 ", 1, true) ~= nil, true, "and how many more"); is(all:find(" +0 ", 1, true), nil, "and only when there are more")
    is(t.One.w < t.Seven.w and t.Seven.w < t.Many.w, true, "as wide as what's in it")
    is(Library.front(by.Many), first, "the first chapter's cover")
    local front, chosen = Library.front(by.Many); is(chosen, nil, "nothing chosen")
    Store.settings.manga = { style = "cover", fronts = { Many = picture, Seven = "../../etc/passwd" } }
    front, chosen = Library.front(by.Many); is(front, first, "a picture that isn't here yet"); is(chosen, picture, "but it's the one you chose")
    is(Library.front(by.Seven), by.Seven.items[1].id, "a made-up name is ignored")
    for style, _ in pairs{ box = 1, cover = 1, spines = 1 } do is(show(style, { Many = picture }).Many ~= nil, true, "draws with a front missing: " .. style) end
    show("cover", { Many = by.Many.items[3].id }); local asked_for = false
    for _, item in ipairs(wanted) do asked_for = asked_for or item == by.Many.items[3] end
    is(asked_for, true, "a chosen chapter's cover is asked for")
    local t2, page = show("box", {}, 1)
    Store.settings.manga = { style = "spines", at = 2 }; page.bb = BB.new(1272, 1696, BB.TYPE_BB8); page:compose(); page.bb:free()
    local kinds = {}; for _, plank in ipairs(page.planks) do for _, thing in ipairs(plank.things) do kinds[#kinds + 1] = thing.kind end end
    is(table.concat(kinds, ","), "run,run,run", "chosen anew on the website, the shelf is laid out again")

    -- From chapter to chapter, and which way they turn
    local Series, seven = require("tindle/series"), by.Seven
    is(Library.beside(seven.items[3].file, 1), seven.items[4], "the next"); is(Library.beside(seven.items[3].file, -1), seven.items[2], "the one before")
    is(Library.beside(seven.items[1].file, -1), nil, "nothing before the first"); is(Library.after(seven.items[7].file), nil, "nor after the last"); is(Library.beside("/no/such.cbz", 1), nil, "nor next to nothing")
    is(Series.backwards("Seven"), true, "right to left unless you say"); Store.settings.manga = { rtl = false, view = "covers" }; is(Series.backwards("Seven"), false, "all of them left to right")
    is(Series.view(), "covers", "as covers"); Store.settings["way:Seven"] = { rtl = true }; is(Series.backwards("Seven"), true, "except this one"); Store.settings["way:Seven"] = {}; is(Series.backwards("Seven"), false, "or as usual again")
    Store.settings["way:Seven"], Store.settings.manga = nil, { view = "upside down" }; is(Series.view(), "list", "nonsense is a list"); Store.settings.manga = nil
    is(Series.called{ label = "12", name = "One - Chapter 12.cbz" }, "Chapter 12", "a chapter"); is(Series.called{ label = "3", name = "One Vol. 3.cbz" }, "Volume 3", "a volume"); is(Series.called{ name = "Extra.cbz" }, "Extra", "neither")

    -- The picture you gave the website is fetched once
    local Sync, asks = require("tindle/sync"), 0
    Link.call = function(_, url, _key, _body, sink) asks = asks + 1; is(url, "https://x/api/kindle/covers/" .. picture, "asks for the front you chose"); sink("jpeg"); sink(nil); return 200 end
    local site, reply = { url = "https://x", key = "k" }, { changes = { { key = "s:manga", at = 9, data = { fronts = { Many = picture, One = by.One.items[1].id .. "x" } } } } }
    Sync.fronts(site, reply); Sync.fronts(site, reply)
    is(asks, 1, "once"); is(util.readFromFile(Library.coverFile(picture)), "jpeg", "and keeps it")
    Store.settings.manga = { fronts = { Many = picture } }
    is(Library.front(by.Many), picture, "then it stands for the series")

    -- Up to six covers of each series go to the website
    for _, s in pairs(by) do for _, item in ipairs(s.items) do util.writeToFile("c", Library.coverFile(item.id)) end end
    Store.file:saveSetting("shared", {})
    local share = Library.toShare()
    local firsts = {}; for _, s in pairs(by) do firsts[s.items[1].id] = true end
    is(#share, 1 + 6 + 6, "six at most of each"); is(firsts[share[1]] and firsts[share[2]] and firsts[share[3]], true, "every series' first before the rest")
    os.remove(Library.coverFile(picture))
    Store.settings.manga = nil
end

-- Memory: one chapter's worth of drawn pages, let go when it closes, and an alarm that cleans up first
do
    local Room, Facts = require("tindle/room"), require("tindle/facts")
    is(Room.held() + Room.clear(), 0, "no store of pages, nothing to let go")
    local held, room = 90e6, nil
    package.loaded["document/doccache"] = { size = 500e6, cache = { resize_bytes = function(_, n) room = n; held = math.min(held, n) end, used_size = function() return held end }, clear = function() held = 0 end }
    Room.limit(); is(room, Room.MOST, "the store gets a fixed size"); room = nil; Room.limit(); is(room, nil, "once")
    is(Room.clear(), Room.MOST, "a closed chapter leaves"); is(Room.held(), 0, "all of it")
    local real, own, asked, order = Facts.memory, 50, 0, {}
    Facts.memory = function() return 1, 1, own * 1048576 end
    local alarm = { memory_threshold = 100, stopMemoryChecker = function() end, startMemoryChecker = function() end, checkHighMemoryUsage = function() asked = asked + 1; order[#order + 1] = held end }
    Room.watch{ devicestatus = alarm }; Room.watch{ devicestatus = alarm }; Room.watch{}
    held = 20e6; alarm.checkHighMemoryUsage(); is(asked .. "|" .. held, "1|20000000", "with room to spare nothing is let go, and KOReader still looks")
    own = 95; alarm.checkHighMemoryUsage(); is(asked .. "|" .. order[2], "2|0", "close to the limit Tindle cleans up before KOReader looks")
    Facts.memory = real; package.loaded["document/doccache"] = nil
end

-- Once a version has shown that it works, what older ones left behind goes, and nothing else
do
    local Tidy, Art = require("tindle/tidy"), require("tindle/art")
    local was = on.builds; on.builds = dir .. "/tidy"
    local ready, there = Art.dir("ready"), function(path) return lfs.attributes(path, "mode") ~= nil end
    for _, n in ipairs{ on.n - 2, on.n - 1, on.n } do util.makePath(on.builds .. "/" .. n .. "/fonts"); util.writeToFile("x", on.builds .. "/" .. n .. "/fonts/a") end
    util.writeToFile("1", on.builds .. "/bad")
    local mine, old, other = ready .. "land-home-valley-day-" .. on.n .. "-1272", ready .. "land-home-valley-day-" .. on.n - 1 .. "-1272", ready .. "0123456789abcdef-440x638"
    for _, path in ipairs{ mine, old, other } do util.writeToFile("x", path) end
    Store.put("s", "calendar", { look = "rooftops" })
    util.makePath(Looks.dir("rooftops")); util.makePath(Looks.dir("sea")); util.writeToFile("x", Looks.dir("sea") .. "/look.lua")
    Tidy.now()
    is(there(on.builds .. "/" .. on.n .. "/fonts/a"), true, "the version that runs stays"); is(there(on.builds .. "/" .. on.n - 1) or there(on.builds .. "/" .. on.n - 2), false, "older ones go")
    is(there(on.builds .. "/bad"), true, "what didn't work is still known"); is(there(mine), true, "this version's pictures stay"); is(there(old), false, "the older ones go"); is(there(other), true, "covers stay")
    is(there(Looks.dir("rooftops")), true, "your look stays"); is(there(Looks.dir("sea")), false, "the one before it goes")
    Store.put("s", "calendar", {}); on.builds = was
end

-- Every way out of KOReader goes past Tindle once
do
    local Guard, left, exits = require("tindle/guard"), 0, 0
    local menus = {}
    for _, name in ipairs{ "apps/filemanager/filemanagermenu", "apps/reader/modules/readermenu" } do menus[name] = { exitOrRestart = function() exits = exits + 1; return "gone" end }; package.loaded[name] = menus[name] end
    local was, again = on.goodbye, nil; on.goodbye = function(a) left, again = left + 1, a end
    Guard.doors(); Guard.doors()
    for _, menu in pairs(menus) do on.leaving = nil; menu:exitOrRestart() end
    is(left .. "|" .. exits, "2|2", "once each, and KOReader still does the leaving"); is(on.leaving and true, true, "and it's known that we're leaving")
    on.goodbye, on.leaving = was, nil
    for name in pairs(menus) do package.loaded[name] = nil end
end

-- The map of the Kindle: what's where, how big, and whether Amazon's updater can start
do
    local Map, root = require("tindle/map"), dir .. "/whole"
    local function file(path, n) util.makePath(root .. path:match("^(.*)/")); util.writeToFile(("x"):rep(n), root .. path) end
    is(Map.updates(root .. "/usr/bin/"), nil, "no updater, no word about it")
    file("/usr/bin/otaupd", 10); file("/usr/bin/ls", 1000); is(Map.updates(root .. "/usr/bin/"), true, "it's there")
    os.rename(root .. "/usr/bin/otaupd", root .. "/usr/bin/otaupd.bck"); is(Map.updates(root .. "/usr/bin/"), false, "it was renamed")
    file("/usr/bin/otav3", 10); is(Map.updates(root .. "/usr/bin/"), true, "one of the two is enough"); os.remove(root .. "/usr/bin/otav3")
    file("/etc/prettyversion.txt", 5); file("/proc/1/secret", 5000000); file("/var/local/kmc/a", 2600000); file("/mnt/us/documents/My Diary/one.txt", 100); file("/mnt/us/update_1.bin", 10)
    os.execute("ln -s / '" .. root .. "/loop'")
    file("/var/tmp/chroot/usr/bin/big", 7000000); file("/var/base-local/kmc/a", 2600000); file("/var/tmp/chrootless/b", 10)
    util.writeToFile("/dev/root / ext4 ro 0 0\nfsp /mnt/us fuse rw 0 0\n/dev/x /mnt/base-us vfat rw 0 0\n/dev/root /var/tmp/chroot ext4 ro 0 0\n/dev/y /var/tmp/chroot/mnt/us vfat rw 0 0\n", root .. "/proc/mounts")
    local text = Map.text(root)
    is(text:match("updates:%s+off") ~= nil, true, "off, it says"); is(text:match("/usr/bin/?\n") ~= nil, true, "a folder two down"); is(text:match("3 MB%s+1%s+/var/local/kmc%s+The jailbreak") ~= nil, true, "how big and what for")
    is(text:match("/proc"), nil, "what isn't files stays out"); is(text:match("Diary"), nil, "nor what your things are called"); is(text:match("loop"), nil, "links aren't followed")
    is(text:match("chroot/") or text:match("chroot%s") or text:match("base%-local") or text:match("base%-us"), nil, "nothing is counted twice"); is(text:match("7 MB"), nil, "nor in the sums"); is(text:match("/mnt/us%s+fuse") ~= nil, true, "the real one stays")
    is(text:match("Update files here: update_1.bin") ~= nil, true, "an update that waits is named")
end

os.execute("rm -r " .. dir)
print(string.format("plugin good: %d checks, slowest sudoku %.2fs", n, slowest))
os.exit(0)
