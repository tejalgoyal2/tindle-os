--[[
How a page of a manga gets onto the screen. KOReader draws it, and darker if you ask. This adds two things:
  - a page made for this screen, or nearly, is shown dot for dot. Stretching it by half a percent is what
    makes small letters soft.
  - thin lines and small letters, which come out grey, get their black back and the paper between them its
    white. That happens once per page, while KOReader is getting it ready, and the result is what's kept.
]]
local Blitbuffer = require("ffi/blitbuffer")
local ffi = require("ffi")
local Safe = require("tindle/safe")
local Store = require("tindle/store")

local Picture = { WAYS = 2 } -- 0 as it was drawn, 1 crisp, 2 bold

-- KOReader takes a picture for 72 or 96 dots per inch, so its own size is a zoom of 1 or 4/3.
function Picture.snap(zoom)
    for _i, own in ipairs{ 1, 4 / 3 } do
        if zoom >= own * 0.9999 and zoom <= own * 1.02 then return own end
    end
    return zoom
end

-- What this series looks like: its own choice, else the last one made for any.
function Picture.choice(series)
    local way, all = Store.settings["way:" .. (series or "")] or {}, Store.settings.manga or {}
    local crisp = tonumber(way.crisp) or tonumber(all.crisp) or 1
    return tonumber(way.ink) or tonumber(all.ink), math.max(0, math.min(Picture.WAYS, math.floor(crisp)))
end

-- A step this big between neighbours is a line. Smaller ones are the dots that greys are made of.
local LINE = 90
function Picture.sharpen(bb, how)
    local w, h = bb:getWidth(), bb:getHeight()
    if how < 1 or w < 3 or h < 3 or bb:getType() ~= Blitbuffer.TYPE_BB8 then return end
    local min, much, bold = math.min, how > 1 and 0.3 or 0.2, how > 1
    local function line(y) return ffi.cast("uint8_t *", bb:getPixelP(0, y)) end
    local above, here = ffi.new("uint8_t[?]", w), ffi.new("uint8_t[?]", w) -- as they were before this
    ffi.copy(above, line(0), w)
    for y = 1, h - 2 do
        local row, below = line(y), line(y + 1)
        ffi.copy(here, row, w)
        for x = 1, w - 2 do
            local v, l, r, u, d = here[x], here[x - 1], here[x + 1], above[x], below[x]
            local off = 4 * v - l - r - u - d
            local new = v
            if off > LINE or off < -LINE then new = v + off * much end
            if bold and v > 40 then
                local dark = min(l, r, u, d)
                if dark < 60 then new = new - (v - dark) * 0.55 end
            end
            if new ~= v then row[x] = new < 0 and 0 or new > 255 and 255 or math.floor(new) end
        end
        above, here = here, above
    end
end

-- Stand between KOReader and what it draws of `doc`. A page passes here once; kept pages, on disk too,
-- go by a name of their own and come back the way they were left.
function Picture.put(doc, how)
    if not doc.renderPage or not doc.getFullPageHash then return false end
    if doc.tindle_crisp then doc.tindle_crisp = how return true end
    local draw, name = doc.renderPage, doc.getFullPageHash
    doc.tindle_crisp = how
    doc.getFullPageHash = function(this, ...) return name(this, ...) .. "|t" .. this.tindle_crisp end
    doc.renderPage = function(this, page, rect, zoom, rotation, gamma, saturation, hinting)
        if rect and rect.scaled_rect then return draw(this, page, rect, zoom, rotation, gamma, saturation, hinting) end
        local kept = Safe.call("a kept page", Picture.kept, this, page, rect, zoom, rotation, gamma, saturation)
        if kept then return kept end
        local tile = draw(this, page, rect, zoom, rotation, gamma, saturation, hinting)
        if tile and tile.bb and not tile.tindle then
            tile.tindle = true
            Safe.call("a crisp page", Picture.sharpen, tile.bb, this.tindle_crisp)
        end
        return tile
    end
    return true
end
function Picture.kept(doc, page, rect, zoom, rotation, gamma, saturation)
    local all, Tile = require("document/doccache"), require("document/tilecacheitem")
    local hash = doc:getFullPageHash(page, zoom, rotation, gamma, saturation)
    return all:check(hash, Tile) or rect and all:check(hash .. "|" .. tostring(rect)) or nil, hash
end

-- The same page for a chapter that isn't open yet. Gives its name in KOReader's store as well.
function Picture.draw(doc, page, zoom, gamma, saturation)
    local tile, hash = Picture.kept(doc, page, nil, zoom, 0, gamma, saturation)
    if not tile then
        tile = require("document/document").renderPage(doc, page, nil, zoom, 0, gamma, saturation)
        if tile and tile.bb then Picture.sharpen(tile.bb, doc.tindle_crisp or 0) end
    end
    return tile, hash
end

return Picture
