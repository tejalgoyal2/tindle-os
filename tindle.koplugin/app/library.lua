--[[
What's on the Kindle, in shelves:
  Tindle/Books/…   Tindle/Articles/…   Tindle/Artifacts/…   Tindle/Manga/<series>/<chapters>
and next to it everything already in your books folder, where a folder of books is one group.
Folders are the truth, so files copied over USB are sorted the same way.
]]
local Device = require("device")
local DocSettings = require("docsettings")
local json = require("json")
local lfs = require("libs/libkoreader-lfs")
local md5 = require("ffi/sha2").md5
local util = require("util")
local Art = require("tindle/art")
local Store = require("tindle/store")

local Library = { SHELVES = { books = "Books", manga = "Manga", articles = "Articles", artifacts = "Artifacts" } }
local KINDS = { epub = 1, pdf = 1, cbz = 2, cbr = 2, cbt = 2, mobi = 1, azw = 1, azw3 = 1, fb2 = 1, txt = 1, djvu = 1, docx = 1, rtf = 1, html = 1, htm = 1 }

function Library.home() return ((G_reader_settings:readSetting("home_dir") or Device.home_dir or "."):gsub("/+$", "")) end
function Library.root() return Library.home() .. "/Tindle" end

-- Same rules as website/public/names.js; both are checked against website/test/names.json.
local CHAPTER, VOLUME = { "chapters", "chapter", "chap", "ch", "c", "episode", "ep", "#" }, { "volumes", "volume", "vol", "v", "tome", "book" }
local function find(plain, words)
    local low, best = " " .. plain:lower(), nil
    for _, word in ipairs(words) do
        local at, stop, number = low:find("[^%a]" .. word .. "[%s%.]*(%d+%.?%d*)")
        if at and (not best or at < best.at) then
            local to = low:match("^%s*[-~]%s*[chv]*%.?(%d+%.?%d*)", stop + 1) or low:match("^–(%d+)", stop + 1)
            best = { at = at, number = number, to = to }
        end
    end
    return best
