--[[
Picks up what KOReader already writes down while you read: minutes, words, highlights.
Only ever reads KOReader's files.
]]
local DataStorage = require("datastorage")
local DocSettings = require("docsettings")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local md5 = require("ffi/sha2").md5
local Store = require("tindle/store")

local Harvest = { ENOUGH = 10 * 60 } -- seconds of reading that count as having read

local function query(name, sql)
    local file = DataStorage:getSettingsDir() .. "/" .. name
    if lfs.attributes(file, "mode") ~= "file" then return end
    local db = require("lua-ljsqlite3/init").open(file, "ro")
    local ok, columns, rows = pcall(db.exec, db, sql)
    db:close()
    if not ok then logger.warn("Tindle:", name, columns) return end
    return columns, rows or 0
end

function Harvest.readingSeconds(day)
    local y, m, d = Store.parse(day)
    local from = os.time{ year = y, month = m, day = d, hour = 0 }
    local to = os.time{ year = y, month = m, day = d + 1, hour = 0 }
    local c = query("statistics.sqlite3", string.format("SELECT SUM(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d", from, to))
    return c and c[1] and tonumber(c[1][1]) or 0
end

-- KOReader has been counting since long before Tindle came along, so the calendar can start full:
-- for each past day, the book that got the most time.
function Harvest.history()
    local from, y, m, d = Store.file:readSetting("history") or 0, Store.parse(Store.today())
    local today = os.time{ year = y, month = m, day = d, hour = 0 }
    if from >= today then return end
    local c, rows = query("statistics.sqlite3", string.format(
        "SELECT p.start_time, p.duration, b.title FROM page_stat_data p JOIN book b ON b.id = p.id_book WHERE p.start_time >= %d AND p.start_time < %d", from, today))
    if not c then return end
    local days = {}
    for i = 1, rows do
        local day, title = Store.day(tonumber(c[1][i])), c[3][i] or ""
        if title:match("^[%w_%-]+$") and #title > 30 then title = "Manga" end -- a file name nobody would call a title
        days[day] = days[day] or {}
        days[day][title] = (days[day][title] or 0) + tonumber(c[2][i])
    end
    local ids = {}
    for _, item in ipairs(require("tindle/library").scan().all) do if item.rec.title then ids[item.rec.title:lower()] = item.id end end
    for day, books in pairs(days) do
        local best, all
        for title, seconds in pairs(books) do
            all = (all or 0) + seconds
            if not best or seconds > books[best] then best = title end
        end
        if all >= 60 and not Store.reading[day] then Store.put("r", day, { title = best, id = ids[best:lower()], seconds = all }) end
    end
    Store.keep("history", today)
end

function Harvest.reading()
    for _, day in ipairs{ Store.shift(Store.today(), -1), Store.today() } do
        if Harvest.readingSeconds(day) >= Harvest.ENOUGH then Store.autoDone("read", day) end
    end
end

-- KOReader keeps fifteen words either side; keep only the sentence the word was in.
function Harvest.sentence(before, after)
    before = (before or ""):gsub("%s*\n%s*", "\n"):match("([^\n]*)$")
    after = (after or ""):match("^%s*([^\n]*)")
    local from = 1
    for stop in before:gmatch("[.!?][\"')%]]*%s+()") do from = stop end
    local to = after:match("[.!?][\"')%]]*()%s") or after:match("[.!?][\"')%]]*()$")
    return before:sub(from), to and after:sub(1, to - 1) or after
end

function Harvest.words()
    local c, rows = query("vocabulary_builder.sqlite3",
        "SELECT word, prev_context, next_context, create_time, name FROM vocabulary LEFT JOIN title ON title_id = id")
    if not c then return end
    for i = 1, rows do
        local word = c[1][i]
        local id = word:lower():sub(1, 100)
        if #word < 100 and not Store.words[id] then
            local before, after = Harvest.sentence(c[2][i], c[3][i])
            Store.put("w", id, { word = word, before = before, after = after, added = tonumber(c[4][i]), book = c[5][i] })
        end
    end
end

-- Every word ever looked up, from before Tindle too. These come without their sentence.
function Harvest.lookups()
    local file = DataStorage:getSettingsDir() .. "/lookup_history.lua"
    local at = lfs.attributes(file, "modification")
    if not at or Store.file:readSetting("lookups") == at then return end
    for _, e in ipairs(require("luadata"):open(file, "LookupHistory"):readSetting("lookup_history") or {}) do
        local word = (e.word or ""):gsub("^%p+", ""):gsub("%p+$", "")
        local id = word:lower()
        if #word > 3 and #word < 40 and not word:find("%s") and not Store.words[id] and e.book_title ~= "KOReader Quickstart Guide" then
            Store.put("w", id, { word = word, added = tonumber(e.time) or 0, book = e.book_title ~= "Dictionary lookup" and e.book_title or nil })
        end
    end
    Store.keep("lookups", at)
end

-- Highlights, and how far each book has got, from every book that changed since last time.
function Harvest.highlights()
    local seen, Library = Store.file:readSetting("read_sidecars", {}), require("tindle/library")
    for _, item in ipairs(require("readhistory").hist) do
        local sidecar = DocSettings:findSidecarFile(item.file)
        local at = sidecar and lfs.attributes(sidecar, "modification")
        if at and seen[item.file] ~= at then
            local doc = DocSettings:open(item.file)
            local props = doc:readSetting("doc_props") or {}
            local book = props.title or item.text
            local known, far = Library.find(item.file), doc:readSetting("percent_finished")
            if known and far and known.rec.read ~= far then
                local rec = {}
                for k, v in pairs(known.rec) do rec[k] = v end
                rec.read = far
                Store.put("b", known.id, rec)
                Library.forget()
            end
            local here = {}
            for _i, a in ipairs(doc:readSetting("annotations") or {}) do
                if a.drawer and a.text and a.text ~= "" then
                    local id = md5(item.file .. (a.datetime or "") .. a.text:sub(1, 80)):sub(1, 20)
                    here[id] = true
                    local old = Store.highlights[id]
                    if not old or old.note ~= a.note or old.gone then
                        Store.put("h", id, { text = a.text:sub(1, 6000), note = a.note, book = book, author = props.authors,
                            chapter = a.chapter, page = a.pageno, on = a.datetime, file = md5(item.file):sub(1, 12) })
                    end
                end
            end
            local file = md5(item.file):sub(1, 12)
            for id, h in pairs(Store.highlights) do
                if h.file == file and not here[id] and not h.gone then
                    h.gone = true
                    Store.put("h", id, h)
                end
            end
            seen[item.file] = at
            Store.noted = true
        end
    end
end

-- Says whether anything new turned up.
function Harvest.all()
    local before = Store.lines + #(Store.pending or {})
    for _, name in ipairs{ "history", "reading", "words", "lookups", "highlights" } do
        local ok, err = pcall(Harvest[name])
        if not ok then logger.warn("Tindle couldn't collect", name, err) end
    end
    Store.save()
    return Store.lines > before
end

return Harvest
