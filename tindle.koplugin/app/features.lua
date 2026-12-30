-- Which pages there are and where to find them: in the bottom bar, under More, or nowhere. A page is
-- only loaded when it's opened, so one that's off costs nothing.
local Store = require("tindle/store")
local _ = require("gettext")

local Features = { LIST = {
    { "habits", _("Habits"), "bar" }, { "words", _("Words"), "bar" }, { "puzzles", _("Puzzles"), "bar" },
    { "focus", _("Focus"), "more" }, { "music", _("Music"), "off" }, { "claude", _("Claude"), "off" },
} }
local MOST = 3 -- as many as fit next to Today, Library and More

function Features.where(name)
    local set = Store.settings.features or {}
    for _i, f in ipairs(Features.LIST) do
        if f[1] == name then
            local at = set[name] or name == "puzzles" and set.sudoku or nil -- what it was called when there was only one
            return (at == "bar" or at == "more" or at == "off") and at or f[3]
        end
    end
end
-- The ones in the bar, then the ones under More. Whatever doesn't fit in the bar moves over.
function Features.split()
    local bar, more = {}, {}
    for _i, f in ipairs(Features.LIST) do
        local at = Features.where(f[1])
        if at == "bar" and #bar < MOST then bar[#bar + 1] = f elseif at ~= "off" then more[#more + 1] = f end
    end
    return bar, more
end
function Features.off(name) return Features.where(name) == "off" end
function Features.underMore(name)
    local _bar, more = Features.split()
    for _i, f in ipairs(more) do if f[1] == name then return true end end
    return false
end

return Features
