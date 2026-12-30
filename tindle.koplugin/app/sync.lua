--[[
Talks to the Tindle website. The Kindle always starts the conversation, so nothing listens
on it. The work happens in a separate process, so the screen never freezes and its memory is
given back the moment it ends.
]]
local ffiutil = require("ffi/util")
local json = require("json")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local on = require("tindle/on")
local util = require("util")
local Clock = require("tindle/clock")
local Link = require("tindle/link")
local Safe = require("tindle/safe")
local Store = require("tindle/store")

local Sync = { running = false }

function Sync.settings() return Store.file:readSetting("website", {}) end
function Sync.paired() local s = Sync.settings() return s.url and s.key end
function Sync.last() return Store.file:readSetting("synced") or 0 end
-- Something here the website hasn't heard of yet: a book that just arrived, or one that just left.
function Sync.owes() return next(Store.dirty) ~= nil end

local function fetch(url, key, file, size)
    local f = io.open(file .. ".part", "wb")
    if not f then return false end
    local code = Link.call("GET", url, key, nil, require("ltn12").sink.file(f), 900)
    if code == 200 and (not size or lfs.attributes(file .. ".part", "size") == size) then
        return os.rename(file .. ".part", file)
    end
    os.remove(file .. ".part")
    return false
end

-- A newer Tindle: fetch what changed, check every byte and that it all reads as code, and only
-- then give it its real name. Whatever interrupts this, the version you have is untouched.
function Sync.stage(site, n)
    local sha256 = require("ffi/sha2").sha256
    local code, text = Link.call("GET", site.url .. "/api/kindle/app", site.key)
    if code ~= 200 then return nil, "list: " .. tostring(code or text) end
    local list = json.decode(text)
    if list.build ~= n then return nil, "another version" end
    local final = on.builds .. "/" .. n
    local dir = final .. ".part"
    if lfs.attributes(dir, "mode") then ffiutil.purgeDir(dir) end
    for _, f in ipairs(list.files) do
        if not f.name:match("^[%w%-/]+%.?%w*$") or f.name:sub(1, 1) == "/" then return nil, "odd name" end
        util.makePath((dir .. "/" .. f.name):match("^(.*)/"))
        local bytes = util.readFromFile(on.dir .. "/" .. f.name)
        if not bytes or sha256(bytes) ~= f.sha then
            local got, body = Link.call("GET", site.url .. "/api/kindle/app/" .. f.sha, site.key, nil, nil, 120)
            if got ~= 200 or sha256(body) ~= f.sha then return nil, "damaged: " .. f.name end
            bytes = body
        end
        if f.name:match("%.lua$") and not loadstring(bytes) then return nil, "not code: " .. f.name end
        if not util.writeToFile(bytes, dir .. "/" .. f.name, true) then return nil, "no room" end
    end
    if not lfs.attributes(dir .. "/app.lua") then return nil, "incomplete" end
    if lfs.attributes(final, "mode") then ffiutil.purgeDir(final) end
    if not os.rename(dir, final) then return nil, "couldn't be put in place" end
    ffiutil.fsyncDirectory(on.builds)
    return n
end

