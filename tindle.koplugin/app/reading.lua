-- Remembers each day you read: which book, and for how long.
local Library = require("tindle/library")
local Store = require("tindle/store")

local Reading = {}

-- Called as a book closes, or as the Kindle falls asleep in the middle of one.
function Reading.finish(ui, seconds)
    local file, day = ui.document.file, Store.today()
    local item = Library.find(file)
    local title = ui.doc_props and ui.doc_props.display_title or file:match("([^/]+)%.%w+$")
    if item then
        local rec = {}
        for k, v in pairs(item.rec) do rec[k] = v end
        local by = ui.doc_props and ui.doc_props.authors
        rec.title, rec.author, rec.on, rec.gone = title, by and by:gsub("\n", ", "), os.time(), nil
        local pages = ui.rolling or ui.paging -- books that flow, and ones with fixed pages
        rec.read = pages and pages:getLastPercent() or rec.read
        Store.put("b", item.id, rec)
    end
    local before = Store.reading[day]
    Store.put("r", day, { title = item and item.shelf == "manga" and item.series or title, label = item and item.label, id = item and item.id,
        seconds = (before and before.seconds or 0) + seconds })
    Store.save()
end

return Reading
