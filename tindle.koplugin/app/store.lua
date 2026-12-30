--[[
What Tindle knows. Each kind of record has a letter, the same one the website uses:
  t things (to-dos and habits)   m marks (this thing, done on that day)
  e events from your calendar    h highlights    w words    r what you read, by day
  b books on this Kindle         s settings shared with the website    f time spent focused, by day
Every change gets a timestamp and waits in `dirty` until the website has seen it.

Years of records make big files, and this is a slow machine. So a change only adds a line to
a journal, and the big files are rewritten when nobody is waiting (tidy()).
]]
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local json = require("json")

local Store = { file = nil, rev = 0 }

local function now() return os.time() end

function Store.day(t) return os.date("%Y-%m-%d", t) end
function Store.today() return Store.day(now()) end
function Store.parse(day)
    local y, m, d = day:match("(%d+)-(%d+)-(%d+)")
    return tonumber(y), tonumber(m), tonumber(d)
end
-- Noon, so daylight saving can never push a date to its neighbour.
function Store.shift(day, n)
    local y, m, d = Store.parse(day)
    return Store.day(os.time{ year = y, month = m, day = d + n, hour = 12 })
end
-- How many days from one to the other.
function Store.between(a, b)
    local function noon(day) local y, m, d = Store.parse(day); return os.time{ year = y, month = m, day = d, hour = 12 } end
    return math.floor((noon(b) - noon(a)) / 86400 + 0.5)
end

local NAMES = { t = "things", m = "marks", e = "events", h = "highlights", w = "words", r = "reading", b = "books", s = "settings", f = "focus" }

function Store.open()
    if Store.file then return Store end
    local dir = DataStorage:getSettingsDir()
    Store.file = LuaSettings:open(dir .. "/tindle.lua") -- small things: address, key, sudoku
    Store.journal = dir .. "/tindle.journal"
    Store.kinds, Store.files, Store.stale, Store.lines = {}, {}, {}, 0
    for letter, name in pairs(NAMES) do
        Store.files[letter] = LuaSettings:open(dir .. "/tindle-" .. name .. ".lua")
        Store[name] = Store.files[letter]:readSetting("all", {})
        Store.kinds[letter] = Store[name]
    end
    Store.dirty = Store.file:readSetting("dirty", {})
    Store.rev = Store.file:readSetting("rev", 0)
    -- Anything written since the big files were last tidied.
    local f = io.open(Store.journal, "r")
    if f then
        for line in f:lines() do
            local ok, entry = pcall(json.decode, line) -- a line cut off by a dead battery is skipped
            if ok and type(entry) == "table" and Store.kinds[entry.k] and type(entry.d) == "table" then
                Store.kinds[entry.k][entry.i] = entry.d
                Store.dirty[entry.k .. ":" .. entry.i] = true
                Store.stale[entry.k] = true
                Store.lines = Store.lines + 1
            end
        end
        f:close()
    end
    Store.reindex()
    return Store
end

function Store.save()
    if not Store.pending then return end
    local f = io.open(Store.journal, "a")
    if f then
        f:write(table.concat(Store.pending, "\n"), "\n")
        f:close()
        Store.lines = Store.lines + #Store.pending
        Store.pending = nil
    end
end

-- Small notes to self, like when we last refreshed. Written at the next quiet moment.
function Store.keep(key, value)
    Store.file:saveSetting(key, value)
    Store.noted = true
end

-- Rewrite the big files and empty the journal. Call when nobody is waiting.
function Store.tidy()
    Store.save()
    if Store.lines == 0 and not next(Store.stale) then
        if Store.noted then Store.file:flush(); Store.noted = false end
        return
    end
    for letter in pairs(Store.stale) do Store.files[letter]:flush() end
    Store.file:saveSetting("dirty", Store.dirty)
    Store.file:saveSetting("rev", Store.rev)
    Store.file:flush()
    os.remove(Store.journal)
    Store.stale, Store.lines, Store.noted = {}, 0, false
end

-- by_day[day] = number done; done_on[id] = day a to-do was finished
function Store.reindex()
    Store.by_day, Store.done_on = {}, {}
    for key, mark in pairs(Store.marks) do
        if mark.done then
            local id, day = key:match("^(.-)|(.+)$")
            local thing = Store.things[id]
            if thing and (not thing.gone or thing.kind == "habit") then
                Store.by_day[day] = (Store.by_day[day] or 0) + 1
                if thing.kind ~= "habit" then Store.done_on[id] = day end
            end
        end
    end
