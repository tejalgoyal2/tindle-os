--[[
How the month, the sky behind every page and the sleeping screen look. Two looks live on the
Kindle. The rest live on the website, and only the one you choose there comes along with a sync.

A look is a table:
  title             its name
  shape(o, roll, k) the lines of the land: far ones, and one per week
  paint(bb, o, weeks, far)  everything that stays the same all day. It's kept on disk
  cell(o, d)        where a day is: its corner, and its middle    day(page, o, d, now, picked)  the day itself
  today(...)        what stands on today               grows   whether trees fit here
  hours             it has a sky, so its picture depends on the hour
  names, lean       where the names of the weekdays go, down the page and across a day
  key(o)            what else its picture depends on   asleep(p, now)  its own sleeping screen
And when it's more than another drawing of the same page:
  view(o)           its own sizes: `first`, `pitch`, and `H`, below which today's list begins
  page(p, o)        draws the days itself              sky(p, o)  draws the name of the month itself
  step(p, by)       what the arrows do                 whole   a tap on a day changes more than the list
]]
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local on = require("tindle/on")
local Safe = require("tindle/safe")
local Store = require("tindle/store")
local _ = require("gettext")

local Looks = { OWN = { { _("Valley"), "valley" }, { _("Notebook"), "notebook" } } }
local known = {}

function Looks.dir(name) return DataStorage:getDataDir() .. "/tindle/looks/" .. name end
function Looks.now() return (Store.settings.calendar or {}).look or "valley" end
function Looks.isOwn(name) return name == "valley" or name == "notebook" end

local function fetch(name)
    if Looks.isOwn(name) then return require("tindle/" .. name) end
    if on.looks then return on.looks(name) end
    local file = Looks.dir(name) .. "/look.lua"
    if not name:match("^%w+$") or not lfs.attributes(file, "mode") then return end
    local look = Safe.call("the look " .. name, function() return assert(loadfile(file))() end)
    if type(look) == "table" and look.shape and look.paint then return look end -- one from before 2.3 can't be drawn any more
end

-- The look you asked for. Until it has arrived, or if it doesn't work, the valley.
function Looks.get(name)
    name = name or Looks.now()
    if not known[name] then
        local look = fetch(name)
        if look then look.name = name elseif name == "valley" then error("the valley is gone") end
        known[name] = look or Looks.get("valley")
    end
    return known[name]
end
function Looks.missing() local name = Looks.now(); return not Looks.isOwn(name) and not on.looks and not lfs.attributes(Looks.dir(name) .. "/look.lua", "mode") end
function Looks.forget() known = {} end
-- It turned out not to work: use the valley until something new arrives.
function Looks.drop(name, err)
    if name == "valley" then error(err, 0) end
    Safe.oops("the look " .. name, err)
    known[name] = Looks.get("valley")
end

-- What there is to pick from here: our own two, and the one that came from the website.
function Looks.list()
    local out, now = { unpack(Looks.OWN) }, Looks.now()
    require("util").makePath(Looks.dir(""))
    for name in lfs.dir(Looks.dir("")) do
        if name:match("^%w+$") and lfs.attributes(Looks.dir(name) .. "/look.lua", "mode") then out[#out + 1] = { Looks.get(name).title or name, name } end
    end
    local there
    for _i, l in ipairs(out) do there = there or l[2] == now end
    if not there then out[#out + 1] = { _("Coming with the next sync"), now } end
    return out
end

return Looks
