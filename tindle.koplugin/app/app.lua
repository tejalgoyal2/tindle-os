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
local Clock = require("tindle/clock")
local Features = require("tindle/features")
local Library = require("tindle/library")
local Light = require("tindle/light")
local Line = require("tindle/line")
local Link = require("tindle/link")
local Looks = require("tindle/looks")
local Power = require("tindle/power")
local Picture = require("tindle/picture")
local Prefs = require("tindle/prefs")
local Room = require("tindle/room")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local Sync = require("tindle/sync")
local Timer = require("tindle/timer")
local Zoom = require("tindle/zoom")

-- KOReader rebuilds plugins whenever it moves between a book and the library, so what must
-- outlive that sits here.
local live = { page = nil, app = nil, saying = nil }

-- The Wi-Fi switch and what's going on beside it.
local function look() if live.page and live.page.place and live.page.refreshStatus then live.page:refreshStatus() end end

local App = WidgetContainer:extend{ ui = nil, shell = nil }

function App:init()
    Link.heard = look
    require("tindle/guard").install()
    Store.open()
    Clock.set() -- before anything asks what day it is
    Safe.call("KOReader's extras", require("tindle/lean").start)
    live.app = self
    on.leaving = nil -- still here, so whoever was leaving has changed their mind
    on.goodbye = function(again) if live.app then live.app:goodbye(again) end end
    require("tindle/tidy").later()
    Safe.call("wifi", Link.lookout) -- it may have been on when KOReader started
    if not Store.file:isTrue("one_line") then Safe.call("the line on a page", Prefs.oneLine); Store.keep("one_line", true) end
    if not Store.file:isTrue("one_corner") then Safe.call("the time on a page", Prefs.oneCorner); Store.keep("one_corner", true) end
    Power.ui = self.ui
    if not on.rested then on.rested = true; Safe.call("falling asleep", Power.fresh) end
    Safe.call("the battery", Power.move)
    -- Once: what the battery did before this version says nothing about this one.
    if not Store.file:readSetting("power_since") then Safe.call("the battery", Power.forget) end
    Timer.heard = function(...) if live.app then live.app:rang(...) end end
    Safe.call("the focus timer", Timer.arm)
    Dispatcher:registerAction("tindle_home", { category = "none", event = "TindleHome", title = _("Tindle OS"), general = true })
    if not self.ui.document then self:wayBack() end
end

function App:broken() return live.page and live.page.broken end

-- Pages ------------------------------------------------------------------------------------

-- One page at a time. The new one covers the old before it goes, so nothing shows between them.
function App:go(name, args)
    if Features.off(name) then name, args = Prefs.get("start", "page"), nil end
    args = args or {}
    if self.ui.document then -- from a page that lies over a book: the book is put away first
        live.want = { name, args }
        return self:onTindleHome()
    end
    args.app, args.over = self, nil
    self:put(name, args)
end
-- Home is the page you chose for it: Today, the whole month or the library.
function App:home()
    local name = Prefs.get("start", "page")
    if not live.page or live.page.start ~= name then self:go(name) end
end
function App:put(name, args)
    local before = live.page
    live.page = require("tindle/" .. name):new(args)
    UIManager:show(live.page)
    if before then UIManager:close(before) end
end
-- A page of ours over the open book, which stays as it is. Going back is only lifting it off again.
function App:over(name, args)
    args.app, args.over = self, self.ui.document.file
    self:put(name, args)
end
function App:under()
    local page = live.page
    live.page = nil
    Library.forget()
    if page then UIManager:close(page, "partial") end
end

