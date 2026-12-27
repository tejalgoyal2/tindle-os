-- Tindle itself: which page is showing, when to talk to the website, and what happens around a book.
local Device = require("device")
local Dispatcher = require("dispatcher")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local util = require("util")
local _ = require("gettext")

local on = require("tindle/on")
local Library = require("tindle/library")
local Link = require("tindle/link")
local Looks = require("tindle/looks")
local Power = require("tindle/power")
local Prefs = require("tindle/prefs")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local Sync = require("tindle/sync")

-- KOReader rebuilds plugins whenever it moves between a book and the library, so what must
-- outlive that sits here.
local live = { page = nil, app = nil, saying = nil }

local App = WidgetContainer:extend{ ui = nil, shell = nil }

function App:init()
    require("tindle/guard").install()
    Store.open()
    Safe.call("KOReader's extras", require("tindle/lean").start)
    live.app = self
    Dispatcher:registerAction("tindle_home", { category = "none", event = "TindleHome", title = _("Tindle OS"), general = true })
    if not self.ui.document then self:wayBack() end
end

function App:broken() return live.page and live.page.broken end

-- Pages ------------------------------------------------------------------------------------

-- One page at a time. The new one covers the old before it goes, so nothing shows between them.
function App:go(name, args)
    args = args or {}
    args.app = self
    local before = live.page
    live.page = require("tindle/" .. name):new(args)
    UIManager:show(live.page)
    if before then UIManager:close(before) end
end

