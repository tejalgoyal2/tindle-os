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
os.execute("mkdir -p " .. dir .. "/tindle/looks && cp -R /ko/looks/sea /ko/looks/rooftops /ko/looks/clouds /ko/looks/quilt " .. dir .. "/tindle/looks/")
package.loaded["device"] = { getPowerDevice = function() return { getCapacity = function() return 80 end, isCharging = function() return false end } end }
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

-- How long the battery lasts
local Power = require("tindle/power")
local t0 = clock - 4 * 86400
local list = { { t0, 90, 0, "asleep" }, { t0 + 86400, 88, 0, "awake" }, { t0 + 86400 + 7200, 84, 0, "asleep" }, { t0 + 2 * 86400, 83, 1, "asleep" }, { t0 + 2 * 86400 + 3600, 100, 0, "asleep" }, { t0 + 3 * 86400 + 3600, 97, 0, "asleep" } }
local day, hour = Power.rate(list)
is(math.floor(hour * 10 + 0.5), 20, "two percent an hour while reading")
is(day > 3 and day < 6, true, "a few percent a day overall, charging left out")
is(Power.rate({ { t0, 90, 0, "awake" }, { t0 + 600, 90, 0, "awake" } }), nil, "says nothing before it knows")
is(Power.rate({}), nil, "or with nothing at all")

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
do -- every hour of every shape of month draws without a hole, and only in the sixteen greys
    local BB = require("ffi/blitbuffer")
    for _, look in ipairs{ "valley", "sea", "rooftops", "clouds" } do for _, hour in ipairs(Scene.HOURS) do for weeks = 4, 6 do
        local bb = BB.new(320, 300, BB.TYPE_BB8)
        Scene.land(bb, { W = 320, M = 12, look = look, lead = weeks < 6 and 2 or nil, days = 28, H = 300, year = 2027, month = weeks, weeks = weeks, first = 110, pitch = 30, hour = hour, cold = weeks == 4, moon = hour == "night" and 0.3 or nil, moon_x = 200, moon_y = 40, moon_r = 14 })
        for y = 0, 299, 7 do for x = 0, 319, 9 do is(bb:getPixel(x, y).a % 17, 0, "a grey the screen has") end end
        is(bb:getPixel(160, 299).a, 255, look .. " melts into the paper")
        bb:free()
    end end end
    for _, look in ipairs{ "notebook", "quilt" } do for upto = 0, 30, 15 do
        local bb = BB.new(320, 420, BB.TYPE_BB8)
        bb:fill(BB.COLOR_WHITE)
        local o = { W = 320, M = 12, H = 420, look = look, lead = 3, days = 30, weeks = 5, first = 110, pitch = 60, year = 2027, month = 4, hour = "day", upto = upto, now = true }
        local _far, weeks = Scene.shape(o)
        package.loaded["ui/renderimage"].renderSVGImageFile = function() end
        require("tindle/looks").get(look).paint(bb, o, weeks)
        bb:free()
    end end
end

