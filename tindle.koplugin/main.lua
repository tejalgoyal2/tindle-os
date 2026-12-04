--[[
The one part that updates never touch. It starts the newest Tindle on this Kindle and, if that
one can't start, goes back to the one before it. So a bad update can't lock you out.

  app/                     the Tindle that was copied over USB, always kept
  tindle/builds/<number>/  the ones that came over Wi-Fi
]]
local DataStorage = require("datastorage")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local HERE = debug.getinfo(1, "S").source:match("^@(.*)/main%.lua$")
local BUILDS = DataStorage:getDataDir() .. "/tindle/builds"

-- KOReader rebuilds plugins between a book and the library; what is running outlives that here.
local on = package.loaded["tindle/on"]
if not on then
    on = { builds = BUILDS }
    package.loaded["tindle/on"] = on
    table.insert(package.loaders, 2, function(name)
        local file = name:match("^tindle/(%w+)$")
        if not file or not on.dir then return end
        local chunk, err = loadfile(on.dir .. "/" .. file .. ".lua")
        return chunk or "\n\t" .. tostring(err)
    end)
end

local function read(file) return util.readFromFile(file) or "" end
local function write(file, text) util.makePath(BUILDS); util.writeToFile(text, file, true) end

local function isBad(n) return ("\n" .. read(BUILDS .. "/bad")):find("\n" .. n .. "\n", 1, true) ~= nil end
local function markBad(n, why)
    logger.warn("Tindle", n, "doesn't work:", why)
    on.problem = "Version " .. n .. ": " .. tostring(why)
    if not isBad(n) then write(BUILDS .. "/bad", read(BUILDS .. "/bad") .. n .. "\n") end
end

local function newest()
    local best = { dir = HERE .. "/app", n = tonumber(read(HERE .. "/app/build")) or 0, own = true }
    if lfs.attributes(BUILDS, "mode") == "directory" then
        for name in lfs.dir(BUILDS) do
            local n = name:match("^%d+$") and tonumber(name)
            if n and n > best.n and not isBad(n) then best = { dir = BUILDS .. "/" .. name, n = n } end
        end
    end
    return best
end

local function load(b)
    for name in pairs(package.loaded) do
        if name:match("^tindle/") and name ~= "tindle/on" then package.loaded[name] = nil end
    end
    on.dir, on.n, on.own = b.dir, b.n, b.own
    on.app = require("tindle/app")
end

-- Twice in a row KOReader went down before Tindle had settled: that version is to blame.
local function settled() os.remove(BUILDS .. "/trying") end
local function watch(b)
    if b.own then return end
    local n, times = read(BUILDS .. "/trying"):match("^(%d+) (%d+)$")
    times = tonumber(n) == b.n and tonumber(times) or 0
    if times >= 2 then settled(); markBad(b.n, "KOReader stopped twice while it was starting"); return true end
    write(BUILDS .. "/trying", b.n .. " " .. times + 1)
    UIManager:unschedule(settled)
    UIManager:scheduleIn(20, settled)
end

local Shell = WidgetContainer:extend{ name = "tindle", is_doc_only = false }

-- Make this version run here. When it can't, fall back until one can.
function Shell:run(fresh)
    while true do
        local b = fresh and newest() or { dir = on.dir, n = on.n, own = on.own }
        local skip = fresh and watch(b)
        if not skip then
            local ok, err = pcall(function()
                if fresh then load(b) end
                self.it = on.app:new{ ui = self.ui, shell = self }
            end)
            if ok then return true end
            self.it = nil
            if b.own then logger.err("Tindle:", err); on.problem = tostring(err); return false end
            markBad(b.n, err)
            fresh = true
        end
    end
end

-- Open the first page. An error while it is being drawn counts as not being able to start.
function Shell:open()
    local ok, err = pcall(function()
        self.it:showHome()
        UIManager:forceRePaint()
        if self.it:broken() then error(self.it:broken()) end
    end)
    if ok then return end
    pcall(function() self.it:stop() end)
    if on.own then logger.err("Tindle:", err); on.problem = tostring(err); return end
    markBad(on.n, err)
    if self:run(true) then self:open() end
end

function Shell:init()
    if self:run(on.app == nil) and not self.ui.document then
        UIManager:nextTick(function() self:open() end)
    end
    self.ui.menu:registerToMainMenu(self)
end

-- A newer version has arrived: change over on the spot, without restarting KOReader.
function Shell:changeOver()
    if newest().n <= on.n then return false end
    local before = on.n
    self.it:stop()
    if self:run(true) then self:open() end
    self.ui.menu.tab_item_table = nil -- the menu still holds on to the old one
    if on.n > before then self:sweep(before) end
    return on.n > before
end

-- Keep this version and the one before it.
function Shell:sweep(before)
    for name in lfs.dir(BUILDS) do
        local n = tonumber(name:match("^(%d+)"))
        if n and n ~= on.n and n ~= before then ffiutil.purgeDir(BUILDS .. "/" .. name) end
    end
end

function Shell:addToMainMenu(items) if self.it then self.it:addToMainMenu(items) end end

function Shell:handleEvent(event)
    if event.handler == "onSaveSettings" then settled() end
    local fn = self.it and self.it[event.handler]
    if type(fn) ~= "function" then return end
    local ok, result = pcall(fn, self.it, unpack(event.args, 1, event.args.n))
    if ok then return result end
    logger.err("Tindle:", event.handler, result)
    on.problem = event.handler .. ": " .. tostring(result)
end

return Shell
