-- The cover of a book as large as the screen: drawn from the book itself, not from the small picture on the
-- shelf, so it's sharp. A book is opened for it, so that only ever happens in a process of its own.
local lfs = require("libs/libkoreader-lfs")
local md5 = require("ffi/sha2").md5
local Art = require("tindle/art")
local Job = require("tindle/job")

local Big = { MOST = 6 }

-- The cover as it is in the file. Whoever asks frees it.
function Big.read(file)
    local doc = require("document/documentregistry"):openDocument(file)
    if not doc then return end
    if doc.loadDocument then doc:loadDocument(false) end
    local bb = doc:getCoverPageImage()
    doc:close()
    return bb
end

-- The last few stay, so looking twice is quick.
local function sweep()
    local dir, all = Art.dir("big"), {}
    for name in lfs.dir(dir) do if name:sub(1, 1) ~= "." then all[#all + 1] = { dir .. name, lfs.attributes(dir .. name, "modification") or 0 } end end
    table.sort(all, function(a, b) return a[2] > b[2] end)
    for i = Big.MOST + 1, #all do os.remove(all[i][1]) end
end

-- The whole cover of `item` on a page of w x h, or of the picture `own` when you gave it one. `done` hears
-- which file it's in, or nothing.
function Big.whole(item, own, w, h, done)
    local from = own or item.file
    local file = Art.dir("big") .. md5(table.concat({ from, lfs.attributes(from, "modification") or 0, w, h }, "|")):sub(1, 16) .. ".png"
    if (lfs.attributes(file, "size") or 0) > 0 then return done(file) end
    Job.run("a cover", function()
        local small = require("tindle/library").coverFile(item.id)
        local bb = own and Art.open(own) or Big.read(item.file) or Art.open(small)
        if not bb then return "" end
        Art.save(Art.settle(Art.fit(bb, w, h)), file)
        return "yes"
    end, function(ok) sweep(); done(ok and file or nil) end)
end

return Big
