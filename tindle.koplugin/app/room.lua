--[[
One chapter in memory at a time. KOReader keeps every page it has drawn, also those of books that are
closed, until it has used up 40% of the free memory. That's a chapter and a half before its own alarm
goes off at 100 MB, and it never lets go of a chapter you've finished. Here:
  - drawn pages get a fixed, small amount of room: the page you see, the next one and a few before it
  - a chapter that closes leaves memory before the next one opens, or as you come home
  - near its end the next one is made ready in another process: its file is read once, so the system has
    it at hand but may take that memory back, and its first page is drawn and put where KOReader looks
    for it. Nothing of that stays in our own memory.
  - when you turn into it, that page is on the screen at once, while KOReader is still opening the file
]]
local Device = require("device")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local UIManager = require("ui/uimanager")
local Line = require("tindle/line")
local Picture = require("tindle/picture")
local Safe = require("tindle/safe")

local Room = { MOST = 32 * 1024 * 1024 }

-- KOReader's store of drawn pages, once there is one.
local function pages()
    local all = package.loaded["document/doccache"]
    return all and all.cache and all.cache.resize_bytes and all
end

function Room.limit()
    local all = pages()
    if not all or not all.size or all.size <= Room.MOST then return end
    all.cache:resize_bytes(Room.MOST) -- lets go of the oldest by itself from now on
    all.size = Room.MOST
end
-- Nothing is open any more: let go of everything. Gives back how many bytes that was.
function Room.clear()
    local all = pages()
    if not all then return 0 end
    local held = all.cache:used_size() or 0
    all:clear()
    collectgarbage(); collectgarbage()
    return held
end
-- Bytes of drawn pages right now.
function Room.held() local all = pages(); return all and all.cache:used_size() or 0 end

-- KOReader's alarm stays on duty, but it cleans up before it says anything.
function Room.watch(ui)
    local alarm = ui.devicestatus
    if not alarm or alarm.tindle_kept or type(alarm.checkHighMemoryUsage) ~= "function" then return end
    local Facts, theirs = require("tindle/facts"), alarm.checkHighMemoryUsage
    alarm:stopMemoryChecker()
    alarm.tindle_kept = theirs
    alarm.checkHighMemoryUsage = function(...)
        Safe.call("the memory check", function()
            local _all, _free, own = Facts.memory()
            if own and own / 1048576 > (tonumber(alarm.memory_threshold) or 100) - 10 then Room.clear() end
        end)
        return theirs(...)
    end
    alarm:startMemoryChecker(true)
end

-- Make `file` ready to follow the book that's open in `ui`. Once per chapter; costs nothing when it's
-- never opened, and opening it works the same without this.
local ready, first
function Room.forget() ready, first = nil, nil end -- it should look different now

function Room.ahead(ui, file, crisp, at)
    if ready == file or not ui.document or lfs.attributes(file, "mode") ~= "file" then return end
    ready, first = file, nil
    local view, now, all = ui.view, ui.document, pages()
    local zooming = ui.zooming
    local dimen, fit = zooming and zooming.dimen, zooming and zooming.zoom_mode
    local fits = dimen and (fit == "page" or fit == "pagewidth") and view and not view.page_scroll and (not view.footer_visible or view.footer.settings.reclaim_height)
    local state = view and view.state or {}
    local top = Line.high(ui) -- the page goes below the line
    local W, H, gamma, sat = dimen and dimen.w, dimen and dimen.h - top, state.gamma or 1, state.saturation or 1
    local mode, cleanup = now.render_mode, now.configurable and now.configurable.background_cleanup
    -- `at` is where that chapter opens. It comes from outside, because two processes at one notes file is one too many:
    -- KOReader throws a file away that it finds empty, and it is empty for a moment while the other one writes it.
    local pid, pipe = ffiutil.runInSubProcess(function(_pid, out)
        local f = io.open(file, "rb")
        if f then while f:read(262144) do end f:close() end
        local told = ""
        if fits and all then pcall(function()
            local doc = require("document/documentregistry"):openDocument(file)
            if not doc then return end
            doc.render_mode = mode
            if doc.configurable then doc.configurable.background_cleanup = cleanup end
            Picture.put(doc, crisp)
            local page = math.max(1, math.min(at or 1, doc:getPageCount()))
            local size = doc:getNativePageDimensions(page)
            all:clear()
            local wide = W / size.w
            local tile, hash = Picture.draw(doc, page, Picture.snap(fit == "page" and math.min(wide, H / size.h) or wide), gamma, sat)
            all:serialize(file)
            if tile and tile.bb and not hash:find("\n", 1, true) then told = page .. " " .. doc:getPageCount() .. " " .. hash end
            doc:close()
        end) end
        if out then ffiutil.writeToFD(out, told, true) end
    end, true)
    if not pid then return end
    local tries = 0
    local function done()
        tries = tries + 1
        if tries < 70 and not ffiutil.isSubProcessDone(pid) then
            if tries == 60 then ffiutil.terminateSubProcess(pid) end
            return Safe.later(1, "the next chapter", done)
        end
        local store, told = pages(), pipe and tries < 60 and ffiutil.readAllFromFD(pipe) or ""
        if store then store:refreshSnapshot() end
        local page, count, hash = told:match("^(%d+) (%d+) (.+)$")
        if hash and ready == file then first = { file = file, page = tonumber(page), count = tonumber(count), hash = hash, top = top } end
    end
    Safe.later(1, "the next chapter", done)
end

-- Put the page `file` opens at on the screen, before KOReader begins opening it. Says whether it could.
function Room.show(ui, file)
    local it, all, screen = first, pages(), Device.screen
    first = nil
    if not it or it.file ~= file or not all or not screen.refreshPartial or it.top ~= Line.high(ui) then return false end
    local tile = all:check(it.hash, require("document/tilecacheitem"))
    if not tile or not tile.bb then return false end
    local W, H, bb = screen:getWidth(), screen:getHeight(), screen.bb
    local w, h = math.min(W, tile.bb:getWidth()), math.min(H, tile.bb:getHeight())
    bb:paintRect(0, 0, W, H, require("ffi/blitbuffer").COLOR_WHITE)
    local how = ui.document and ui.document.sw_dithering and "ditherblitFrom" or "blitFrom" -- as KOReader will do it
    bb[how](bb, tile.bb, math.floor((W - w) / 2), it.top + math.floor(math.max(0, H - it.top - h) / 2), 0, 0, w, h)
    local item = require("tindle/library").find(file)
    if item and item.series then Line.draw(bb, { name = Line.name(item), page = it.page, count = it.count, back = ui.view and ui.view.inverse_reading_order }, { view = { page_scroll = ui.view and ui.view.page_scroll } }) end
    screen:refreshPartial(0, 0, W, H)
    return true
end

-- KOReader draws that same page again once the chapter is open. Asked for as a page turn, every dark spot
-- on it turns over a second time: a flash, right at the start of a chapter. Asked for as a small change,
-- the screen only moves what's different, and nothing is. That holds until its first page is there.
local theirs
function Room.softly()
    if theirs or type(UIManager._refresh) ~= "function" then return end
    theirs = UIManager._refresh
    local ask = theirs
    UIManager._refresh = function(this, mode, ...) return ask(this, mode and "ui", ...) end
    Safe.later(15, "a new chapter", Room.loud) -- also when it never opens
end
function Room.loud()
    if theirs then UIManager._refresh = theirs; theirs = nil end
end

return Room