-- The look you chose on the website, unless it's one of our own two. Fetched when it's new or was
-- changed, checked, and only then put in the place of the one before it.
function Sync.look(site, reply, wanted)
    for _, c in ipairs(reply.changes or {}) do if c.key == "s:calendar" and type(c.data) == "table" then wanted = c.data.look end end
    local Looks, sha = require("tindle/looks"), type(reply.looks) == "table" and wanted and reply.looks[wanted]
    -- The website doesn't have that one any more: back to the valley.
    if type(reply.looks) == "table" and next(reply.looks) and wanted and not Looks.isOwn(wanted) and not sha then reply.look_gone = wanted return end
    if not sha or not wanted:match("^%w+$") or util.readFromFile(Looks.dir(wanted) .. "/sha") == sha then return end
    local code, body = Link.call("GET", site.url .. "/api/kindle/look/" .. wanted, site.key)
    if code ~= 200 or require("ffi/sha2").sha256(body) ~= sha then return nil, "the look " .. wanted .. " didn't arrive whole" end
    local dir, part = Looks.dir(""), Looks.dir(wanted) .. ".part"
    if lfs.attributes(part, "mode") then ffiutil.purgeDir(part) end
    util.makePath(part)
    for name, text in pairs(json.decode(body)) do
        if not name:match("^[%w%-]+%.%a+$") then return nil, "odd name" end
        if name:match("%.lua$") and not loadstring(text) then return nil, "not code: " .. name end
        if not util.writeToFile(text, part .. "/" .. name, true) then return nil, "no room" end
    end
    util.writeToFile(sha, part .. "/sha", true)
    -- One of these at a time is enough; the website keeps the others.
    for name in lfs.dir(dir) do if name:match("^%w") and name ~= wanted .. ".part" then ffiutil.purgeDir(dir .. name) end end
    return os.rename(part, Looks.dir(wanted)) and wanted
end

-- The fronts you chose for your manga. A picture you gave the website is fetched once and kept.
function Sync.fronts(site, reply)
    local Library, manga = require("tindle/library"), Store.settings.manga
    for _, c in ipairs(reply.changes or {}) do if c.key == "s:manga" and type(c.data) == "table" then manga = c.data end end
    local n = 0
    for _, id in pairs(type(manga) == "table" and type(manga.fronts) == "table" and manga.fronts or {}) do
        if Library.isId(id) and not lfs.attributes(Library.coverFile(id), "mode") and n < 30 then
            n = n + 1
            fetch(site.url .. "/api/kindle/covers/" .. id, site.key, Library.coverFile(id))
        end
    end
end

-- A small copy of a wallpaper, for the website to show. The real one only lives here.
local function little(file)
    local Art = require("tindle/art")
    local bb = Art.open(file)
    if not bb then return end
    local w = math.min(480, bb:getWidth())
    local small = require("ui/renderimage"):scaleBlitBuffer(bb, w, math.floor(bb:getHeight() * w / bb:getWidth() + 0.5), true)
    local out = Art.dir("tmp") .. "little.jpg"
    os.remove(out)
    small:writeToFile(out, "jpg", 80, true)
    small:free()
    local bytes = util.readFromFile(out, "rb")
    os.remove(out)
    return bytes
end
local function show(site, id, name)
    local file = require("tindle/art").dir("walls") .. id
    local size = lfs.attributes(file, "size")
    local ok, bytes = pcall(little, file)
    if not size or not ok or not bytes then return end
    return Link.call("PUT", site.url .. "/api/kindle/pictures/" .. id .. "?small=" .. size .. "&name=" .. tostring(name or ""):gsub("[^%w]", function(c) return ("%%%02X"):format(c:byte()) end), site.key, bytes)
end

