-- The starter against updates that go wrong in every way we could think of. Run by dev/ko.sh test.
dofile("setupkoenv.lua")
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
local util, lfs = require("util"), require("libs/libkoreader-lfs")
local queue = {}
package.loaded["datastorage"] = { getDataDir = function() return dir end }
package.loaded["ui/uimanager"] = { nextTick = function(_, f) queue[#queue + 1] = f end, scheduleIn = function() end, unschedule = function() end, forceRePaint = function() end }
package.loaded["ui/widget/container/widgetcontainer"] = { extend = function(self, t) t.__index = t; t.new = function(c, o) setmetatable(o, c); if o.init then o:init() end return o end; t.extend = self.extend; return t end }
local n = 0
local function is(got, want, what) n = n + 1; if got ~= want then error(what .. ": got " .. tostring(got) .. ", wanted " .. tostring(want), 2) end end

local GOOD = [[local App = {}
App.__index = App
function App:new(o) return setmetatable(o, App) end
function App:showHome() RAN = VERSION end
function App:broken() end
function App:stop() STOPPED = VERSION end
function App:onPing(a) return VERSION .. a end
function App:onBoom() error("boom") end
return App]]
local function build(v, code) util.makePath(dir .. "/tindle/builds/" .. v); util.writeToFile(code or GOOD:gsub("VERSION", v), dir .. "/tindle/builds/" .. v .. "/app.lua") end
-- A copy of the starter next to a small app of its own.
os.execute("mkdir -p " .. dir .. "/t.koplugin/app && cp /ko/tested/main.lua " .. dir .. "/t.koplugin/")
util.writeToFile((GOOD:gsub("VERSION", "3")), dir .. "/t.koplugin/app/app.lua"); util.writeToFile("3", dir .. "/t.koplugin/app/build")
local on
local loaders = #package.loaders
local function start(document) -- KOReader starting from nothing
    while #package.loaders > loaders do table.remove(package.loaders, 2) end
    for name in pairs(package.loaded) do if name:match("^tindle/") then package.loaded[name] = nil end end
    RAN, queue = nil, {}
    local Shell = dofile(dir .. "/t.koplugin/main.lua")
    on = package.loaded["tindle/on"]
    local s = Shell:new{ ui = { document = document, menu = { registerToMainMenu = function() end } } }
    for _, f in ipairs(queue) do f() end
    return s
end
local function settle() os.remove(dir .. "/tindle/builds/trying") end

local s = start(); is(RAN, 3, "the copy from USB runs")
is(s:handleEvent({ handler = "onPing", args = { "!", n = 1 } }), "3!", "events reach it")
is(s:handleEvent({ handler = "onNothing", args = { n = 0 } }), nil, "and ones it doesn't know pass by")
is(s:handleEvent({ handler = "onBoom", args = { n = 0 } }), nil, "an error inside it is caught")
is(on.problem:match("boom"), "boom", "and written down")

build(4); is(s:changeOver(), true, "a new version takes over while running"); is(RAN, 4, "it's really that one"); is(STOPPED, 3, "after the old one stopped"); is(s:changeOver(), false, "once")
settle(); start(); is(RAN, 4, "and is still there next time")
start({}); is(RAN, nil, "in a book it stays out of the way")
settle()
build(5, "return ("); s = start(); is(RAN, 4, "code that doesn't read: back to the last good one"); is(on.problem:match("Version 5") ~= nil, true, "and says which")
settle(); build(6, "error('no')"); start(); is(RAN, 4, "code that fails at once")
settle(); build(7, (GOOD:gsub("function App:broken%(%) end", "function App:broken() return 'home' end"))); s = start(); is(RAN, 4, "a first page that can't be drawn")
settle(); build(8, (GOOD:gsub("RAN = VERSION", "error('x')"))); is(s:changeOver(), false, "a failed change-over says so"); is(RAN, 4, "and leaves you where you were")
settle(); build(9); start(); is(RAN, 9, "the next good one runs")
start(); start(); is(RAN, 4, "one that takes KOReader down twice while starting is given up"); start(); is(RAN, 4, "for good")
settle(); build(10); s = start(); s:handleEvent({ handler = "onSaveSettings", args = { n = 0 } }); start(); s = start(); s:handleEvent({ handler = "onSaveSettings", args = { n = 0 } }); start(); is(RAN, 10, "quitting quickly isn't a crash")
settle(); s = start(); build(11); s:changeOver(); is(RAN, 11, "on to the next")
is(lfs.attributes(dir .. "/tindle/builds/4"), nil, "old versions are cleared away"); is(lfs.attributes(dir .. "/tindle/builds/10", "mode"), "directory", "except the last one")
util.makePath(dir .. "/tindle/builds/12.part"); settle(); start(); is(RAN, 11, "half a download is never run")
util.writeToFile("20", dir .. "/t.koplugin/app/build"); settle(); start(); is(RAN, 3, "a newer copy over USB wins")
-- The net under KOReader: one bad tap or timer is skipped, a storm of them starts it over.
do
    local UI, time = package.loaded["ui/uimanager"], { now = function() return 100 end, s = function(n) return n end }
    package.loaded["ui/time"] = time
    local restarts, queue2 = 0, {}
    UI.restartKOReader = function() restarts = restarts + 1 end
    UI.sendEvent = function(_, e) if e == "bad" then error("tap") end return "fine" end
    UI.broadcastEvent = function() end
    UI._checkTasks = function() while queue2[1] do table.remove(queue2, 1)() end return 7, 100 end
    package.loaded["tindle/on"].guarded = nil
    local reads = 0
    local Pdf = { getEmbeddedAnnotations = function() reads = reads + 1 return { "one" } end }
    package.loaded["document/pdfdocument"] = Pdf
    local cached = { copy = function() return "its own" end }
    local Doc = { drawPagePart = function() return cached, true end }
    package.loaded["document/document"] = Doc
    local Viewer = { init = function() end }
    package.loaded["ui/widget/imageviewer"] = Viewer
    dofile("/ko/tested/app/guard.lua").install()
    -- KOReader itself crashes when manga is searched for a PDF's annotations.
    util.writeToFile("%PDF-1.7 and so on", dir .. "/real.pdf"); util.writeToFile("PK a zip", dir .. "/manga.cbz"); util.writeToFile("PK a zip", dir .. "/not.pdf")
    is(Pdf.getEmbeddedAnnotations({ file = dir .. "/manga.cbz" }), nil, "manga has no annotations to import"); is(Pdf.getEmbeddedAnnotations({ file = dir .. "/not.pdf" }), nil, "nor has a zip called pdf")
    is(Pdf.getEmbeddedAnnotations({ file = dir .. "/gone.pdf" }), nil, "nor a file that's gone"); is(reads, 0, "and KOReader never looks")
    is(#Pdf.getEmbeddedAnnotations({ file = dir .. "/real.pdf" }), 1, "a real PDF still works")
    local part, turned = Doc:drawPagePart()
    is(part, "its own", "a zoomed panel isn't borrowed from the cache"); is(turned, true, "and is still turned the right way")
    local one, other = { image = part, image_disposable = false }, { image = "a cover", image_disposable = false }
    Viewer.init(other); Viewer.init(one); is(one.image_disposable, true, "its viewer releases it"); is(other.image_disposable, false, "and other pictures are left alone")
    is(UI:sendEvent("good"), "fine", "what works is left alone"); is(UI:sendEvent("bad"), nil, "what doesn't is skipped")
    local ran = 0
    queue2 = { function() ran = ran + 1 end, function() error("timer") end, function() ran = ran + 1 end }
    local wake, now = UI:_checkTasks()
    is(ran, 2, "the timers after a bad one still run"); is(wake, 7, "and it knows when to wake up"); is(now, 100, "and what time it is")
    is(package.loaded["tindle/on"].problem:match("timer") ~= nil, true, "and what went wrong is written down")
    local home, quits = 0, 0
    package.loaded["apps/filemanager/filemanager"] = { showFiles = function() home = home + 1 end }
    UI.quit = function() quits = quits + 1 return 0 end
    UI:unsetRunForeverMode()
    package.loaded["tindle/on"].opening = os.time()
    is(UI:_gated_quit(), false, "nothing on screen while a book opens"); is(home, 0, "waits for the book")
    package.loaded["tindle/on"].opening = os.time() - 7
    is(UI:_gated_quit(), false, "it never came"); is(home, 1, "so home it is"); home = 0
    package.loaded["tindle/on"].opening = nil
    is(UI:_gated_quit(), false, "nothing on screen isn't the end"); is(home, 1, "it goes home")
    -- A new version without a restart: the old net stays, but what the new one does better counts at once.
    local tap, old = UI.sendEvent, UI._gated_quit
    dofile("/ko/tested/app/guard.lua").install(); UI:unsetRunForeverMode()
    is(UI.sendEvent, tap, "the net isn't put down twice"); is(UI._gated_quit ~= old, true, "going home is the new version's")
    reads = 0; Pdf.getEmbeddedAnnotations({ file = dir .. "/real.pdf" }); is(reads, 1, "and nothing piles up")
    UI:broadcastEvent({ handler = "onExit" }); UI:_gated_quit(); is(quits, 1, "but leaving on purpose still works")
    for _ = 1, 20 do UI:sendEvent("bad") end
    is(restarts, 1, "too many in a minute: start over, once")
end
os.execute("rm -r " .. dir)
print("start good: " .. n .. " checks")
os.exit(0)