-- Looks: the one you chose, or the valley when it isn't there or is broken
local Looks, lfs = require("tindle/looks"), require("libs/libkoreader-lfs")
is(Looks.get("sea").title, "Sea", "a look from the website")
is(Looks.get("nowhere").name, "valley", "one that hasn't arrived")
is(Looks.get("../../etc").name, "valley", "or isn't one")
util_write = function(path, text) local w = io.open(path, "w"); w:write(text); w:close() end
os.execute("mkdir -p " .. dir .. "/tindle/looks/bad " .. dir .. "/tindle/looks/worse")
util_write(dir .. "/tindle/looks/bad/look.lua", "this is not code")
util_write(dir .. "/tindle/looks/worse/look.lua", "return { title = 'Worse', shape = function() error('no') end }")
is(Looks.get("bad").name, "valley", "a damaged one makes way")
do
    local BB = require("ffi/blitbuffer")
    local bb, o = BB.new(320, 300, BB.TYPE_BB8), { W = 320, H = 300, M = 12, look = "worse", year = 2027, month = 1, weeks = 4, first = 110, pitch = 30, hour = "day" }
    is(#Scene.paint(bb, o, "test"), 4, "one that fails while drawing does too")
    is(o.look .. Looks.get("worse").name, "valleyvalley", "and isn't tried again")
    bb:free()
end
Store.put("s", "calendar", { look = "sea" }); is(Looks.now(), "sea", "what you chose"); is(Looks.missing(), false, "it's here")
Store.put("s", "calendar", { look = "moon" }); is(Looks.missing(), true, "this one has to come along")
is(Looks.list()[#Looks.list()][2], "moon", "and shows as coming")
Store.put("s", "calendar", {})

-- Settings: a choice made on the website wins over what the Kindle merely has, but not over a newer one
local Prefs = require("tindle/prefs")
do
    local real, set = G_reader_settings, {}
    G_reader_settings = { readSetting = function(_, k) return set[k] end, saveSetting = function(_, k, v) set[k] = v end, isFalse = function(_, k) return set[k] == false end, delSetting = function(_, k) set[k] = nil end, flush = function() end }
    Store.settings.reading, Store.settings.sleep = nil, { show = "month", at = 500 }
    Prefs.tell()
    is(Store.settings.reading.size .. "|" .. Store.settings.reading.at, "22|1", "what it merely has is told with an old date")
    is(Store.settings.sleep.after .. "|" .. Store.settings.sleep.at .. "|" .. Store.settings.sleep.show, "900|500|month", "new questions don't make an old answer newer")
    is(Store.accept({}, { rev = 5, changes = { { key = "s:reading", at = 900, data = { size = 33, lines = 90, footer = false, margins = "wide", clean = -4 } } } }), 1, "a choice from the website arrives")
    Prefs.apply()
    is(set.copt_font_size .. "|" .. set.copt_line_spacing .. "|" .. set.reader_footer_mode, "33|90|0", "and KOReader has it")
    is(set.copt_h_page_margins, nil, "nonsense is left alone")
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
    local body = json.encode{ ["look.lua"] = "return { title = 'Fog', shape = function() end }", ["dog.svg"] = "<svg/>" }
    Link.call = function(_, url) asked = asked + 1; is(url, "https://x/api/kindle/look/fog", "asks for the one you chose"); return 200, body end
    local site, reply = { url = "https://x", key = "k" }, { looks = { fog = sha2.sha256(body) }, changes = {} }
    is(Sync.look(site, reply, "fog"), "fog", "a look arrives"); is(Looks.get("fog").title, "Fog", "and is there")
    is(Sync.look(site, reply, "fog") or asked, 1, "but only once"); is(Looks.get("fog").name .. tostring(lfs.attributes(Looks.dir("sea"), "mode")), "fognil", "one at a time")
    is(Sync.look(site, { looks = { fog = "0" }, changes = {} }, "fog"), nil, "a damaged one is refused"); is(io.open(Looks.dir("fog") .. "/look.lua") ~= nil, true, "and the good one stays")
    is(Sync.look(site, reply, "valley"), nil, "our own need no fetching"); is(asked, 2, "nor asking")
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
game:tapped("fill"); for i = 1, 81 do if g.given[i] == 0 then is(bit.band(g.notes[i], bit.lshift(1, g.answer[i] - 1)) ~= 0, true, "filled notes hold the answer") end end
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
G_reader_settings = { readSetting = function(_, k) return settings[k] end }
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
Net.queryNetworkState = function() end
Net.restoreWifiAsync = function() log[#log + 1] = "on" end
Net.turnOffWifi = function() log[#log + 1] = "off"; wifi = false end
local told
wifi = true; Link.up(function(ok) told = ok end); is(told, true, "already on"); Link.down(); is(#log, 0, "yours stays as you left it")
wifi, told = false, nil; Link.up(function(ok) told = ok end); is(told, nil, "waits for it")
run(9, function(i) if i == 3 then wifi = true end end); is(told, true, "joins"); is(table.concat(log), "on", "without asking you"); Link.down(); is(table.concat(log), "onoff", "and off again after")
run(5); log, told = {}, nil; Link.up(function(ok) told = ok end); is(run(60) < 45, true, "gives up in time"); is(told, false, "and says so"); is(table.concat(log), "onoff", "with Wi-Fi off")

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

os.execute("rm -r " .. dir)
print(string.format("plugin good: %d checks, slowest sudoku %.2fs", n, slowest))
os.exit(0)
