-- What this Kindle can say about itself, for its System page and for the website. Read only when
-- asked, never on a timer, and anything that can't be read is left out.
local lfs = require("libs/libkoreader-lfs")

local Facts = {}

local function read(file)
    if not lfs.attributes(file, "mode") then return "" end
    local f = io.open(file, "r")
    if not f then return "" end
    local text = f:read("*a")
    f:close()
    return text or ""
end
local function kb(text, name) local n = tonumber(text:match(name .. ":%s+(%d+)")); return n and n * 1024 end

-- What this version is called. The number it's counted by is only for updates.
function Facts.version()
    local on = require("tindle/on")
    return read(on.dir .. "/version"):match("^[%w%.]+") or tostring(on.n)
end
-- Bytes: all of it, what's free, and what KOReader itself holds.
function Facts.memory()
    local all = read("/proc/meminfo")
    return kb(all, "MemTotal"), kb(all, "MemAvailable") or kb(all, "MemFree"), kb(read("/proc/self/status"), "VmRSS")
end
-- Whole degrees.
function Facts.temp()
    local t = tonumber((read("/sys/class/thermal/thermal_zone0/temp"):gsub("%s", "")))
    return t and t > 1000 and math.floor(t / 1000 + 0.5) or nil
end
-- Bytes free, and bytes in all.
function Facts.disk()
    local util, Library = require("util"), require("tindle/library")
    local ok, d = pcall(util.diskUsage, Library.home())
    if ok and d and d.total and d.total > 0 then return d.available, d.total end
end
function Facts.load() return tonumber(read("/proc/loadavg"):match("^([%d%.]+)")) end
-- Seconds the Kindle has been on.
function Facts.on() return tonumber(read("/proc/uptime"):match("^([%d%.]+)")) end
-- Seconds since KOReader started. The system notes the start in hundredths, 22nd on its line.
function Facts.up()
    local up, after = Facts.on(), read("/proc/self/stat"):match("^.*%)%s+(.*)$")
    if not up or not after then return end
    local i, started = 2, nil
    for word in after:gmatch("%S+") do
        i = i + 1
        if i == 22 then started = tonumber(word) end
    end
    return started and math.max(0, math.floor(up - started / 100))
end

-- Everything the website shows. Each on its own, so one that fails only leaves itself out.
function Facts.device()
    local out = {}
    local function try(name, fn) local ok, v = pcall(fn); if ok then out[name] = v end end
    local function device() return require("device") end
    local function power() return device():getPowerDevice() end
    local ok, now = pcall(function() return require("tindle/power").now() end)
    if not ok then now = {} end
    try("w", function() return device().screen:getWidth() end)
    try("h", function() return device().screen:getHeight() end)
    try("battery", function() return power():getCapacity() end)
    try("charging", function() return power():isCharging() and true or false end)
    -- Days the way you use it, hours of reading, and what an hour awake and a day asleep cost.
    out.days, out.hours, out.up_day, out.per_hour, out.per_day = now.days, now.reading, now.up, now.hour, now.asleep
    try("clock", function() return require("tindle/clock").ahead() end)
    try("since", function() return tonumber(require("tindle/store").file:readSetting("power_since")) end)
    local got, free, size = pcall(Facts.disk)
    if got then out.free, out.size = free, size end
    local read_it, ram, ramfree, own = pcall(Facts.memory)
    if read_it then out.ram, out.ramfree, out.memory = ram, ramfree, own end
    try("temp", Facts.temp)
    try("light", function() local Light = require("tindle/light"); if Light.has() then return Light.get() end end)
    try("warmth", function() local Light = require("tindle/light"); if Light.warms() then return Light.warmth() end end)
    try("night", function() return require("tindle/light").night() and true or false end)
    try("up", Facts.up)
    try("model", function() local m = device().model; return m and tostring(m):sub(1, 40) end)
    try("version", Facts.version)
    try("reader", function() return tostring(require("version"):getShortVersion()):sub(1, 40) end)
    try("lean", function() return require("tindle/lean").count() end)
    try("have", function()
        local have = { books = 0, manga = 0, articles = 0, artifacts = 0 }
        for _, item in ipairs(require("tindle/library").scan().all) do have[item.shelf] = have[item.shelf] + 1 end
        return have
    end)
    return out
end

return Facts