end

local function touch(key)
    local letter, id = key:sub(1, 1), key:sub(3)
    Store.dirty[key] = true
    Store.stale[letter] = true
    Store.pending = Store.pending or {}
    Store.pending[#Store.pending + 1] = json.encode({ k = letter, i = id, d = Store.kinds[letter][id] })
end

-- Newer than what it replaces, also when the website's clock runs ahead of this one. Otherwise the
-- change would count as old news and never arrive.
local function stamp(before) return math.max(now(), (before and tonumber(before.at) or 0) + 1) end

-- Which parts of a setting were changed here. The website may have changed other parts of the same one in the
-- meantime, and knowing this neither loses the other's.
local function parts(id, before, after)
    local all = Store.file:readSetting("touched") or {}
    local mine = all[id] or {}
    for name, v in pairs(after) do if name ~= "at" and (not before or before[name] ~= v) then mine[name] = true end end
    for name in pairs(before or {}) do if name ~= "at" and after[name] == nil then mine[name] = true end end
    all[id] = next(mine) and mine or nil
    Store.keep("touched", all)
end

-- Change any record and queue it for the website.
function Store.put(letter, id, data, at)
    if letter == "s" then parts(id, Store.kinds.s[id], data) end
    data.at = at or stamp(Store.kinds[letter][id])
    Store.kinds[letter][id] = data
    touch(letter .. ":" .. id)
end

-- Some habits can tell by themselves when they're done.
function Store.guessAuto(text)
    local s = " " .. text:lower() .. " "
    if s:match("%Wread%W") or s:match("%Wreading%W") then return "read" end
    if s:match("%Wsudoku%W") then return "sudoku" end
    if s:match("%Wpuzzles?%W") then return "puzzle" end
    if s:match("%Wwords?%W") or s:match("%Wvocab") then return "words" end
end

function Store.autoDone(what, day)
    for id, t in pairs(Store.things) do
        -- A mark that already exists wins, so unticking by hand sticks.
        if t.auto == what and Store.due(t, day) and not Store.marks[id .. "|" .. day] then Store.setDone(id, day, true) end
    end
end

-- Is this habit meant for this day? `on` lists weekdays, 1 = Sunday; none means every day.
function Store.due(t, day)
    if t.kind ~= "habit" or t.day > day or (t.gone and t.gone <= day) then return false end
    if type(t.on) ~= "string" or t.on == "" then return true end
    local y, m, d = Store.parse(day)
    return t.on:find(tostring(os.date("*t", os.time{ year = y, month = m, day = d, hour = 12 }).wday), 1, true) ~= nil
end

local seq = 0
function Store.add(text, kind, day, extra)
    seq = seq + 1
    local id = string.format("k%x%x%03x", now(), seq, math.random(0, 4095))
    local thing = { id = id, text = text, kind = kind or "todo", day = day or Store.today(), at = now() }
    if thing.kind == "habit" then thing.auto = Store.guessAuto(text) end
    for k, v in pairs(extra or {}) do thing[k] = v end
    Store.things[id] = thing
    touch("t:" .. id)
    Store.reindex()
    Store.save()
    return thing
end

function Store.remove(id)
    local thing = Store.things[id]
    if not thing then return end
    thing.gone = Store.today()
    thing.at = stamp(thing)
    touch("t:" .. id)
    Store.reindex()
    Store.save()
end

function Store.isDone(id, day)
    local thing = Store.things[id]
    if thing and thing.kind ~= "habit" then return Store.done_on[id] ~= nil end
    local mark = Store.marks[id .. "|" .. day]
    return mark ~= nil and mark.done
end

function Store.setDone(id, day, done)
    local thing = Store.things[id]
    if not thing then return end
    -- A to-do is finished once, on whatever day that happened.
    if thing.kind ~= "habit" and not done then day = Store.done_on[id] or day end
    local key = id .. "|" .. day
    local before = Store.marks[key] and Store.marks[key].done
    Store.marks[key] = { done = done, at = stamp(Store.marks[key]) }
    touch("m:" .. key)
    if done ~= (before or false) then
        Store.by_day[day] = math.max(0, (Store.by_day[day] or 0) + (done and 1 or -1))
        if thing.kind ~= "habit" then Store.done_on[id] = done and day or nil end
    end
    Store.save()
end

function Store.list(day)
    local today, out = Store.today(), {}
    for id, t in pairs(Store.things) do
        local show
        if t.kind == "habit" then
            show = Store.due(t, day)
        elseif not t.gone then
            local done_on = Store.done_on[id]
            if done_on then
                show = done_on == day
            else -- unfinished to-dos follow you to today
                show = t.day == day and day >= today or (day == today and t.day < today)
            end
        end
        if show then out[#out + 1] = t end
    end
    for _, e in pairs(Store.events) do
        if e.day == day and not e.gone then out[#out + 1] = { kind = "event", text = e.text, time = e.time, day = day, at = 0, id = e.text } end
    end
    local order = { event = 1, todo = 2, habit = 3 }
    table.sort(out, function(a, b)
        if a.kind ~= b.kind then return order[a.kind] < order[b.kind] end
        if (a.time or "") ~= (b.time or "") then return (a.time or "~") < (b.time or "~") end
        if a.at ~= b.at then return a.at < b.at end
        return a.id < b.id
    end)
    return out
end

-- How a day went: done, out of how many. Events don't count; you can't tick a meeting.
function Store.score(day)
    local done, all, events = 0, 0, 0
    for _, t in ipairs(Store.list(day)) do
        if t.kind == "event" then events = events + 1
        else
            all = all + 1
            if Store.isDone(t.id, day) then done = done + 1 end
        end
    end
    return done, all, events
end

function Store.habits()
    local out = {}
    for _, t in pairs(Store.things) do if t.kind == "habit" and not t.gone then out[#out + 1] = t end end
    table.sort(out, function(a, b) return a.at == b.at and a.id < b.id or a.at < b.at end)
    return out
end

function Store.count(day) return Store.by_day[day] or 0 end

-- Times in a row up to `day`. Days it isn't meant for don't count, and today isn't lost yet.
function Store.streak(id, day)
    local t, n, d = Store.things[id], 0, day
    if not Store.isDone(id, d) then d = Store.shift(d, -1) end
    for _ = 1, 3700 do
        if d < t.day then break end
        if Store.isDone(id, d) then n = n + 1 elseif Store.due(t, d) then break end
        d = Store.shift(d, -1)
    end
    return n
end

-- Sync: hand over what changed, take what's newer.
local function record(key) return Store.kinds[key:sub(1, 1)], key:sub(3) end

function Store.changes()
    local out, touched = {}, Store.file:readSetting("touched") or {}
    for key in pairs(Store.dirty) do
        local where, id = record(key)
        if where[id] then
            local fields
            if key:sub(1, 1) == "s" and touched[id] then fields = {}; for name in pairs(touched[id]) do fields[#fields + 1] = name end end
            out[#out + 1] = { key = key, at = where[id].at, data = where[id], fields = fields }
        end
    end
    return out
end

function Store.dirtyAll()
    for _, letter in ipairs{ "t", "m", "h", "w", "r", "b", "s", "f" } do
        for id in pairs(Store.kinds[letter]) do Store.dirty[letter .. ":" .. id] = true end
    end
end

function Store.accept(sent, reply)
    for _, c in ipairs(sent) do
        local where, id = record(c.key)
        -- Changed again while the sync was running? Then it still has to go.
        if where[id] and where[id].at == c.at then
            Store.dirty[c.key] = nil
            if c.fields then local all = Store.file:readSetting("touched") or {}; all[id] = nil; Store.keep("touched", all) end
        end
    end
    local news = 0
    for _, c in ipairs(reply.changes or {}) do
        local where, id = record(c.key)
        if where and (not where[id] or where[id].at <= c.at) then
            where[id] = c.data
            where[id].at = c.at
            if c.key:sub(1, 1) == "e" and c.data.gone then where[id] = nil end -- an appointment that's off needs no memory
            Store.dirty[c.key] = nil
            Store.stale[c.key:sub(1, 1)] = true
            news = news + 1
        end
    end
    Store.rev = reply.rev or Store.rev
    if news > 0 then Store.reindex() end
    Store.lines = Store.lines + 1 -- what was sent and received has to be remembered too
    Store.tidy()
    return news
end

return Store