-- Wallpapers you kept or removed on the Kindle. Gives back the ones the website knows about now, and the ones
-- it won't have (too big, or a hundred already): those stay on the Kindle only and aren't sent again. The
-- others wait for the next time.
local function walls(site, new, gone)
    local dir, told, refused = require("tindle/art").dir("walls"), {}, {}
    for id, name in pairs(new) do if name then
        local there = lfs.attributes(dir .. id, "mode") == "file"
        local code = there and show(site, id, name)
        if not there or code == 200 then told[#told + 1] = id elseif code == 400 or code == 507 then refused[#refused + 1] = id end
    end end
    for id in pairs(gone) do if Link.call("DELETE", site.url .. "/api/kindle/pictures/" .. id, site.key) == 200 then told[#told + 1] = id end end
    return { told = told, refused = refused }
end

-- Runs in the child process: swap changes, then fetch each waiting book, wallpaper, cover and update.
local function work(site, body, covers, wanted, tell, again)
    local begun = os.time()
    local new, gone = Store.file:readSetting("walls_new") or {}, Store.file:readSetting("walls_gone") or {}
    local fine, told = pcall(walls, site, new, gone)
    local code, text = Link.call("POST", site.url .. "/api/kindle/sync", site.key, body)
    if code ~= 200 then return { error = code == 401 and "unpaired" or "offline", detail = tostring(code or text) } end
    local reply = json.decode(text)
    if tonumber(reply.now) then reply.off = tonumber(reply.now) - os.time() end -- how far this clock is behind
    reply.got, reply.shared, reply.walls = {}, {}, fine and told.told or {}
    reply.refused = fine and told.refused or {}
    local Art, Library = require("tindle/art"), require("tindle/library")
    for i, book in ipairs(reply.books or {}) do
        tell(i .. "/" .. #reply.books)
        local at, relative = site.url .. "/api/kindle/books/" .. book.id, Library.placeFor(book)
        if fetch(at, site.key, Library.root() .. "/" .. relative, book.size) then
            if book.cover == 1 then fetch(at .. "/cover", site.key, Library.coverFile(Library.id(relative))) end
            Link.call("POST", at .. "/got", site.key, "{}") -- only now may the website let go of its copy
            reply.got[#reply.got + 1] = { name = book.name:gsub("%.%w+$", ""), id = Library.id(relative), series = book.shelf == "manga" and book.series or nil }
        else -- it stays there for next time, and the website can say why it isn't here
            local free = require("tindle/facts").disk()
            Link.call("POST", at .. "/got", site.key, json.encode{ failed = free and free < (tonumber(book.size) or 0) * 1.1 and "room" or "broken" })
        end
    end
    for _, id in ipairs(covers) do
        local bytes = util.readFromFile(Library.coverFile(id))
        if bytes and Link.call("PUT", site.url .. "/api/kindle/covers/" .. id, site.key, bytes) == 200 then reply.shared[#reply.shared + 1] = id end
    end
    -- Wallpapers here should match the ones there.
    local dir, keep = Art.dir("walls"), {}
    for id in pairs(new) do keep[id] = true end -- kept here a moment ago; it may not have got through
    for _, p in ipairs(reply.pictures or {}) do
        keep[p.id] = true
        if not gone[p.id] then
            local here = lfs.attributes(dir .. p.id, "size") == p.size
            if p.kept == 1 then -- the website only has the small copy. When the real one is gone, so is that
                if not lfs.attributes(dir .. p.id, "mode") and not new[p.id] then Link.call("DELETE", site.url .. "/api/kindle/pictures/" .. p.id, site.key) end
            else
                here = here or fetch(site.url .. "/api/kindle/pictures/" .. p.id, site.key, dir .. p.id, p.size)
                if here then show(site, p.id) end -- it's safely here, so there the small one will do
            end
        end
    end
    if reply.pictures then
        for name in lfs.dir(dir) do if name:sub(1, 1) ~= "." and not keep[name] and not name:match("%.part$") and (lfs.attributes(dir .. name, "modification") or 0) < begun then os.remove(dir .. name) end end
    end
    pcall(Sync.fronts, site, reply) -- a front that doesn't arrive waits for the next sync
    local ok, look, why = pcall(Sync.look, site, reply, wanted)
    reply.look, reply.looks = ok and look or nil, nil
    if not ok or why then reply.trouble = tostring(ok and why or look) end
    local build = reply.build
    reply.build = nil
    local bad = util.readFromFile(on.builds .. "/bad") or "" -- one that wouldn't start here isn't fetched twice
    if build and build > on.n and not again and not ("\n" .. bad):find("\n" .. build .. "\n", 1, true) then
        tell("update")
        local why_not
        reply.build, why_not = Sync.stage(site, build)
        reply.trouble = why_not or reply.trouble
    end
    return reply
end

local function device()
    local Library, ok, facts = require("tindle/library"), pcall(require("tindle/facts").device)
    if not ok then facts = {} end
    local file = G_reader_settings:readSetting("lastfile")
    local open = file and lfs.attributes(file, "mode") == "file" and Library.find(file)
    facts.build, facts.problem, facts.reading = on.n, on.problem, open and open.id or nil
    return facts
end

-- `tell` hears how it's going, `done` how it went. `again` is the round right after another one.
function Sync.run(tell, done, again)
    if Sync.running or not Sync.paired() then return false end
    Sync.running = true
    local site, sent = Sync.settings(), Store.changes()
    local body = json.encode({ since = Store.rev, changes = #sent > 0 and sent or nil, device = device() })
    local covers, wanted = require("tindle/library").toShare(), require("tindle/looks").now()
    local answer = require("tindle/art").dir("tmp") .. "sync.json" -- never in KOReader's cache folder: it keeps a list of what's there
    os.remove(answer)
    os.remove(answer .. ".now")
    local pid = ffiutil.runInSubProcess(function()
        local ok, result = pcall(work, site, body, covers, wanted, function(what) util.writeToFile(what, answer .. ".now") end, again)
        if not ok then result = { error = "offline", detail = tostring(result) } end
        util.writeToFile(json.encode(result), answer .. ".tmp")
        os.rename(answer .. ".tmp", answer)
    end)
    if not pid then Sync.running = false return false end
    local waited, said = 0, nil
    local function poll()
        local now = util.readFromFile(answer .. ".now")
        if now and now ~= "" and now ~= said then said = now; tell(now) end
        if not ffiutil.isSubProcessDone(pid) then
            waited = waited + 1
            if waited > 1200 then ffiutil.terminateSubProcess(pid) end
            Safe.later(1, "sync", poll)
            return
        end
        os.remove(answer .. ".now")
        Sync.running = false
        local text = util.readFromFile(answer)
        os.remove(answer)
        local ok, reply = pcall(json.decode, text or "")
        if not ok or type(reply) ~= "table" then reply = { error = "offline" } end
        if reply.error then
            logger.warn("Tindle sync:", reply.error, reply.detail)
        else
            if reply.trouble then logger.warn("Tindle update:", reply.trouble) end
            on.problem = nil
            require("tindle/library").wasShared(reply.shared) -- a cover that came along with a book goes back up under its own name
            for _, which in ipairs{ "walls_new", "walls_gone" } do
                local list = Store.file:readSetting(which) or {}
                for _, id in ipairs(reply.walls or {}) do list[id] = nil end
                if which == "walls_new" then for _, id in ipairs(reply.refused or {}) do list[id] = list[id] and false end end
                Store.keep(which, next(list) and list or nil)
            end
            Safe.call("the clock", Clock.learn, reply.zone, reply.off)
            Store.keep("synced", os.time())
            if type(reply.claude) == "table" then Store.keep("claude", reply.claude) end
            reply.news = Store.accept(sent, reply)
        end
        done(reply)
    end
    Safe.later(0.5, "sync", poll)
    return true
end

-- Trade the short code shown on the website for this Kindle's own key.
function Sync.pair(url, code)
    url = url:gsub("%s", ""):gsub("/+$", "")
    -- Without the lock (https) somebody on the same Wi-Fi could answer instead of your website. Only a
    -- computer at home may do without.
    local host = url:match("^http://([^/:]+)")
    if host and not (host == "localhost" or host:match("^127%.") or host:match("^10%.") or host:match("^192%.168%.") or host:match("%.local$") or host == "host.docker.internal") then url = url:gsub("^http:", "https:") end
    if not url:match("^https?://") then url = "https://" .. url end
    local status, text = Link.call("POST", url .. "/api/pair", nil, json.encode({ ["for"] = "kindle", code = (code:upper():gsub("[^%w]", "")) }), nil, 20)
    if status ~= 200 then return false, status and "code" or "offline" end
    Store.file:saveSetting("website", { url = url, key = json.decode(text).key })
    Store.file:delSetting("shared") -- this website has none of the covers yet
    Store.rev = 0
    Store.dirtyAll()
    Store.lines = Store.lines + 1
    Store.tidy()
    return true
end

return Sync