function App:showHome()
    live.away, on.opening = nil, nil
    Power.note("awake")
    local want = live.want or { Prefs.get("start", "page") }
    live.want = nil
    if want[1] == "series" then -- counted anew, now that the chapter is closed
        local name = want[2].series.name
        want = { "shelves" }
        for _i, s in ipairs(Library.scan().manga) do if s.name == name then want = { "series", { series = s } } end end
    end
    self:go(want[1], want[2])
    -- A new version that came in while a book was open.
    if on.waiting then
        on.waiting = nil
        Safe.later(0.3, "changing over", function()
            if live.app == self and not self.gone and not self.ui.document and UIManager:getTopmostVisibleWidget() == live.page and self.shell:changeOver() then self:arrived() end
        end)
    end
    -- Looking through KOReader's records can wait until the page is up.
    Safe.later(1.5, "after opening", function()
        if live.app ~= self or self.gone then return end
        if require("tindle/harvest").all() and live.page and live.page.place == "home" then live.page:refresh() end
        Safe.call("new settings", Prefs.apply, self)
        Safe.call("evening light", Light.evening)
        self:prepareSleep()
        -- A look that was chosen but isn't here yet doesn't wait for tomorrow.
        if Looks.missing() and Sync.paired() and not live.looked and Prefs.get("sync", "auto") > 0 then live.looked = true; self:update(false) else self:daily() end
        -- Get to know the rest of the library a few books at a time, each of them only once.
        local lib, wanted = Library.scan(), {}
        for _i, item in ipairs(lib.all) do if item.shelf ~= "manga" then wanted[#wanted + 1] = item end end
        for _i, s in ipairs(lib.manga) do wanted[#wanted + 1] = s.items[1]; wanted[#wanted + 1] = (Library.opener(s)) end
        for i = 2, 6 do for _j, s in ipairs(lib.manga) do if s.items[i] then wanted[#wanted + 1] = s.items[i] end end end -- to choose a front from
        local missing, first = Library.missing(wanted), {}
        for _i, s in ipairs(lib.manga) do if s.at > 0 then for _j, item in ipairs(Library.unsure(s)) do first[#first + 1] = item end end end -- which volume you're in
        for _i, item in ipairs(missing) do if #first < 8 then first[#first + 1] = item end end
        Library.draw({ unpack(first, 1, math.min(16, #first)) }, function() end)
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
    Timer.disarm()
    Line.still()
    if live.page then UIManager:close(live.page); live.page = nil end
    Store.tidy()
    -- Fonts belong to a version's folder; let go of the ones nobody will ask for again.
    local faces = require("ui/font").faces
    for key in pairs(faces) do if type(key) == "string" and key:find("Tindle-", 1, true) then faces[key] = nil end end
end

-- Leaving KOReader, whichever way. What's written down is safe, the timers stop, and no page of ours
-- stays up, or KOReader would wait behind it for ever.
function App:goodbye(again)
    Safe.call("leaving", function()
        self:sitting()
        Power.let()
        self:stop()
    end)
    -- The Kindle's own system looks for updates as soon as it's back, and one of those would take KOReader
    -- off again. So it always finds airplane mode on.
    if not again then Safe.call("airplane mode", Link.away) end
end
-- Out of Tindle: to the Kindle's own screen, or straight back in (`again`).
function App:quit(again)
    on.leaving = true
    local bye
    Safe.call("leaving", function()
        bye = require("tindle/farewell"):new{ app = self, again = again }
        UIManager:show(bye)
        UIManager:forceRePaint()
    end)
    -- The very thing KOReader's own menu does. Every part of it hears this and puts its things away, and Guard
    -- has ours do the same.
    UIManager:nextTick(function()
        UIManager:broadcastEvent(Event:new(again and "Restart" or "Exit"))
        -- KOReader is done when nothing is on the screen any more, so this page goes last. Its picture stays
        -- until the Kindle draws something else.
        local tries = 0
        local function last()
            local up = UIManager._window_stack
            tries = tries + 1
            if up and #up > 1 and tries < 25 then UIManager:scheduleIn(0.2, last) return end
            if bye and up then UIManager:close(bye) end
            if up and #UIManager._window_stack > 0 then UIManager:quit(again and 85 or 0) end -- something wouldn't go
        end
        if not again then last() end
    end)
end

-- The focus timer is over: the page itself shows it, and anywhere else a short note does.
function App:rang(worked, resting)
    if live.page and live.page.place == "focus" then return live.page:changed() end
    if live.page and live.page.place == "home" then live.page:refresh() end
    local work, rest = Timer.plan()
    UIManager:show(InfoMessage:new{ text = worked and work .. " " .. (resting and _("minutes done. Rest for") .. " " .. rest .. "." or _("minutes done.")) or _("The break is over."), timeout = 12 })
end

-- Covers a page wants and doesn't have; the page is drawn again once they're there. `also` are chapters to
-- look at for the cover of their volume.
function App:fill(items, panel, also)
    local page, missing = panel or live.page, Library.missing(items)
    for _i, item in ipairs(also or {}) do missing[#missing + 1] = item end
    if #missing == 0 then return end
    Library.draw(missing, function() if page and page.bb then page:refresh() end end)
end

-- A cover over the whole screen. `own` is the id of a picture you chose for it.
function App:showCover(item, own)
    if own and not util.fileExists(Library.coverFile(own)) then own = nil end
    local screen = Device.screen
    UIManager:show(require("tindle/front"):new{ app = self, load = function(say) require("tindle/big").whole(item, own and Library.coverFile(own), screen:getWidth(), screen:getHeight(), say) end })
end
function App:tell(text) UIManager:show(InfoMessage:new{ text = text, timeout = 4 }) end

-- Take a book off the shelf.
function App:look(item, series) UIManager:show(require("tindle/book"):new{ app = self, item = item, series = series }) end
-- Its tags may have changed what the page underneath shows.
function App:tagged() if live.page and live.page.place == "shelves" then if live.page.sort then live.page:sort() end live.page:refresh() end end

-- KOReader's file browser is still underneath, for moving and deleting files. It gets a button
-- that leads back here, its house icon does too, and so does waking the Kindle up.
function App:showFiles(menu)
    live.away = true
    Library.forget()
    local page = live.page
    live.page = nil
    if page then UIManager:close(page, "full") end
    if menu then UIManager:nextTick(Safe.wrap("KOReader's menu", function() self:openMenu() end)) end
end
-- What it will look like asleep.
function App:peek() UIManager:show(require("tindle/peek"):new{ app = self }) end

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

-- Taking something off the Kindle for good: asked twice.
function App:bin(name, fn)
    self:sure(_("Remove this from the Kindle?") .. "\n\n" .. name, _("Remove"), function()
        UIManager:nextTick(Safe.wrap("asking again", function() self:sure(_("Are you sure? The file is deleted and can't be brought back.") .. "\n\n" .. name, _("Delete it"), fn) end))
    end)
end
function App:sure(text, yes, fn)
    UIManager:show(require("ui/widget/confirmbox"):new{ text = text, ok_text = yes, ok_callback = Safe.wrap("a choice", fn) })
end

-- Wi-Fi, by hand ----------------------------------------------------------------------------
-- Is it on, and is it still on its way there?
function App:wifi() return Link.wifi() end
function App:toggleWifi()
    if not Link.toggle() then UIManager:show(InfoMessage:new{ text = _("Wi-Fi is being used right now. It goes off again by itself."), timeout = 3 }) end
end
function App:networks() require("ui/network/manager"):toggleWifiOn(look, true, true) end
function App:onNetworkConnected() look() end
function App:onNetworkDisconnected() look() end
function App:busy() return live.saying end

-- Shadows of what was on the screen before go away when every spot of it has been black and white once.
function App:clean()
    local screen = Device.screen
    if screen.refreshFull then
        local Blitbuffer, W, H = require("ffi/blitbuffer"), screen:getWidth(), screen:getHeight()
        for _i, tone in ipairs{ Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE } do
            screen.bb:fill(tone)
            screen:refreshFull(0, 0, W, H)
        end
    end
    UIManager:setDirty("all", "full")
end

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
-- By itself this happens as often as you chose; `asked` is you tapping Sync.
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
        local got, news, look_new, build_new = {}, 0, nil, nil
        local function finish(reply)
            Link.down()
            live.busy = false
            say(nil)
            reply.got, reply.news, reply.look, reply.build = got, news, look_new, build_new
            live.app:updated(reply, asked)
        end
        -- What arrives and what leaves is only known afterwards. So once it's done the website is told right
        -- away, instead of showing how things were until tomorrow. Three rounds at most.
        local function round(n)
            return Sync.run(function(now)
                say(now == "update" and _("Getting the new version") or _("Getting") .. " " .. now:gsub("/", " " .. _("of") .. " "))
            end, function(reply)
                if reply.error then
                    if n > 1 then reply.error = nil end -- the part that matters went well
                    return finish(reply)
                end
                for _i, b in ipairs(reply.got or {}) do got[#got + 1] = b end
                news, look_new, build_new = news + (reply.news or 0), reply.look or look_new, reply.build or build_new
                Safe.call("what came in", live.app.settle, live.app, reply)
                if n < 3 and Sync.owes() then
                    say(_("Telling the website"))
                    if round(n + 1) then return end
                end
                finish(reply)
            end, n > 1)
        end
        if not round(1) then Link.down(); live.busy = false; say(nil) end
    end)
end

-- Put away what a sync brought: new books onto the shelf, unwanted ones off it, new choices made so.
function App:settle(reply)
    if reply.look_gone and reply.look_gone == Looks.now() then Prefs.share("calendar", "look", "valley") end
    local new = {}
    for _i, b in ipairs(reply.got or {}) do if b.id then new[b.id] = true end end
    if next(new) then Library.forget(); Library.scan() end
    Library.clear(self.ui.document and self.ui.document.file, new)
    if #(reply.got or {}) > 0 or (reply.news or 0) > 0 then self.known, self.made = nil, nil; Room.forget() end -- there may be another chapter after this one now
    if (reply.news or 0) > 0 then Prefs.apply(self); Light.evening() end
end

function App:updated(reply, asked)
    if reply.look then Looks.forget(); require("tindle/scene").forget() end
    if (reply.news or 0) > 0 or reply.look or #(reply.got or {}) > 0 then self:prepareSleep() end
    -- Only change over when nothing else is open; otherwise it waits for the next time you're here.
    if reply.build and live.page and not self.ui.document and UIManager:getTopmostVisibleWidget() == live.page and self.shell:changeOver() then return self:arrived() end
    if reply.build then on.waiting = true end
    if live.page then
        if live.page.reload and (#reply.got > 0 or (reply.news or 0) > 0) then live.page:reload() end
        if live.page then live.page:refresh() end
    end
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

function App:arrived() UIManager:show(InfoMessage:new{ text = _("Tindle OS has something new. Everything is where you left it."), timeout = 4 }) end

function App:noWifi()
    UIManager:show(require("ui/widget/confirmbox"):new{
        text = _("Couldn't join Wi-Fi. Choose a network?"), ok_text = _("Networks"),
        ok_callback = function() require("ui/network/manager"):toggleWifiOn(function() live.app:update(true) end, true, true) end,
    })
end

-- By itself, on opening or waking: every few hours, once a day, a week or a month, or never, whichever you chose.
-- Not on a nearly empty battery. If it can't get through it tries again an hour later, a few times at most a day.
function App:daily()
    local often = Prefs.get("sync", "auto")
    if often == 0 or not Sync.paired() or live.busy then return end
    local now, tried = os.time(), Store.file:readSetting("tried") or {}
    local last = Sync.last()
    if often == 4 then
        if now - last < 4 * 3600 and now >= last then return end
    elseif last > 0 then -- counted in days on the calendar, so a week is a week whatever the hour was
        local from, today = Store.day(last), Store.today()
        if today >= from and today < Store.shift(from, often) then return end
    end
    if tried.day ~= Store.today() then tried = { day = Store.today(), n = 0, at = 0 } end
    if tried.n >= (often == 4 and 8 or 3) or now - tried.at < 3600 and now >= tried.at then return end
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
    Clock.set() -- the hour may have changed in its sleep
    self.since = os.time()
    Power.note("awake")
    Power.again()
    if self.ui.document then Line.wait(self.ui) end
    Safe.call("the focus timer", Timer.arm) -- it may have rung while it slept
    Safe.call("evening light", Light.evening)
    if not self.ui.document then
        if live.away or not live.page then self:showHome() return end
        if live.page.today and live.page.today ~= Store.today() then live.page:goToday() end
        live.page:refresh()
    end
    if live.page and live.page.minute then live.page:minute() end
    Safe.later(2, "sleep picture", function() if not self.gone then require("tindle/sleep").prepare() end end)
    Safe.later(5, "after waking", function() if live.app == self and not self.gone then self:daily() end end)
end

function App:onSuspend()
    if live.page and live.page.still then live.page:still() end -- no clock ticks behind the sleep page
    Line.still()
    self:sitting()
    Power.note("asleep")
    Safe.call("the next sleep picture", require("tindle/sleep").next)
    Store.tidy()
end
function App:onFlushSettings() Store.tidy() end
-- Plugged in or out: the battery's sums begin a new line, and a desk clock may have to think again.
function App:onCharging() Power.note("awake"); if live.page and live.page.hold then live.page:hold() end end
App.onNotCharging = App.onCharging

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
            UIManager:show(InfoMessage:new{ text = _("Tap the bottom of a page for the reading bar and the way back to Tindle. Swipe down from the top for the light and how the text looks.") })
        end)
    end
    self:takeOver()
    Safe.call("the pictures", self.pictures, self)
    Line.put(self.ui)
    Room.limit()
    Room.watch(self.ui)
    Safe.later(0.8, "a new chapter", Room.loud) -- its first page has been drawn by then
    Safe.later(3, "the chapters beside it", function() if not self.gone then self:sides() end end) -- so the reading bar needn't
    if require("tindle/sleep").covers() then self:prepareSleep() end -- another book, another cover
end

-- The gestures of KOReader's that stay in a book: a corner to mark the page, a diagonal swipe that cleans the
-- screen, and two fingers apart or together for bigger or smaller text. The others open things you'd never find
-- on purpose.
local STAY = { tap_top_right_corner = true, short_diagonal_swipe = true }
local TEXT = { spread_gesture = true, pinch_gesture = true }
-- Along the edges it's the light and its warmth, as in KOReader, but in our ten levels, so the blocks in the
-- reading bar and in More always say what your finger did.
local EDGES = { one_finger_swipe_left_edge_down = { "light", false }, one_finger_swipe_left_edge_up = { "light", true }, one_finger_swipe_right_edge_down = { "warmth", false },
    one_finger_swipe_right_edge_up = { "warmth", true }, two_finger_swipe_south = { "light", false }, two_finger_swipe_north = { "light", true } }

-- KOReader's two in-book menus, its status line and its last-page question make way for Tindle's. If
-- ours can't open for any reason, theirs still does.
function App:takeOver()
    local ui = self.ui
    local menu, config, status, footer, gestures = ui.menu, ui.config, ui.status, ui.view and ui.view.footer, ui.gestures
    -- Keeping the last page ready for next time is a nicety; it must never stop a book from closing.
    local pages = package.loaded["document/doccache"]
    if pages and not pages.tindle_kept then
        pages.tindle_kept = pages.serialize
        -- The next chapter is made ready in another process, which may have thrown out an old page. KOReader's list
        -- still has that one, and then it trips over it, every time, and never clears up again. So: look first.
        pages.serialize = function(...) return Safe.call("page cache", function(...) pages:refreshSnapshot(); return pages.tindle_kept(...) end, ...) end
    end
    local function bar(whole)
        return Safe.call("reading bar", function()
            local panel = require("tindle/bookmenu"):new{ app = self, ui = ui, whole = whole }
            UIManager:show(panel)
            UIManager:forceRePaint()
            if panel.broken then UIManager:close(panel) return false end
            -- Somebody who opens the bar may be on the way to the next chapter.
            Safe.later(0.6, "the next chapter", function() if not self.gone and ui.document then self:ahead(true) end end)
            return true
        end)
    end
    local function open(theirs, whole)
        return function(this, ...) return bar(whole) or theirs(this, ...) end
    end
    if menu and not menu.tindle_kept then
        menu.tindle_kept = menu.onShowMenu
        local ours, all = open(menu.onShowMenu, false), open(menu.onShowMenu, true)
        menu.onTapShowMenu = function(this) return ours(this) end
        menu.onSwipeShowMenu = function(this, ges) if ges and ges.direction == "south" then return all(this) end end -- like everywhere else: down from the top is the light
    end
    if config and not config.tindle_kept then
        config.tindle_kept = config.onShowConfigMenu
        local ours = open(config.onShowConfigMenu, false)
        config.onTapShowConfigMenu = function(this) return ours(this) end
        config.onSwipeShowConfigMenu = function(this, ges) if ges and ges.direction == "north" then return ours(this) end end
    end
    -- Its status line catches taps before anything else at the bottom does.
    if footer and not footer.tindle_kept then
        footer.tindle_kept = footer.TapFooter or true
        footer.TapFooter = function() return bar(false) end
        footer.onHoldFooter = function() return bar(false) end
    end
    if gestures and gestures.gestureAction and not gestures.tindle_kept then
        gestures.tindle_kept = gestures.gestureAction
        gestures.gestureAction = function(this, action, ges)
            if STAY[action] or TEXT[action] and ui.rolling then return gestures.tindle_kept(this, action, ges) end
            local edge = EDGES[action]
            if edge then return Safe.call("the light", Light.along, edge[1], edge[2], ges and ges.distance) end
            if ges and ges.ges == "tap" and tostring(action):find("corner", 1, true) then return bar(false) end
        end
        -- The first finger that bends on its way gets a question from KOReader about gestures in several parts.
        -- There are none here. Along the edge it's still the light.
        gestures.multiswipeAction = function(_this, _parts, ges)
            local edge = ges and ges.pos and Light.edge(ges)
            if edge and (ges.distance or 0) > Device.screen:getHeight() / 8 then return Safe.call("the light", Light.along, edge, ges.direction == "north", ges.distance) end
        end
    end
    local ask = status and status.onEndOfBook
    if ask then
        status.onEndOfBook = function(...)
            if not ui.document then return true end -- closed already, and this turn came too late
            local done = Safe.call("the end", function()
                local after = self:sides()[1]
                self:sitting(true)
                if after then self:switchTo(after)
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
-- A manga is drawn at its own size and crisp, and a finger held on it looks closer at that spot. KOReader
-- would guess which panel you meant, cut it out and show it alone, now and then lying on its side.
function App:pictures()
    local ui = self.ui
    local item, zooming, hold = ui.document and Library.find(ui.document.file), ui.zooming, ui.highlight
    if not item or item.shelf ~= "manga" or not Zoom.can(ui) or not zooming or zooming.tindle_kept or not zooming.getZoom then return end
    local _ink, crisp = Picture.choice(item.series)
    Picture.put(ui.document, crisp)
    Line.under(ui)
    local theirs = zooming.getZoom
    zooming.tindle_kept = theirs
    -- KOReader keeps a strip free at the bottom while its page number shows, and a page made for this screen
    -- would shrink to fit above it. That one stays off; the line along the top is ours (line.lua).
    local called = Line.name(item)
    local function whole() if ui.view then ui.view.footer_visible, ui.view.tindle_name = false, called end end
    whole()
    zooming.getZoom = function(...)
        whole()
        local zoom, wide, high = theirs(...)
        return zoom and Picture.snap(zoom), wide, high
    end
    if zooming.setZoom and zooming.current_page then zooming:setZoom() end
    local function closer(_this, _arg, ges)
        Safe.call("zoom", function() UIManager:show(Zoom:new{ app = self, ui = ui, spot = ges and ges.pos }) end)
        return true
    end
    if hold then hold.onHold = closer end
    zooming.onSpread = closer
    zooming.onPinch = function() return true end
end
-- From one chapter straight into another.
function App:switchTo(item)
    local ui = self.ui
    if not mayOpen() then return end
    UIManager:nextTick(Safe.wrap("another chapter", function()
        if not ui.document then return end
        if not util.fileExists(item.file) then on.opening = nil; Library.forget() return self:onTindleHome() end
        self:prime(item.file)
        local page = live.page
        live.page = nil
        if page then UIManager:close(page) end
        -- Its first page, or else the last one of this chapter, stays up until KOReader is ready. No message.
        -- When there is no first page yet, whatever lay over this one has to be taken off the screen first. KOReader
        -- closes the book before that happens, and then the reading bar came up once more on its way out.
        if Safe.call("the next page", Room.show, ui, item.file) then Safe.call("the next page", Room.softly) else UIManager:forceRePaint() end
        ui:switchDocument(item.file, true)
    end))
end
-- From a chapter to all of them. Going back from there is the page you were on.
function App:toSeries(item)
    self:sitting()
    Library.forget()
    for _i, s in ipairs(Library.scan().manga) do if item and s.name == item.series then return self:over("series", { series = s }) end end
    self:onTindleHome()
end

function App:onPageUpdate()
    self.turns = (self.turns or 0) + 1
    if self.turns % 10 == 0 then Safe.call("evening light", Light.evening) end -- reading into the evening
    if self.turns % 2 == 0 then Safe.call("the next chapter", self.ahead, self) end
end
-- The chapters before (-1) and after (1) the open one, looked up once.
function App:sides()
    local file = self.ui.document and self.ui.document.file
    if not file then return {} end
    if self.known ~= file then
        self.known = file
        self.around = { [-1] = Library.beside(file, -1), [1] = Library.beside(file, 1) }
        Library.forget() -- the rest of the library needn't stay in memory
    end
    return self.around
end
-- Four pages from the end the next chapter is made ready, or `now`.
function App:ahead(now)
    local ui = self.ui
    if not ui.paging or not ui.document or not now and (ui.document:getPageCount() or 0) - (ui:getCurrentPage() or 0) > 4 then return end
    if ui.document.file == self.made then return end
    self.made = ui.document.file
    local after = self:sides()[1]
    if after then
        local _ink, crisp = Picture.choice(after.series)
        self:prime(after.file)
        Room.ahead(ui, after.file, crisp, tonumber(require("docsettings"):open(after.file):readSetting("last_page")))
    end
end
function App:sitting(finished)
    if not self.ui.document or not self.since then return end
    local seconds = os.time() - self.since
    if finished or self.turns >= 3 or seconds >= 120 then require("tindle/reading").finish(self.ui, seconds) end
    self.since, self.turns = os.time(), 0
end
function App:onCloseDocument()
    self:sitting()
    Line.still()
    UIManager:nextTick(Safe.wrap("closing a chapter", Room.clear)) -- closed by then, and nothing else open yet
end

function App:currentBook()
    local file = G_reader_settings:readSetting("lastfile")
    if not file or not util.fileExists(file) then return end
    local item = Library.find(file)
    if not item then return { file = file, title = file:match("([^/]+)%.%w+$") or file, note = "", read = 0 } end
    local rec, read = item.rec, item.rec.read or 0
    local percent = math.floor(read * 100 + 0.5) .. "%"
    if item.shelf == "manga" then
        local after = read > 0.97 and Library.after(file)
        while after and (after.rec.read or 0) > 0.97 do after = Library.after(after.file) end
        if after then -- done with this one, so it offers the next
            read = after.rec.read or 0
            item, file, percent = after, after.file, read > 0 and math.floor(read * 100 + 0.5) .. "%" or _("Next")
        end
        return { file = file, title = item.series, label = item.label, author = _("Chapter") .. " " .. (item.label or "1"), note = percent, read = read }
    end
    return { file = file, title = rec.title or item.name, author = rec.author, note = percent, read = read }
end

-- Straight back into the book, where you left it.
function App:resume()
    local book = self:currentBook()
    if book then self:openBook(book.file) else self:go("shelves") end
end

-- Before a file opens. A book remembers whether it had the line along the top, and a manga opens right to
-- left unless you said otherwise for that series.
function App:prime(file)
    local item = Library.find(file)
    if not item then return end
    local doc = require("docsettings"):open(file)
    if item.shelf == "artifacts" and file:match("%.pdf$") and doc:readSetting("kopt_page_scroll") == nil then -- made the size of the screen, so it's shown whole
        doc:saveSetting("kopt_page_scroll", 0)
        doc:saveSetting("zoom_mode", "page")
        doc:flush()
    end
    if item.shelf ~= "manga" then
        local had, want = doc:readSetting("copt_status_line"), Prefs.get("reading", "books") == "top" and 0 or 1
        if had ~= nil and had ~= want then doc:saveSetting("copt_status_line", want); doc:flush() end
        return
    end
    local rtl = require("tindle/series").backwards(item.series)
    local fresh = doc:readSetting("kopt_page_scroll") == nil
    local way, ink = Store.settings["way:" .. item.series] or {}, (Picture.choice(item.series))
    local anew = (way.fit or way.ink) and doc:readSetting("tindle_way") ~= way.at -- the series was given another look since
    if fresh or anew or doc:readSetting("inverse_reading_order") ~= rtl then
        doc:saveSetting("inverse_reading_order", rtl)
        if fresh then -- a whole page at a time, unless you've since changed it yourself
            doc:saveSetting("kopt_page_scroll", 0)
            doc:saveSetting("zoom_mode", "page")
            if ink then doc:saveSetting("kopt_contrast", ink) end
        end
        if anew then
            if way.fit then doc:saveSetting("zoom_mode", way.fit) end
            if way.ink then doc:saveSetting("kopt_contrast", way.ink) end
            doc:saveSetting("tindle_way", way.at)
        end
        doc:flush()
    end
end

function App:openBook(file)
    local here = self.ui.document
    if here and here.file == file then return self:under() end
    if here and util.fileExists(file) then return self:switchTo({ file = file }) end
    if not util.fileExists(file) then
        Library.forget()
        UIManager:show(InfoMessage:new{ text = _("That file isn't on the Kindle any more.") })
        self:go("shelves")
        return
    end
    if not mayOpen() then return end
    local item = Library.find(file)
    if item then Library.putOff(item, false) end -- in your hands again
    self:prime(file)
    Library.forget() -- the whole library doesn't need to sit in memory while you read
    local page = live.page
    live.page = nil
    if page then UIManager:close(page) end
    collectgarbage()
    self.ui:openFile(file)
end

function App:leave()
    self:sure(_("Close Tindle? You go to the Kindle's own screen. Start KOReader there to come back."), _("Close"), function() self:quit() end)
end

return App