function App:showHome()
    live.away, on.opening = nil, nil
    Power.note("awake")
    self:go("home")
    -- Looking through KOReader's records can wait until the page is up.
    Safe.later(1.5, "after opening", function()
        if live.app ~= self or self.gone then return end
        if require("tindle/harvest").all() and live.page and live.page.place == "home" then live.page:refresh() end
        Safe.call("new settings", Prefs.apply, self)
        self:prepareSleep()
        -- A look that was chosen but isn't here yet doesn't wait for tomorrow.
        if Looks.missing() and Sync.paired() and not live.looked then live.looked = true; self:update(false) else self:daily() end
        -- Get to know the rest of the library a few books at a time, each of them only once.
        local lib, wanted = Library.scan(), {}
        for _i, item in ipairs(lib.all) do if item.shelf ~= "manga" then wanted[#wanted + 1] = item end end
        for _i, s in ipairs(lib.manga) do wanted[#wanted + 1] = s.items[1] end
        for i = 2, 6 do for _j, s in ipairs(lib.manga) do if s.items[i] then wanted[#wanted + 1] = s.items[i] end end end -- to choose a front from
        local missing = Library.missing(wanted)
        Library.draw({ unpack(missing, 1, math.min(8, #missing)) }, function() end)
    end)
end

function App:onTindleHome()
    if self.ui.document then
        self.ui:onClose()
        self.ui:showFileManager()
    else self:showHome() end
    return true
end

-- Everything this version started is put away, so another can take its place.
function App:stop()
    self.gone = true
    if live.page then UIManager:close(live.page); live.page = nil end
    Store.tidy()
    -- Fonts belong to a version's folder; let go of the ones nobody will ask for again.
    local faces = require("ui/font").faces
    for key in pairs(faces) do if type(key) == "string" and key:find("Tindle-", 1, true) then faces[key] = nil end end
end

-- Covers a page wants and doesn't have; the page is drawn again once they're there.
function App:fill(items, panel)
    local page, missing = panel or live.page, Library.missing(items)
    if #missing == 0 then return end
    Library.draw(missing, function() if page and page.bb then page:refresh() end end)
end

-- Take a book off the shelf.
function App:look(item) UIManager:show(require("tindle/book"):new{ app = self, item = item }) end

-- KOReader's file browser is still underneath, for moving and deleting files. It gets a button
-- that leads back here, its house icon does too, and so does waking the Kindle up.
function App:showFiles()
    live.away = true
    Library.forget()
    local page = live.page
    live.page = nil
    if page then UIManager:close(page, "full") end
end

function App:wayBack()
    local fm, Geom = self.ui, require("ui/geometry")
    local Page = require("tindle/page")
    local px = Page.px
    local w, h = px(300), px(96)
    local at = Geom:new{ x = Device.screen:getWidth() - w, y = Device.screen:getHeight() - h, w = w, h = h }
    -- Through `on`, so it's always the version that is running now, also after changing over.
    on.home = function() if live.app then live.app:showHome() end end
    local function home() on.home() return true end
    fm.onHome = Safe.wrap("the way back", home)
    if fm.tindle_way_back == "on" then return end
    fm.tindle_way_back = "on"
    local paint, handle = fm.paintTo, fm.handleEvent
    local function button(bb)
        bb:paintRect(at.x, at.y, at.w, at.h, Page.SLATE)
        local t = require("ui/widget/textwidget"):new{ text = _("Tindle"), face = Page.face("display", 44), fgcolor = Page.WHITE, padding = 0 }
        t:paintTo(bb, at.x + math.floor((at.w - t:getSize().w) / 2), at.y + px(62) - t:getBaseline())
        t:free()
    end
    fm.paintTo = function(this, bb, x, y) paint(this, bb, x, y); Safe.call("the way back", button, bb) end
    fm.handleEvent = function(this, event)
        local ges = event.handler == "onGesture" and event.args[1]
        if ges and ges.ges == "tap" and ges.pos and ges.pos:intersectWith(at) then Safe.call("the way back", home) return true end
        return handle(this, event)
    end
end

-- Inside a book, KOReader's menu already has a button that closes it and goes to the files.
-- That is where Tindle is, so it gets a house to say so.
function App:addToMainMenu(items)
    if self.ui.document and items.filemanager then items.filemanager.icon = "home" end
end

-- KOReader's own menu, for what Tindle has no page for.
function App:openMenu()
    local menu = self.ui.menu
    if menu then (menu.tindle_kept or menu.onShowMenu)(menu) end
end

function App:sure(text, yes, fn)
    UIManager:show(require("ui/widget/confirmbox"):new{ text = text, ok_text = yes, ok_callback = Safe.wrap("a choice", fn) })
end

-- Wi-Fi, by hand ----------------------------------------------------------------------------
function App:wifiOn() return Safe.call("wifi", function() return require("ui/network/manager"):isWifiOn() end) == true end
local function look() if live.page and live.page.place == "more" then live.page:refresh() end end
function App:toggleWifi()
    local Net = require("ui/network/manager")
    if self:wifiOn() then Net:toggleWifiOff(look, true) else Net:toggleWifiOn(look, false, true) end
    Safe.later(3, "wifi", look)
end
function App:networks() require("ui/network/manager"):toggleWifiOn(look, true, true) end
function App:busy() return live.saying end

-- The website ------------------------------------------------------------------------------

local function ago(t)
    local s = math.max(0, os.time() - t)
    if s < 90 then return _("just now") end
    if s < 5400 then return math.floor(s / 60 + 0.5) .. " " .. _("min ago") end
    if s < 129600 then return math.floor(s / 3600 + 0.5) .. " " .. _("h ago") end
    return math.floor(s / 86400 + 0.5) .. " " .. _("days ago")
end
-- How it stands, and what a tap would do about it.
function App:status()
    if live.saying then return live.saying end
    if not Sync.paired() then return nil, _("Connect your website") end
    local last = Sync.last()
    return last > 0 and ago(last) or nil, _("Sync")
end
local function say(text)
    live.saying = text
    if live.page and live.page.refreshStatus then live.page:refreshStatus() end
end

-- Swap changes with the website, fetch what's waiting, and move to a newer Tindle if there is one.
-- By itself this happens at most once a day; `asked` is you tapping Sync.
function App:update(asked)
    if not Sync.paired() then if asked then self:connect() end return end
    if live.busy then return end
    live.busy = true
    say(_("Joining Wi-Fi"))
    Link.up(function(up)
        if not up then
            live.busy = false
            say(nil)
            if asked then self:noWifi() end
            return
        end
        say(_("Syncing"))
        require("tindle/harvest").all()
        Prefs.tell(self)
        local started = Sync.run(function(now)
            say(now == "update" and _("Getting the new version") or _("Getting") .. " " .. now:gsub("/", " " .. _("of") .. " "))
        end, function(reply)
            Link.down()
            live.busy = false
            say(nil)
            live.app:updated(reply, asked)
        end)
        if not started then Link.down(); live.busy = false; say(nil) end
    end)
end

function App:updated(reply, asked)
    if reply.got and #reply.got > 0 then
        Library.forget()
        Library.scan() -- so the website hears they've arrived
    end
    if (reply.news or 0) > 0 then Library.clear(); Safe.call("new settings", Prefs.apply, self) end
    if reply.look then Looks.forget(); require("tindle/scene").forget() end
    if (reply.news or 0) > 0 or reply.look or #(reply.got or {}) > 0 then self:prepareSleep() end
    -- Only change over when nothing else is open; otherwise it waits for the next time you're here.
    if reply.build and live.page and UIManager:getTopmostVisibleWidget() == live.page and self.shell:changeOver() then
        UIManager:show(InfoMessage:new{ text = _("Tindle OS has something new. Everything is where you left it."), timeout = 4 })
        return
    end
    if live.page then live.page:refresh() end
    local text
    if reply.error == "unpaired" then text = _("The website no longer knows this Kindle. Connect it again from More.")
    elseif reply.error then
        text = asked and ((reply.detail or ""):find("certificate") and _("That wasn't your website answering, so nothing was sent. If the Kindle's clock is wrong, fix that first. On hotel or café Wi-Fi, sign in to the network first.")
            or _("Couldn't reach your website."))
    elseif #reply.got > 0 then
        local lines, runs = {}, {}
        for _i, b in ipairs(reply.got) do
            if not b.series then lines[#lines + 1] = b.name
            else runs[b.series] = (runs[b.series] or 0) + 1 end
        end
        for name, n in pairs(runs) do lines[#lines + 1] = n == 1 and name or name .. ", " .. n .. " " .. _("chapters") end
        text = _("New in your library:") .. "\n" .. table.concat(lines, "\n", 1, math.min(8, #lines))
    elseif reply.trouble and asked then text = _("Synced. A new version didn't arrive in one piece, so it will be tried again next time.") end
    if text and not self.ui.document then UIManager:show(InfoMessage:new{ text = text, timeout = 8 }) end
end

function App:noWifi()
    UIManager:show(require("ui/widget/confirmbox"):new{
        text = _("Couldn't join Wi-Fi. Choose a network?"), ok_text = _("Networks"),
        ok_callback = function() require("ui/network/manager"):toggleWifiOn(function() live.app:update(true) end, true, true) end,
    })
end

-- Once a day, on opening or waking, and not on a nearly empty battery. If it can't get through
-- it tries again an hour later, three times at most.
function App:daily()
    if not Sync.paired() or live.busy then return end
    local now, tried = os.time(), Store.file:readSetting("tried") or {}
    if Store.day(Sync.last()) == Store.today() then return end
    if tried.day ~= Store.today() then tried = { day = Store.today(), n = 0, at = 0 } end
    if tried.n >= 3 or now - tried.at < 3600 then return end
    local power = Device:getPowerDevice()
    if power:getCapacity() < 15 and not power:isCharging() then return end
    tried.n, tried.at = tried.n + 1, now
    Store.keep("tried", tried)
    self:update(false)
end

function App:connect()
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local dialog
    dialog = MultiInputDialog:new{
        title = _("Connect to your website"),
        fields = {
            { description = _("Address of your website"), text = Sync.settings().url or "" },
            { description = _("Code shown on the website, under Settings"), text = "" },
        },
        buttons = { {
            { text = _("Cancel"), id = "close", callback = function() UIManager:close(dialog) end },
            { text = _("Connect"), is_enter_default = true, callback = function()
                local f = dialog:getFields()
                UIManager:close(dialog)
                Link.up(function(up)
                    if not up then return self:noWifi() end
                    local ok, why = Sync.pair(f[1], f[2])
                    if ok then return self:update(true) end
                    Link.down()
                    UIManager:show(InfoMessage:new{ text = why == "code" and _("That code didn't work. Get a fresh one from the website.") or _("Couldn't reach that address.") })
                end)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- Sleeping and waking ----------------------------------------------------------------------

function App:prepareSleep()
    Safe.later(4, "sleep picture", function() if not self.gone then require("tindle/sleep").prepare() end end)
end

function App:onResume()
    self.since = os.time()
    Power.note("awake")
    if not self.ui.document then
        if live.away or not live.page then self:showHome() return end
        if live.page.today and live.page.today ~= Store.today() then live.page:goToday() end
        live.page:refresh()
    end
    Safe.later(5, "after waking", function() if live.app == self and not self.gone then self:prepareSleep(); self:daily() end end)
end

function App:onSuspend()
    self:sitting()
    Power.note("asleep")
    Store.tidy()
end
function App:onFlushSettings() Store.tidy() end

-- Books ------------------------------------------------------------------------------------

-- Two taps in a row must not open two books at once; KOReader doesn't survive that.
local function mayOpen()
    local now = os.time()
    if on.opening and now - on.opening >= 0 and now - on.opening < 8 then return false end
    on.opening = now
    return true
end


-- In a book: count this sitting, and note the day when it ends.
function App:onReaderReady()
    on.opening = nil
    self.since, self.turns = os.time(), 0
    if not Store.file:isTrue("shown_way_home") then
        Store.keep("shown_way_home", true)
        Safe.later(1, "the hint", function()
            UIManager:show(InfoMessage:new{ text = _("Tap the top or bottom edge of a page for the menu, and the way back to Tindle.") })
        end)
    end
    self:takeOver()
end

-- KOReader's two in-book menus and its last-page question make way for Tindle's. If ours can't
-- open for any reason, theirs still does.
function App:takeOver()
    local ui = self.ui
    local menu, config, status = ui.menu, ui.config, ui.status
    -- Keeping the last page ready for next time is a nicety; it must never stop a book from closing.
    local pages = package.loaded["document/doccache"]
    if pages and not pages.tindle_kept then
        pages.tindle_kept = pages.serialize
        pages.serialize = function(...) return Safe.call("page cache", pages.tindle_kept, ...) end
    end
    local function open(theirs)
        return function(this, ...)
            local ok = Safe.call("book menu", function()
                local panel = require("tindle/bookmenu"):new{ app = self, ui = ui }
                UIManager:show(panel)
                UIManager:forceRePaint()
                if panel.broken then UIManager:close(panel) return false end
                return true
            end)
            if ok then return true end
            return theirs(this, ...)
        end
    end
    if menu and not menu.tindle_kept then
        menu.tindle_kept = menu.onShowMenu
        local ours = open(menu.onShowMenu)
        menu.onTapShowMenu = function(this) return ours(this) end
        menu.onSwipeShowMenu = function(this, ges) if ges and ges.direction == "south" then return ours(this) end end
    end
    if config and not config.tindle_kept then
        config.tindle_kept = config.onShowConfigMenu
        local ours = open(config.onShowConfigMenu)
        config.onTapShowConfigMenu = function(this) return ours(this) end
        config.onSwipeShowConfigMenu = function(this, ges) if ges and ges.direction == "north" then return ours(this) end end
    end
    local ask = status and status.onEndOfBook
    if ask then
        status.onEndOfBook = function(...)
            if not ui.document then return true end -- closed already, and this turn came too late
            local done = Safe.call("the end", function()
                local after = Library.after(ui.document.file)
                self:sitting(true)
                if after then
                    if not mayOpen() then return true end
                    UIManager:nextTick(Safe.wrap("next chapter", function()
                        if not ui.document then return end
                        self:prime(after.file)
                        ui:switchDocument(after.file)
                    end))
                else
                    local top = UIManager:getTopmostVisibleWidget()
                    if not (top and top.ending) then UIManager:show(require("tindle/theend"):new{ app = self, ui = ui, ending = true }) end
                end
                return true
            end)
            return done or ask(...)
        end
    end
end
function App:onPageUpdate() self.turns = (self.turns or 0) + 1 end
function App:sitting(finished)
    if not self.ui.document or not self.since then return end
    local seconds = os.time() - self.since
    if finished or self.turns >= 3 or seconds >= 120 then require("tindle/reading").finish(self.ui, seconds) end
    self.since, self.turns = os.time(), 0
end
function App:onCloseDocument() self:sitting() end

function App:currentBook()
    local file = G_reader_settings:readSetting("lastfile")
    if not file or not util.fileExists(file) then return end
    local item = Library.find(file)
    if not item then return { file = file, title = file:match("([^/]+)%.%w+$") or file, note = "", read = 0 } end
    local rec, read = item.rec, item.rec.read or 0
    local percent = math.floor(read * 100 + 0.5) .. "%"
    if item.shelf == "manga" then
        local first = Library.firstOf(item.series)
        return { file = file, id = first and first.id or item.id, cover = first or item, title = item.series, author = _("Chapter") .. " " .. (item.label or "1"), note = percent, read = read }
    end
    return { file = file, id = item.id, cover = item, title = rec.title or item.name, author = rec.author, note = percent, read = read }
end

-- Manga opens right to left unless you said otherwise for that series.
function App:prime(file)
    local item = Library.find(file)
    if not item or item.shelf ~= "manga" then return end
    local doc = require("docsettings"):open(file)
    local rtl = require("tindle/series").backwards(item.series)
    local fresh = doc:readSetting("kopt_page_scroll") == nil
    if fresh or doc:readSetting("inverse_reading_order") ~= rtl then
        doc:saveSetting("inverse_reading_order", rtl)
        if fresh then -- a whole page at a time, unless you've since changed it yourself
            doc:saveSetting("kopt_page_scroll", 0)
            doc:saveSetting("zoom_mode", "page")
        end
        doc:flush()
    end
end

function App:openBook(file)
    if not util.fileExists(file) then
        Library.forget()
        UIManager:show(InfoMessage:new{ text = _("That file isn't on the Kindle any more.") })
        self:go("shelves")
        return
    end
    if not mayOpen() then return end
    self:prime(file)
    Library.forget() -- the whole library doesn't need to sit in memory while you read
    local page = live.page
    live.page = nil
    if page then UIManager:close(page) end
    collectgarbage()
    self.ui:openFile(file)
end

function App:leave()
    UIManager:show(require("ui/widget/confirmbox"):new{ text = _("Leave for the Kindle's own screen? Start KOReader again to come back."), ok_text = _("Leave"),
        ok_callback = function() UIManager:broadcastEvent(Event:new("Exit")) end })
end

return App
