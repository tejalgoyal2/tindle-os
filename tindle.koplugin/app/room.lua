--[[
One chapter in memory at a time. KOReader keeps every page it has drawn, also those of books that are
closed, until it has used up 40% of the free memory. That's a chapter and a half before its own alarm
goes off at 100 MB, and it never lets go of a chapter you've finished. Here:
  - drawn pages get a fixed, small amount of room: the page you see, the next one and a few before it
  - a chapter that closes leaves memory before the next one opens, or as you come home
  - near its end the next one is made ready in another process: its file is read once, so the system has
    it at hand but may take that memory back, and its first page is drawn and put where KOReader looks
    for it. Nothing of that stays in our own memory.
]]
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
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
local ready
function Room.ahead(ui, file, before)
    if ready == file or not ui.document or lfs.attributes(file, "mode") ~= "file" then return end
    ready = file
    local view, now, all = ui.view, ui.document, pages()
    local zooming = ui.zooming
    local dimen = zooming and zooming.dimen
    local fits = dimen and zooming.zoom_mode == "page" and view and not view.page_scroll and (not view.footer_visible or view.footer.settings.reclaim_height)
    local state = view and view.state or {}
    local W, H, gamma, sat = dimen and dimen.w, dimen and dimen.h, state.gamma, state.saturation
    local mode, cleanup = now.render_mode, now.configurable and now.configurable.background_cleanup
    local pid = ffiutil.runInSubProcess(function()
        pcall(before)
        local f = io.open(file, "rb")
        if f then while f:read(262144) do end f:close() end
        if fits and all then pcall(function()
            local doc = require("document/documentregistry"):openDocument(file)
            if not doc then return end
            doc.render_mode = mode
            if doc.configurable then doc.configurable.background_cleanup = cleanup end
            local size = doc:getNativePageDimensions(1)
            all:clear()
            require("document/document").renderPage(doc, 1, nil, math.min(W / size.w, H / size.h), 0, gamma or 1, sat or 1)
            all:serialize(file)
            doc:close()
        end) end
    end)
    if not pid then return end
    local tries = 0
    local function done()
        tries = tries + 1
        if not ffiutil.isSubProcessDone(pid) then
            if tries < 60 then Safe.later(1, "the next chapter", done) else ffiutil.terminateSubProcess(pid) end
            return
        end
        local store = pages()
        if store then store:refreshSnapshot() end
    end
    Safe.later(1, "the next chapter", done)
end

return Room
