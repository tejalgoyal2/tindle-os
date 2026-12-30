--[[
A net under all of KOReader, not just Tindle. Normally one error anywhere ends the program and
leaves you on the Kindle's own screen. With this, the error is written down and that one tap or
timer is skipped. If errors keep coming, something is really stuck, so it restarts by itself.
]]
local UIManager = require("ui/uimanager")
local logger = require("logger")
local on = require("tindle/on")

local Guard = { MOST = 12, WITHIN = 60 }

-- What a new version may do better. The nets below stay in place when versions change over without a
-- restart, so these are put down again by each version. They replace; they never pile up.
function Guard.renew()
    -- KOReader offers "Import embedded annotations" for manga too, and reads it as if it were a PDF.
    -- That ends the program inside its C library, where no net reaches. Only a PDF can have any.
    local Pdf = require("document/pdfdocument")
    on.import = on.import or Pdf.getEmbeddedAnnotations
    Pdf.getEmbeddedAnnotations = function(self)
        local file = tostring(self.file):lower():match("%.pdf$") and io.open(self.file, "rb")
        local start = file and file:read(1024) or ""
        if file then file:close() end
        if start:find("%PDF-", 1, true) then return on.import(self) end
    end
    -- Holding a panel of manga shows it large, but the viewer only borrows that picture from the page
    -- cache. Once the cache lets go of it, the next repaint reads memory that's gone, and that is the end
    -- of KOReader. So the viewer gets a copy of its own, and releases it when it closes.
    local Doc = require("document/document")
    on.part = on.part or Doc.drawPagePart
    Doc.drawPagePart = function(...)
        local bb, turned = on.part(...)
        if not bb then return bb, turned end
        local own, Viewer = bb:copy(), require("ui/widget/imageviewer")
        on.view = on.view or Viewer.init
        Viewer.init = function(self, ...)
            if rawequal(self.image, own) then self.image_disposable = true; own = nil end
            return on.view(self, ...)
        end
        return own, turned
    end
    -- KOReader quits as soon as nothing is on screen, whatever the reason: a damaged book is enough.
    -- Unless somebody really asked to leave, put the way home back up instead.
    local again, looking = {}, false
    local function empty()
        local now = os.time()
        -- A book is on its way and a second tap took its "Opening" note down. Going home now would have
        -- two things open at once, so wait for it, and look again in case it never comes.
        if on.opening and not on.leaving and now - on.opening >= 0 and now - on.opening < 6 then
            if not looking then looking = true; UIManager:scheduleIn(1, function() looking = false end) end
            return false
        end
        again[#again + 1] = now
        while again[1] and now - again[1] > 20 do table.remove(again, 1) end
        if on.leaving or #again > 3 then return UIManager:quit(nil, true) end
        logger.warn("Tindle: nothing left on screen, going home")
        require("apps/filemanager/filemanager"):showFiles()
        return false
    end
    UIManager.unsetRunForeverMode = function(self) self._gated_quit = empty end
    if UIManager._gated_quit then UIManager._gated_quit = empty end
end

-- Every way out of KOReader passes one of these: its menus, a gesture, its own warnings. Whoever takes
-- one means it, so the net above lets go, and Tindle puts its own page and timers away first. While a
-- page of ours stayed up, KOReader waited behind it for ever.
function Guard.doors()
    on.doors = on.doors or {}
    for _, name in ipairs{ "apps/filemanager/filemanagermenu", "apps/reader/modules/readermenu" } do
        local Menu = package.loaded[name]
        if type(Menu) == "table" and Menu.exitOrRestart then
            on.doors[name] = on.doors[name] or Menu.exitOrRestart
            Menu.exitOrRestart = function(...)
                on.leaving = true
                if on.goodbye then on.goodbye(on.again) end
                return on.doors[name](...)
            end
        end
    end
end

function Guard.install()
    if not Guard.fresh then Guard.fresh = true; Guard.renew() end
    Guard.doors()
    if on.guarded then return end
    on.guarded = true
    local falls = {}
    local function fell(what, err)
        logger.err("Tindle caught an error in", what, err)
        on.problem = "KOReader, " .. what .. ": " .. tostring(err):sub(1, 400)
        local now = os.time()
        falls[#falls + 1] = now
        while falls[1] and now - falls[1] > Guard.WITHIN do table.remove(falls, 1) end
        if #falls > Guard.MOST then
            falls = {}
            logger.err("Tindle: too many errors, starting over")
            UIManager:restartKOReader()
        end
    end
    for _, name in ipairs{ "sendEvent", "broadcastEvent", "handleInputEvent", "_repaint" } do
        local real = UIManager[name]
        if type(real) == "function" then
            UIManager[name] = function(...)
                local got = table.pack(xpcall(real, debug.traceback, ...))
                if got[1] then return unpack(got, 2, got.n) end
                fell(name, got[2])
            end
        end
    end
    -- Somebody really asked to leave: Guard.renew has to know.
    local cast, leaving = UIManager.broadcastEvent, { onExit = true, onRestart = true, onPowerOff = true, onReboot = true, onClose = true }
    UIManager.broadcastEvent = function(self, event, ...)
        if event and leaving[event.handler] then
            on.leaving, on.again = true, event.handler == "onRestart"
            -- These two don't pass a menu, and the Kindle's own system is what comes up after them.
            if (event.handler == "onPowerOff" or event.handler == "onReboot") and on.goodbye then on.goodbye() end
        end
        return cast(self, event, ...)
    end
    -- Timers: the one that failed is already gone, so carry on with the others. The loop above has
    -- to be told when to wake up next, or it would wait for ever.
    local real, time = UIManager._checkTasks, require("ui/time")
    UIManager._checkTasks = function(self)
        for _ = 1, Guard.MOST + 2 do
            local ok, a, b = xpcall(real, debug.traceback, self)
            if ok then return a, b end
            fell("a timer", a)
        end
        local now = time.now()
        return now + time.s(1), now
    end
end

return Guard
