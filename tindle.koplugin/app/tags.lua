-- Your own names for groups of books. Each tag is one record with everything that wears it: a book by
-- its id, a manga or a folder by "=" and its name.
local Store = require("tindle/store")

local Tags = {}
local HEAD = "tag:"

function Tags.key(thing) return thing.items and "=" .. thing.name or thing.id end
function Tags.all()
    local out = {}
    for key, tag in pairs(Store.settings) do
        if key:sub(1, #HEAD) == HEAD and type(tag) == "table" and not tag.gone then out[#out + 1] = key:sub(#HEAD + 1) end
    end
    table.sort(out, function(a, b) return a:lower() == b:lower() and a < b or a:lower() < b:lower() end)
    return out
end
local function ids(name)
    local tag = Store.settings[HEAD .. name]
    return tag and not tag.gone and type(tag.ids) == "table" and tag.ids or {}
end
function Tags.has(name, key)
    for _i, id in ipairs(ids(name)) do if id == key then return true end end
    return false
end
-- Everything with this tag, for asking about many books at once.
function Tags.set(name)
    local out = {}
    for _i, id in ipairs(ids(name)) do out[id] = true end
    return out
end
function Tags.flip(name, key)
    local list, had = {}, false
    for _i, id in ipairs(ids(name)) do if id == key then had = true else list[#list + 1] = id end end
    if not had then list[#list + 1] = key end
    Store.put("s", HEAD .. name, { ids = list })
    Store.save()
end
-- A name both sides can keep: short, on one line, without the signs records use themselves.
function Tags.clean(text)
    local name = text:gsub("[|:%c]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if #name > 24 then
        name = name:sub(1, 25):gsub("[\128-\191]*$", ""):gsub("[\192-\255]$", "")
        if #name > 24 then name = name:sub(1, 24) end
    end
    return name
end

return Tags