end
function Library.readName(file, folder)
    folder = folder or ""
    local plain = file:gsub("%.%w+$", ""):gsub("_", " "):gsub("%b[]", " "):gsub("%b{}", " "):gsub("%b()", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    local ch, vol = find(plain, CHAPTER), find(plain, VOLUME)
    local hit = ch or vol
    if not hit then
        local at, _stop, number = (" " .. plain):find("[%s-](%d+%.?%d*)$")
        if at then hit = { at = at, number = number } end
    end
    if not hit then return { series = folder ~= "" and folder or plain } end
    local from = math.min(ch and ch.at or 1e9, vol and vol.at or 1e9, hit.at)
    local series = plain:sub(1, from - 1):gsub("[%s%-:,%.]+$", "")
    local number, to = tonumber((hit.number:gsub("%.$", ""))), hit.to and tonumber(hit.to)
    local label = to and to > number and string.format("%g–%g", number, to) or string.format("%g", number)
    return { series = series ~= "" and series or folder ~= "" and folder or plain, number = number, label = label }
end

-- "Lanterns -- Wren, Ada -- 2007.epub" is called Lanterns until the book says otherwise.
function Library.plainTitle(name)
    local t = name:gsub("%.%w+$", ""):gsub("%s+%-%-%s.*$", ""):gsub("_", " "):gsub("%s+", " ")
    return t ~= "" and t or name
end

function Library.id(relative) return md5(relative):sub(1, 16) end
function Library.coverFile(id) return Art.dir("covers") .. id end

-- Where a book from the website goes. Used by the sync process too.
function Library.placeFor(book)
    local shelf = Library.SHELVES[book.shelf] and book.shelf or "books"
    local dir = Library.SHELVES[shelf]
    if shelf == "manga" then dir = dir .. "/" .. util.getSafeFilename(book.series or Library.readName(book.name).series, Library.root()) end
    util.makePath(Library.root() .. "/" .. dir)
    return dir .. "/" .. util.getSafeFilename(book.name, Library.root() .. "/" .. dir)
end

-- What a file's place says about it. Paths are kept relative to Tindle's own folder.
local function look(relative, file)
    local name = relative:match("[^/]+$")
    local kind = KINDS[(name:match("%.(%w+)$") or ""):lower()]
    if not kind then return end
    local mine = relative:sub(1, 3) ~= "../"
    local top, rest = relative:match("^(%w+)/(.+)$")
    local low = (top or ""):lower()
    local shelf = mine and Library.SHELVES[low] == top and low or "books"
    if kind == 2 then shelf = "manga" end
    local inside = mine and Library.SHELVES[low] and rest or mine and relative or relative:sub(4)
    local item = { file = file, name = name, shelf = shelf, id = Library.id(relative), series = inside:match("([^/]+)/[^/]+$") }
    if shelf == "manga" then
        local n = Library.readName(name, item.series)
        item.series, item.number, item.label = item.series or n.series, n.number, n.label
    end
    item.rec = Store.books[item.id]
    return item
end

local function walk(dir, relative, deep, out)
    if deep > 4 or lfs.attributes(dir, "mode") ~= "directory" then return end
    for name in lfs.dir(dir) do
        if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then
            local path = dir .. "/" .. name
            local known = KINDS[(name:match("%.(%w+)$") or ""):lower()] and lfs.attributes(path)
            if known and known.mode == "file" then
                out[#out + 1] = look(relative .. name, path)
                out[#out].size = known.size
            elseif not (relative == "../" and name == "Tindle") then walk(path, relative .. name .. "/", deep + 1, out) end
        end
    end
end

local kept -- the last look at the folders; forgotten whenever they may have changed
function Library.forget() kept = nil end

-- Walks the folders only; progress comes from our own records, so 500 chapters stay quick.
function Library.scan()
    if kept then return kept end
    util.makePath(Library.root())
    local all = {}
    walk(Library.root(), "", 0, all)
    walk(Library.home(), "../", 0, all)
    local out, groups = { books = {}, articles = {}, artifacts = {}, manga = {}, all = all, by = {} }, {}
    local natural = require("sort").natsort_cmp()
    for _, item in ipairs(all) do
        if not item.rec or item.rec.gone then Library.note(item) end
        if item.rec.size ~= item.size then -- a second newer than it was, so it never beats a choice made on the website
            local rec = {}
            for k, v in pairs(item.rec) do rec[k] = v end
            rec.size, item.rec = item.size, rec
            Store.put("b", item.id, rec, (rec.at or 0) + 1)
        end
        item.at = item.rec.on or 0
        out.by[item.id] = item
        if item.series then
            local key = item.shelf .. "/" .. item.series
            local g = groups[key]
            if not g then g = { name = item.series, items = {} }; groups[key] = g; table.insert(out[item.shelf], g) end
            g.items[#g.items + 1] = item
        else table.insert(out[item.shelf], item) end
    end
    for _, g in pairs(groups) do
        table.sort(g.items, function(a, b)
            if a.number and b.number and a.number ~= b.number then return a.number < b.number end
            return natural(a.name, b.name)
        end)
        g.at, g.done = 0, 0
        for i, item in ipairs(g.items) do
            g.at = math.max(g.at, item.at)
            if (item.rec.read or 0) > 0.97 then g.done = g.done + 1 end
            if item.at > 0 and item.at == g.at then g.last = i end
        end
    end
    -- A folder with a single book in it is just that book.
    for _, shelf in ipairs{ "books", "articles", "artifacts" } do
        for i, g in ipairs(out[shelf]) do if g.items and #g.items == 1 then out[shelf][i] = g.items[1] end end
    end
    for _, shelf in ipairs{ "books", "articles", "artifacts", "manga" } do
        table.sort(out[shelf], function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return natural(a.name, b.name)
        end)
    end
    -- What we have written down but isn't here any more was moved or deleted some other way. The website
    -- hears that it's gone, or it would list it for ever.
    if #all > 0 then
        for id, rec in pairs(Store.books) do if not rec.gone and not out.by[id] then Library.lost(id, rec) end end
    end
    Store.save()
    kept = out
    return out
end
function Library.lost(id, rec)
    Store.put("b", id, { name = rec.name, shelf = rec.shelf, series = rec.series, gone = true })
    os.remove(Library.coverFile(id))
    local shared = Store.file:readSetting("shared", {})
    shared[id] = nil
end

-- First time we see a file: take what KOReader already knows about it.
function Library.note(item)
    local rec = { name = item.name, shelf = item.shelf, series = item.series, number = item.number, label = item.label,
        title = Library.plainTitle(item.name), read = 0, size = item.size or lfs.attributes(item.file, "size") }
    if DocSettings:hasSidecarFile(item.file) then
        local doc = DocSettings:open(item.file)
        local props = doc:readSetting("doc_props") or {}
        rec.title, rec.author, rec.read = props.title or rec.title, props.authors, doc:readSetting("percent_finished") or 0
        local at = lfs.attributes(DocSettings:findSidecarFile(item.file) or "", "modification")
        if rec.read > 0 then rec.on = at end
    end
    if rec.author then rec.author = rec.author:gsub("\n", ", ") end
    item.rec = rec
    Store.put("b", item.id, rec)
end

function Library.find(file)
    local root, home = Library.root() .. "/", Library.home() .. "/"
    local relative
    if file:sub(1, #root) == root then relative = file:sub(#root + 1)
    elseif file:sub(1, #home) == home then relative = "../" .. file:sub(#home + 1) end
    local item = relative and look(relative, file)
    if item and (not item.rec or item.rec.gone) and lfs.attributes(file, "mode") == "file" then Library.note(item) end
    if item and not item.rec then return end -- KOReader remembers it, but it isn't here
    return item
end

-- How much room things take: a book, a series or a folder in bytes, and bytes as words.
function Library.weight(b)
    if not b.items then return b.size or b.rec and b.rec.size or 0 end
    local all = 0
    for _, it in ipairs(b.items) do all = all + Library.weight(it) end
    return all
end
function Library.big(bytes)
    if bytes >= 1e9 then return string.format("%.1f GB", bytes / 1e9) end
    return bytes >= 1e6 and math.floor(bytes / 1e6 + 0.5) .. " MB" or math.max(1, math.floor(bytes / 1e3 + 0.5)) .. " KB"
end

function Library.isId(id) return type(id) == "string" and #id == 16 and not id:find("%X") end

-- How manga stand on the shelf: "box", "cover" or "spines".
function Library.mangaStyle()
    local style = (Store.settings.manga or {}).style
    return (style == "cover" or style == "spines") and style or "box"
end
local tried = {} -- files that were opened for their cover since the start; once is enough, also when it failed

-- Chapters don't say which volume they're from. But the first one of a volume begins with its cover, and a
-- painted cover is easy to tell from a page of ink (Art.soft). That's noted as `opens` in the chapter's
-- record, once, when its picture is made; on its card you can say otherwise.
-- So this is the chapter that carries the cover of the volume you're in.
function Library.opener(series)
    local _item, at = Library.continue(series)
    for i = at, 1, -1 do if series.items[i].rec.opens then return series.items[i] end end
    return series.items[1]
end
-- The chapters that still have to be looked at before that's certain: from yours back to a known one.
function Library.unsure(series)
    local out, seen = {}, Store.file:readSetting("looked", {})
    local _item, at = Library.continue(series)
    for i = at, math.max(1, at - 14), -1 do
        local item = series.items[i]
        if item.rec.opens then break end
        if not seen[item.id] and not tried[item.id] and item.rec.opens == nil then out[#out + 1] = item end
    end
    return out
end
-- The picture for a series: the one you chose on the website, or else the cover of the volume you're in.
-- Gives its id, the chosen id when there is one, and the chapter it would come from otherwise.
function Library.front(series)
    local fronts, own = (Store.settings.manga or {}).fronts, Library.opener(series)
    local id = type(fronts) == "table" and fronts[series.name]
    if not Library.isId(id) then return own.id, nil, own end
    if lfs.attributes(Library.coverFile(id), "mode") == "file" then return id, id, own end
    return own.id, id, own
end

-- The chapter to read next: the one you're in, or the one after the last you finished.
function Library.continue(series)
    local i = series.last or 1
    local item = series.items[i]
    if (item.rec.read or 0) > 0.97 and series.items[i + 1] then return series.items[i + 1], i + 1 end
    return item, i
end
-- The chapter next to this one: 1 is the one after, -1 the one before. Gives the series too.
function Library.beside(file, by)
    local item = Library.find(file)
    if not item or item.shelf ~= "manga" then return end
    for _, s in ipairs(Library.scan().manga) do
        for i, it in ipairs(s.items) do if it.file == file then return s.items[i + by], s end end
    end
end
function Library.after(file) return (Library.beside(file, 1)) end

-- Books and series you've put back for later, although you've begun them. A manga goes by its series.
local function key(thing) return thing.items and "=" .. thing.name or thing.shelf == "manga" and "=" .. (thing.series or "") or thing.id end
function Library.isLater(thing)
    for _, id in ipairs((Store.settings.later or {}).ids or {}) do if id == key(thing) then return true end end
    return false
end
function Library.putOff(thing, yes)
    if Library.isLater(thing) == yes then return end
    local ids = {}
    for _, id in ipairs((Store.settings.later or {}).ids or {}) do if id ~= key(thing) then ids[#ids + 1] = id end end
    if yes then ids[#ids + 1] = key(thing) end
    while #ids > 200 do table.remove(ids, 1) end
    Store.put("s", "later", { ids = ids })
    Store.save()
end

function Library.remove(item)
    os.remove(item.file)
    pcall(function() DocSettings:open(item.file):purge() end)
    Library.lost(item.id, item)
    Store.save()
    Library.forget()
end

-- The website asked for these to go. Not the one that's open; that waits until it's closed. And not one
-- that was sent again since: `new` holds the ids that just arrived.
function Library.clear(open, new)
    local asked
    for id, rec in pairs(Store.books) do
        if rec.remove and not rec.gone then
            if new and new[id] then
                local kept_rec = {}
                for k, v in pairs(rec) do kept_rec[k] = v end
                kept_rec.remove = nil
                Store.put("b", id, kept_rec)
            else asked = true end
        end
    end
    if asked then
        Library.forget()
        for _, item in ipairs(Library.scan().all) do
            if item.rec and item.rec.remove and item.file ~= open then Library.remove(item) end
        end
        Library.forget()
        for id, rec in pairs(Store.books) do -- asked for, and not here at all
            if rec.remove and not rec.gone and not Library.scan().by[id] then Library.lost(id, rec) end
        end
    end
    Store.save()
    if asked then Library.forget() end
end

-- Covers the website hasn't seen, a few per sync: up to six of each manga, one for each book.
function Library.toShare()
    local lib, shared, out, twice = Library.scan(), Store.file:readSetting("shared", {}), {}, {}
    local function offer(item)
        if #out < 30 and not shared[item.id] and not twice[item.id] and lfs.attributes(Library.coverFile(item.id), "mode") == "file" then out[#out + 1], twice[item.id] = item.id, true end
    end
    for i = 1, 6 do -- every series' first before anyone's second
        for _, s in ipairs(lib.manga) do if s.items[i] then offer(s.items[i]) end end
    end
    for _, s in ipairs(lib.manga) do offer(Library.opener(s)) end
    for _, item in ipairs(lib.all) do if item.shelf ~= "manga" then offer(item) end end
    return out
end
function Library.wasShared(...)
    local shared = Store.file:readSetting("shared", {})
    for i = 1, select("#", ...) do for _i, id in ipairs(select(i, ...) or {}) do shared[id] = true end end
end

-- Covers and titles we don't have yet, read out of the files in another process, once per file.
function Library.missing(items)
    local out, twice = {}, {}
    for _, item in ipairs(items) do
        if not tried[item.id] and not twice[item.id] and lfs.attributes(Library.coverFile(item.id), "mode") ~= "file" then out[#out + 1], twice[item.id] = item, true end
    end
    return out
end
-- This chapter begins a volume, or it doesn't.
function Library.opens(item, yes)
    local rec = {}
    for k, v in pairs(Store.books[item.id] or item.rec) do rec[k] = v end
    rec.opens = yes
    item.rec = rec
    Store.put("b", item.id, rec)
end
function Library.draw(items, done)
    local ffiutil, Safe = require("ffi/util"), require("tindle/safe")
    if Library.drawing or #items == 0 then return end
    for _, item in ipairs(items) do tried[item.id] = true end
    local notes = Art.dir("ready") .. "titles.json"
    os.remove(notes)
    local pid = ffiutil.runInSubProcess(function()
        local Registry = require("document/documentregistry")
        local found = {}
        for _, item in ipairs(items) do
            pcall(function()
                local doc = Registry:openDocument(item.file)
                if doc.loadDocument then doc:loadDocument(false) end
                local props = doc:getProps() or {}
                found[item.id] = { title = props.title, author = props.authors }
                local cover = doc:getCoverPageImage()
                if cover and item.shelf == "manga" then found[item.id].soft = Art.soft(cover) end
                if cover and lfs.attributes(Library.coverFile(item.id), "mode") ~= "file" then Art.save(Art.fill(cover, 400, 600, 0), Library.coverFile(item.id)) end
                doc:close()
            end)
        end
        util.writeToFile(json.encode(found), notes)
    end)
    if not pid then return end
    Library.drawing = true
    local function poll()
        if not ffiutil.isSubProcessDone(pid) then Safe.later(1, "covers", poll) return end
        Library.drawing = false
        local ok, found = pcall(json.decode, util.readFromFile(notes) or "")
        os.remove(notes)
        local seen = Store.file:readSetting("looked", {})
        for _, item in ipairs(ok and items or {}) do
            local new, rec = found[item.id], {}
            if new and new.soft then
                seen[item.id], Store.noted = true, true
                if new.soft > 0.25 and (Store.books[item.id] or item.rec).opens == nil then Library.opens(item, true) end
            end
            if new and new.title and new.title ~= "" and item.shelf ~= "manga" and new.title ~= item.rec.title then
                for k, v in pairs(Store.books[item.id] or item.rec) do rec[k] = v end -- it may have been read since
                rec.title, rec.author = new.title, new.author and new.author:gsub("\n", ", ") or rec.author
                item.rec = rec
                Store.put("b", item.id, rec)
            end
        end
        Store.save()
        done()
    end
    Safe.later(1, "covers", poll)
end

return Library
