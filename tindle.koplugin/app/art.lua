-- Pictures: loading, cropping, and settling them into the 16 greys the screen can show.
-- Working one out is slow here, so each finished picture is kept on disk, ready to show.
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local RenderImage = require("ui/renderimage")
local ffi = require("ffi")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

local floor, max, min = math.floor, math.max, math.min
local Art = {}

function Art.dir(name)
    local dir = DataStorage:getDataDir() .. "/tindle/" .. name
    if not Art["made_" .. name] then util.makePath(dir); Art["made_" .. name] = true end
    return dir .. "/"
end

local function grey(bb)
    if bb:getType() == Blitbuffer.TYPE_BB8 then return bb end
    local g = Blitbuffer.new(bb:getWidth(), bb:getHeight(), Blitbuffer.TYPE_BB8)
    g:blitFrom(bb, 0, 0, 0, 0, bb:getWidth(), bb:getHeight())
    bb:free()
    return g
end

-- Round to 16 greys and hand each pixel's error to its neighbours, or skies turn into bands.
function Art.settle(bb)
    local w, h = bb:getWidth(), bb:getHeight()
    local now, below = ffi.new("float[?]", w + 2), ffi.new("float[?]", w + 2)
    for y = 0, h - 1 do
        local p = bb:getPixelP(0, y)
        for x = 0, w - 1 do
            local v = p[x].a + now[x + 1]
            local q = max(0, min(15, floor(v / 17 + 0.5)))
            local e = v - q * 17
            p[x].a = q * 17
            now[x + 2] = now[x + 2] + e * 0.4375
            below[x] = below[x] + e * 0.1875
            below[x + 1] = below[x + 1] + e * 0.3125
            below[x + 2] = below[x + 2] + e * 0.0625
        end
        now, below = below, now
        ffi.fill(below, ffi.sizeof(below))
    end
    return bb
end

-- Fill w x h with the picture, cutting what doesn't fit. `high` 0 keeps the top, 1 the bottom.
function Art.fill(bb, w, h, high)
    local iw, ih = bb:getWidth(), bb:getHeight()
    local k = max(w / iw, h / ih)
    local sw, sh = max(w, floor(iw * k + 0.5)), max(h, floor(ih * k + 0.5))
    local big = grey(RenderImage:scaleBlitBuffer(bb, sw, sh, true))
    if sw == w and sh == h then return big end
    local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    out:blitFrom(big, 0, 0, floor((sw - w) / 2), floor((sh - h) * (high or 0.5)), w, h)
    big:free()
    return out
end

-- The whole picture on a page of w x h, pale where it doesn't reach.
function Art.fit(bb, w, h)
    local iw, ih = bb:getWidth(), bb:getHeight()
    local k = min(w / iw, h / ih)
    local sw, sh = min(w, max(1, floor(iw * k + 0.5))), min(h, max(1, floor(ih * k + 0.5)))
    local all = grey(RenderImage:scaleBlitBuffer(bb, sw, sh, true))
    if sw == w and sh == h then return all end
    local out = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    out:fill(Blitbuffer.Color8(0xDD))
    out:blitFrom(all, floor((w - sw) / 2), floor((h - sh) / 2), 0, 0, sw, sh)
    all:free()
    return out
end

-- How much of a page is soft grey, from 0 to 1. A painted cover is full of it. A page of ink has next to
-- none: what looks grey there is made of dots, and dots are never like their neighbours.
function Art.soft(bb)
    local w, h, own = bb:getWidth(), bb:getHeight(), nil
    if w < 700 or h < 700 then return 0 end -- too small to tell
    if bb:getType() ~= Blitbuffer.TYPE_BB8 then
        own = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
        own:blitFrom(bb, 0, 0, 0, 0, w, h)
    end
    local from, soft, all, abs = own or bb, 0, 0, math.abs
    for y = 2, h - 3, 3 do
        local up, row, low = from:getPixelP(0, y - 1), from:getPixelP(0, y), from:getPixelP(0, y + 1)
        for x = 2, w - 3, 3 do
            local v = row[x].a
            all = all + 1
            if v > 40 and v < 215 and abs(v - row[x - 1].a) <= 34 and abs(v - row[x + 1].a) <= 34 and abs(v - up[x].a) <= 34 and abs(v - low[x].a) <= 34 then soft = soft + 1 end
        end
    end
    if own then own:free() end
    return soft / all
end

function Art.open(file)
    if not file or lfs.attributes(file, "mode") ~= "file" then return end
    local ok, bb = pcall(RenderImage.renderImageFile, RenderImage, file, false)
    return ok and bb and grey(bb) or nil
end

function Art.save(bb, file)
    bb:writePNG(file .. ".tmp")
    os.rename(file .. ".tmp", file)
end

-- A finished picture as bare bytes: nothing to decode, scale or settle a second time.
local function recall(file, w, h)
    local f = lfs.attributes(file, "size") == w * h and io.open(file, "rb")
    if not f then return end
    local bytes = f:read("*a")
    f:close()
    local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8)
    local from = ffi.cast("const uint8_t *", bytes)
    for y = 0, h - 1 do ffi.copy(bb:getPixelP(0, y), from + y * w, w) end
    return bb
end
local function remember(bb, file)
    local w, rows = bb:getWidth(), {}
    for y = 0, bb:getHeight() - 1 do rows[y + 1] = ffi.string(ffi.cast("const char *", bb:getPixelP(0, y)), w) end
    util.writeToFile(table.concat(rows), file)
end

-- A picture that's finished already, exactly as it is.
function Art.show(on, file)
    local bb = Art.open(file)
    if not bb then return false end
    on:blitFrom(bb, 0, 0, 0, 0, math.min(on:getWidth(), bb:getWidth()), math.min(on:getHeight(), bb:getHeight()))
    bb:free()
    return true
end

local function finished(file, w, h) return Art.dir("ready") .. file:match("[^/]+$") .. "-" .. floor(w) .. "x" .. floor(h) end
-- Is it there at this size already, so painting it takes no time?
function Art.has(file, w, h)
    local at = lfs.attributes(file, "modification")
    return at ~= nil and (lfs.attributes(finished(file, w, h), "modification") or 0) >= at
end
-- Paint a picture into w x h at x, y. Says whether there was one.
function Art.paint(on, file, x, y, w, h, high)
    x, y, w, h = floor(x), floor(y), floor(w), floor(h)
    local at = file and lfs.attributes(file, "modification")
    if not at then return false end
    local ready = finished(file, w, h)
    local bb = (lfs.attributes(ready, "modification") or 0) >= at and recall(ready, w, h)
    if not bb then
        local whole = Art.open(file)
        if not whole then return false end
        bb = Art.settle(Art.fill(whole, w, h, high))
        remember(bb, ready)
    end
    on:blitFrom(bb, x, y, 0, 0, w, h)
    bb:free()
    return true
end

return Art
