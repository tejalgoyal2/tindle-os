--[[
Nothing old stays behind. A new version keeps the one before it only until it has shown that it works; after
that the space is yours again. The same goes for landscapes an older version drew, and for a look of the calendar
you no longer use. The copy that came over USB always stays (main.lua goes back to it if all else fails).
]]
local ffiutil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local on = require("tindle/on")
local Art = require("tindle/art")
local Safe = require("tindle/safe")

local Tidy = { AFTER = 600 } -- seconds a version has to run well first

local function each(dir, fn)
    if lfs.attributes(dir, "mode") ~= "directory" then return end
    local names = {}
    for name in lfs.dir(dir) do if name:sub(1, 1) ~= "." then names[#names + 1] = name end end
    for _i, name in ipairs(names) do fn(name, dir .. "/" .. name) end
end

function Tidy.now()
    local Looks = require("tindle/looks")
    each(on.builds, function(name, path)
        local n = tonumber(name:match("^(%d+)"))
        if n and n ~= on.n and lfs.attributes(path, "mode") == "directory" then ffiutil.purgeDir(path) end
    end)
    each(Art.dir("ready"):gsub("/$", ""), function(name, path)
        local n = name:match("^land%-%w+%-%w+%-%w+%-(%d+)%-")
        if n and tonumber(n) ~= on.n then os.remove(path) end
    end)
    each(Looks.dir(""):gsub("/$", ""), function(name, path) if name ~= Looks.now() then ffiutil.purgeDir(path) end end)
end

-- Once, when this version has run for a while and nothing went wrong.
function Tidy.later()
    if on.tidied == on.n then return end
    on.tidied = on.n
    Safe.later(Tidy.AFTER, "tidying up", function()
        if on.problem or on.leaving then on.tidied = nil return end
        Tidy.now()
    end)
end

return Tidy
