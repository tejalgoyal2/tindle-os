--[[
The library is a bookcase. What you're reading stands face out at the top. Everything else has
its spine to you, so a whole library fits on a page or two; a manga or a folder of books is one
box, however long. Tap anything to take it down and look at it.
]]
local Blitbuffer = require("ffi/blitbuffer")
local ffi = require("ffi")
local md5 = require("ffi/sha2").md5
local Library = require("tindle/library")
local Page = require("tindle/page")
local Scene = require("tindle/scene")
local Store = require("tindle/store")
local Sync = require("tindle/sync")
local Tags = require("tindle/tags")
local _ = require("gettext")
local px = Page.px

local Shelves = Page:extend{ place = "shelves", group = nil, from = 1 }
local TOP, PLANK = px(206), px(22)

local function short(t) return (t:match("^(.-):%s") or t):gsub("%s*%(.-%)%s*$", "") end

-- Hand it a title, get the same looks every time.
local function looks(name)
    local h = md5(name)
    local function n(i) return tonumber(h:sub(i, i + 1), 16) end
    local tones = { 0x22, 0x33, 0x55, 0x66, 0x88, 0xAA, 0xCC, 0xEE, 0xFF }
    return { tone = tones[n(1) % #tones + 1], tall = n(3) % 40, trim = n(5) % 6, seed = n(7) + 1 }
end

-- The tag you last chose stays chosen until you choose another, or until it's gone.
local wearing

-- Lay everything out on planks once; drawing just follows the list.
function Shelves:setup()
    self.manga_at = (Store.settings.manga or {}).at
    self.deep = self.group ~= nil
    self.start = not self.group and "shelves" or nil
    self.lib = Library.scan()
    self:sort()
end
-- A sync brought something or took something away.
function Shelves:reload()
    local name = self.group and self.group.name
    Library.forget()
    if name then
        local found
        local lib = Library.scan()
        for _i, list in ipairs{ lib.books, lib.articles, lib.artifacts } do for _j, s in ipairs(list) do if s.items and s.name == name then found = s end end end
        if not found then return self.app:go("shelves") end
        self.group = found
    end
    self:setup()
end
function Shelves:sort()
    self.planks = {}
    self.tags = self.group and {} or Tags.all()
    self.rise = px(#self.tags > 0 and 300 or 322) -- three shelves fit, also with your tags above them
    local chosen
    for _i, t in ipairs(self.tags) do if t == wearing then chosen = Tags.set(t) end end
    self.wearing = chosen and wearing or nil
    local function wanted(b)
        if not chosen or chosen[Tags.key(b)] then return true end
        for _i, it in ipairs(b.items or {}) do if chosen[it.id] then return true end end
        return false
    end
    local W, M = self.W, self.M
    local plank, room
    local function begin(high, label) plank = { high = high, label = label, things = {} }; room = W - 2 * M; self.planks[#self.planks + 1] = plank end
    local function put(t, high, label)
        if not plank or plank.high ~= high or t.w > room then begin(high, label) end
        t.x = W - M - room
        room = room - t.w - (t.gap or px(5))
        plank.things[#plank.things + 1] = t
        plank.room = room
    end
    local function spine(b)
        put({ kind = "spine", item = b, name = short(b.rec.title or b.name), w = px(60 + math.min(36, (b.size or 0) / 90000) + math.max(0, math.min(14, #short(b.rec.title or b.name) - 20))) }, self.rise, nil)
    end
    local style = Library.mangaStyle()
    local function box(s)
        if s.items[1].shelf ~= "manga" or style == "box" then
            put({ kind = "box", set = s, name = s.name, w = px(118 + math.min(60, #s.items / 2)), gap = px(12) }, self.rise, nil)
        elseif style == "cover" then
            local behind = math.min(3, #s.items - 1)
            put({ kind = "stack", set = s, name = s.name, behind = behind, w = px(195 + behind * 8), gap = px(22) }, self.rise, nil)
        else
            local n = math.min(7, #s.items)
            put({ kind = "run", set = s, name = s.name, n = n, w = px(70 + (n - 1) * 36 + (#s.items > n and 66 or 0)), gap = px(22) }, self.rise, nil)
        end
    end
    local function open(label) plank = nil; self.next_label = label end
    local function each(list, label)
        if #list == 0 then return end
        open(label)
        local at = #self.planks + 1
        for _i, b in ipairs(list) do if b.items then box(b) else spine(b) end end
        if self.planks[at] then self.planks[at].label = label end
    end

    if self.group then
        for _i, b in ipairs(self.group.items) do put({ kind = "front", item = b, name = short(b.rec.title or b.name), w = px(236), gap = px(66) }, px(354)) end
        return
    end
    local now, new, done, manga = {}, {}, {}, {}
    for _i, s in ipairs{ "books", "articles", "artifacts" } do
        for _j, b in ipairs(self.lib[s]) do
            local read = b.rec and b.rec.read or 0
            if not wanted(b) then -- not this time
            elseif b.items then new[#new + 1] = b
            elseif s ~= "books" then -- they get a pile of their own
            elseif read > 0.97 then done[#done + 1] = b
            elseif read > 0 and not Library.isLater(b) then now[#now + 1] = b
            else new[#new + 1] = b end
        end
    end
    for _i, s in ipairs(self.lib.manga) do if wanted(s) then manga[#manga + 1] = s end end -- on their own shelf and nowhere else
    table.sort(now, function(a, b) return (a.at or 0) > (b.at or 0) end)
    -- The books in your hands, four at a time face out, with an arrow to the others.
    if (self.nowfrom or 0) >= #now then self.nowfrom = 0 end
    local begun = self.nowfrom or 0
    for i, b in ipairs(now) do
        if i > begun and i <= begun + 4 then put({ kind = "front", item = b, name = short(b.rec.title or b.name), w = px(236), gap = px(66) }, self.rise + px(#self.tags > 0 and 22 or 32), _("Reading now")) end
    end
    if self.planks[1] then
        self.planks[1].label = _("Reading now")
        self.planks[1].fore, self.planks[1].aft = begun > 0 and begun - 4 or nil, begun + 4 < #now and begun + 4 or nil
    end
    each(manga, _("Manga"))
    each(new, #now > 0 and _("To read") or _("Books"))
    for _i, pile in ipairs{ { "articles", _("Articles") }, { "artifacts", _("Artifacts") } } do
        local papers = {}
        for _j, b in ipairs(self.lib[pile[1]]) do if not b.items and wanted(b) then papers[#papers + 1] = b end end
        if #papers > 0 then
            open()
            local at = #self.planks + 1
            for _j, b in ipairs(papers) do put({ kind = "paper", item = b, name = short(b.rec.title or b.name), w = px(190), gap = px(14) }, self.rise) end
            self.planks[at].label = pile[2]
        end
    end
    each(done, _("Finished"))
end

-- Words up the back of a book: written flat, then turned on their side. Long titles take two
-- lines when the book is thick enough, and shrink a little before they're cut.
function Shelves:upright(text, x, y, w, h, size, tone, back)
    local TextWidget = require("ui/widget/textwidget")
    local function long(str, sz) local t = TextWidget:new{ text = str, face = Page.face("display", sz), padding = 0 }; local n = t:getSize().w; t:free(); return n end
    local lines = { text }
    while size > 20 and long(text, size) > h do
        local a, b
        if w > px(size) * 2.3 then -- room for two: break where the halves come out most even
            local best
            for at in text:gmatch("()%s") do
                local l, r = text:sub(1, at - 1), text:sub(at + 1)
                local worst = math.max(long(l, size), long(r, size))
                if not best or worst < best then best, a, b = worst, l, r end
            end
            if best and best <= h then lines = { a, b } break end
        end
        size = size - 2
    end
    local high = px(size) * 1.12
    for i, str in ipairs(lines) do
        local t = TextWidget:new{ text = str, face = Page.face("display", size), padding = 0, max_width = math.floor(h), fgcolor = Blitbuffer.COLOR_WHITE }
        local tw, th = t:getSize().w, t:getSize().h
        local flat = Blitbuffer.new(math.max(1, tw), math.max(1, th), Blitbuffer.TYPE_BB8)
        t:paintTo(flat, 0, 0)
        t:free()
        -- The first line is on the right once it's turned.
        local left, top = math.floor(x + w / 2 + ((#lines + 1) / 2 - i) * high - th / 2), math.floor(y + (h - tw) / 2)
        for fx = 0, tw - 1 do
            local line = top + fx
            if line >= 0 and line < self.H then
                local out = ffi.cast("uint8_t *", self.bb:getPixelP(0, line))
                for fy = 0, th - 1 do
                    local a, to = flat:getPixelP(fx, fy)[0].a, left + th - 1 - fy
                    if a > 0 and to >= 0 and to < self.W then out[to] = math.floor((back + (tone - back) * a / 255) / 17 + 0.5) * 17 end
                end
            end
        end
        flat:free()
    end
end

local function outline(self, x, y, w, h, seed, tone)
    Scene.stroke(self.bb, { { x, y + h }, { x + px(1), y }, { x + w, y + px(1) }, { x + w - px(1), y + h } }, px(4), tone or 0x22, seed, px(1.4))
end

function Shelves:spine(t, floor)
    local l = looks(t.name)
    local h = px(264 + l.tall)
    local x, y, w = t.x, floor - h, t.w
    local dark = l.tone < 0x99
    self:rect(x, y, w, h, Blitbuffer.Color8(l.tone), 5)
    local line = dark and 0xDD or 0x44
    if l.trim == 1 or l.trim == 4 then for _i, at in ipairs{ 0.07, 0.11, 0.87, 0.91 } do self:rect(x + px(4), y + h * at, w - px(8), px(3), Blitbuffer.Color8(line)) end
    elseif l.trim == 2 then for i = 0, 3 do self:rect(x + w / 2 - px(4), y + h * 0.86 + i * px(9) - px(2), px(8), px(5), Blitbuffer.Color8(line), 3) end
    elseif l.trim == 3 then self:rect(x + px(6), y + px(12), w - px(12), px(18), Blitbuffer.Color8(line), 4)
    elseif l.trim == 5 then Scene.stroke(self.bb, { { x + px(8), y + h - px(34) }, { x + w / 2, y + h - px(20) }, { x + w - px(8), y + h - px(34) } }, px(3), line, l.seed, px(1)) end
    outline(self, x, y, w, h, l.seed)
    self:upright(t.name, x + px(4), y + h * 0.13, w - px(8), h * 0.73, 30, dark and 255 or 0x11, l.tone)
    local read = t.item.rec.read or 0
    if read > 0.97 then Scene.stand(self.bb, "i-check", x + w / 2, y - px(4), px(30), 0x55, 255) end
end

function Shelves:box(t, floor)
    local l, s = looks(t.name), t.set
    local h, x, w = px(292), t.x, t.w
    local y = floor - h
    self:rect(x, y, w, h, Blitbuffer.Color8(0xDD), 5)
    -- The volumes inside, seen from behind.
    local n = math.min(#s.items, math.floor((w - px(16)) / px(13)))
    for i = 1, n do
        local vx = x + px(8) + (i - 1) * (w - px(16)) / n
        self:rect(vx, y + px(10), (w - px(16)) / n - px(3), px(50), Blitbuffer.Color8(i <= s.done / #s.items * n and 0x55 or (i + l.seed) % 3 == 0 and 0xBB or 255), 2)
    end
    self:rect(x + px(4), y + px(48), w - px(8), h - px(52), Blitbuffer.Color8(l.tone < 0x99 and 0x44 or 0xEE), 3)
    outline(self, x, y, w, h, l.seed)
    local dark = l.tone < 0x99
    self:upright(t.name, x, y + px(56), w, h - px(104), 36, dark and 255 or 0x11, dark and 0x44 or 0xEE)
    self:text(tostring(#s.items), x + w / 2, floor - px(14), 28, { bold = true, align = "center", color = dark and self.WHITE })
end

-- A series face out: its front, with the edges of the volumes behind it.
function Shelves:stack(t, floor)
    local s, w, h = t.set, px(195), px(292)
    local x, y = t.x, floor - h
    for i = t.behind, 1, -1 do
        local ex, ey = x + i * px(8), y + i * px(6)
        self:rect(ex, ey, w, floor - ey, i % 2 == 1 and self.MIST or self.WHITE)
        outline(self, ex, ey, w, floor - ey, looks(t.name).seed + i, 0x55)
    end
    self:cover(Library.front(s), t.name, x, y, w, h, true)
    outline(self, x, y, w, h, looks(t.name).seed)
    if s.done >= #s.items then Scene.stand(self.bb, "d-star", x + w - px(14), y + px(44), px(70), 0x33, 255) end
end

-- A series as a run of volumes: its name up the first, a number on each, and how many more.
function Shelves:run(t, floor)
    local s, l = t.set, looks(t.name)
    local h, x = px(264 + l.tall), t.x
    local y = floor - h
    for i = 1, t.n do
        local it, w = s.items[i], px(i == 1 and 70 or 34)
        local read = (it.rec.read or 0) > 0.97
        local tone = i == 1 and l.tone or read and 0xBB or i % 2 == 0 and 0xEE or 0xFF
        local dark = tone < 0x99
        self:rect(x, y, w, h, Blitbuffer.Color8(tone), 5)
        outline(self, x, y, w, h, l.seed + i)
        if i == 1 then
            self:upright(t.name, x + px(4), y + px(14), w - px(8), h - px(70), 32, dark and 255 or 0x11, tone)
            self:rect(x + px(10), y + h - px(48), w - px(20), px(3), Blitbuffer.Color8(dark and 0xDD or 0x44))
        end
        local label = it.label or tostring(i)
        self:text(label, x + w / 2, floor - px(14), #label > 3 and 17 or 24, { bold = true, align = "center", width = w - px(4), color = dark and self.WHITE })
        x = x + w + px(2)
    end
    if #s.items > t.n then self:text("+" .. (#s.items - t.n), x + px(32), floor - px(14), 28, { align = "center", color = self.GREY, width = px(62) }) end
end

function Shelves:front(t, floor)
    local w, h = px(200), px(300)
    self:cover(t.item.id, t.name, t.x, floor - h, w, h, true)
    outline(self, t.x, floor - h, w, h, looks(t.name).seed)
    local read = t.item.rec.read or 0
    if read > 0.97 then Scene.stand(self.bb, "d-star", t.x + w - px(14), floor - h + px(44), px(70), 0x33, 255)
    elseif read > 0 then -- a bookmark hanging out, as far down as you've read
        local bx, len = t.x + w - px(48), px(40) + (h - px(70)) * math.min(1, read)
        self:rect(bx, floor - h - px(8), px(26), len, self.WHITE, 3)
        self:rect(bx + px(3), floor - h - px(8), px(20), len - px(3), self.GREY, 3)
    end
end

function Shelves:paper(t, floor)
    local w, h, l = t.w, px(230), looks(t.name)
    local y = floor - h
    self:rect(t.x, y, w, h, self.WHITE)
    outline(self, t.x, y, w, h, l.seed, 0x44)
    self:para(t.name, t.x + px(14), y + px(16), w - px(28), 26, { face = "display", height = px(104), line = 0.15 })
    if t.item.shelf == "artifacts" then -- a page with tabs to tap
        local left, right, top, low, tab = t.x + px(18), t.x + w - px(18), y + px(150), y + h - px(18), px(44)
        outline(self, left, top, right - left, low - top, l.seed + 1, 0xAA)
        for i = 0, 2 do outline(self, left + i * (tab + px(6)), top - px(20), tab, px(20), l.seed + 2 + i, 0xAA) end
        self:rect(left + px(4), top - px(15), tab - px(8), px(14), Blitbuffer.Color8(0xAA))
        return
    end
    for i = 0, 2 do Scene.stroke(self.bb, { { t.x + px(16), y + px(138) + i * px(18) }, { t.x + w - px(i == 2 and 80 or 18), y + px(137) + i * px(18) } }, px(3), 0xAA, l.seed + i, px(1.2)) end
end

function Shelves:compose()
    if self.manga_at ~= (Store.settings.manga or {}).at then self:setup() end -- chosen anew on the website
    local top = TOP + (self.group and px(44) or 0)
    local W, M = self.W, self.M
    local land = self:header(self.group and self.group.name or _("Library"), "shelves", 71, top, self.group and _("Library") or nil, { low = 96, pitch = 44, tall = 0.42 })
    if not self.group then self:plant(land, "cabin", 0.62, 56) end
    -- How much room it all takes, beside the name; a tap shows what takes the most.
    if not self.group and #self.lib.all > 0 then
        local at = M + self:text(_("Library"), 0, 0, 88, { face = "display", measure = true }) + px(26)
        local w = self:text(Library.big(Library.weight({ items = self.lib.all })), at, px(122), 32, { color = self.SKY })
        self:hit(at - px(20), px(70), w + px(40), px(80), "storage")
    end
    if #self.planks == 0 then
        self:icon("d-box", W / 2, px(560), 260, 0x55)
        if self.wearing then
            self:tagline(top + px(14))
            self:text(_("Nothing has this tag any more."), W / 2, px(760), 42, { align = "center", color = self.GREY })
            return
        end
        self:para(Sync.paired() and _("An empty bookcase. Send files from your website, refresh, and they'll be standing here.") or _("An empty bookcase. Connect your website from More, then send files from it."), M + px(80), px(740), W - 2 * M - px(160), 42, { align = "center", color = self.GREY })
        return
    end
    if self.from > #self.planks then self.from = 1 end
    local under = top + px(14)
    if #self.tags > 0 then under = under + self:tagline(under) end
    local y, bottom, last, missing = under, self.H - Page.NAV - px(6), #self.planks, {}
    local doodles = { "d-plant", "d-cat", "d-lamp", "d-globe", "d-mug", "d-clock" }
    for i = self.from, #self.planks do
        local p = self.planks[i]
        local head = p.label and px(46) or 0
        local need = head + p.high + PLANK
        if y + need > bottom - (i < #self.planks and px(56) or 0) and i > self.from then last = i - 1 break end
        if p.label then self:text(p.label, M, y + px(36), 32, { color = self.GREY }) end
        local floor = y + head + p.high
        for _i, t in ipairs(p.things) do
            self[t.kind](self, t, floor)
            self:hit(t.x - px(3), floor - p.high, t.w + (t.gap or px(5)), p.high + PLANK, "take", t)
            if t.kind == "front" or t.kind == "stack" then
                if t.set then
                    local _id, chosen, opener = Library.front(t.set)
                    missing[#missing + 1] = opener
                    missing[#missing + 1] = self.lib.by[chosen or ""] -- nothing when it's a picture you gave
                else missing[#missing + 1] = t.item end
            end
        end
        if p.fore then self:icon("i-left", px(24), floor - p.high / 2, 46, 0x33); self:hit(0, floor - p.high, px(50), p.high, "along", p.fore) end
        if p.aft then self:icon("i-right", W - px(28), floor - p.high / 2, 46, 0x33); self:hit(W - px(90), floor - p.high, px(90), p.high, "along", p.aft) end
        -- What's left of the shelf belongs to whoever lives here.
        local room, x, n = (p.room or 0), W - M, 0
        while room > px(150) and #p.things > 0 and n < 2 do
            local d, size = doodles[((i * 2 + n) * 5 + 1) % #doodles + 1], math.min(px(150), p.high - px(60))
            local dw = Scene.rest(self.bb, d, x - px(76), floor + px(3), size, 0x44, 255)
            x, room, n = x - dw - px(60), room - dw - px(120), n + 1
        end
        -- The plank, drawn by hand.
        self:rect(0, floor, W, PLANK, self.MIST)
        Scene.stroke(self.bb, { { -5, floor + px(2) }, { W * 0.35, floor + px(1) }, { W * 0.7, floor + px(3) }, { W + 5, floor + px(1) } }, px(4), 0x33, i, px(1.2))
        Scene.stroke(self.bb, { { -5, floor + PLANK }, { W * 0.5, floor + PLANK + px(1) }, { W + 5, floor + PLANK - px(1) } }, px(4), 0x33, i + 9, px(1.2))
        Scene.stroke(self.bb, { { W * (0.15 + i % 3 * 0.2), floor + PLANK * 0.55 }, { W * (0.32 + i % 3 * 0.2), floor + PLANK * 0.5 } }, px(2), 0xAA, i + 3, px(1))
        y = y + need + px(#self.tags > 0 and 6 or 14)
        last = i
    end
    if last < #self.planks or self.from > 1 then
        local more = last < #self.planks
        self:text(more and _("More shelves") or _("Back to the first shelf"), W / 2, bottom - px(8), 34, { align = "center", color = self.GREY })
        self:hit(W / 4, bottom - px(56), W / 2, px(62), "turn", more and last + 1 or 1)
        if self.from > 1 then self:icon("i-left", W / 4 - px(40), bottom - px(20), 40, 0x44); self:hit(W / 4 - px(140), bottom - px(60), px(140), px(66), "earlier") end
        if more then self:icon("i-right", W * 0.75 + px(40), bottom - px(20), 40, 0x44); self:hit(W * 0.75, bottom - px(60), px(140), px(66), "turn", last + 1) end
        self.forth, self.pages = more and last + 1 or nil, self.pages or {}
    else self.forth = nil end
    self.app:fill(missing)
end

-- Your tags in one line, the chosen one filled. What doesn't fit is a step to the right.
function Shelves:tagline(y)
    local list, x, edge = { { _("All"), "" } }, self.M, self.W - self.M - px(90)
    for i = (self.tagfrom or 0) + 1, #self.tags do list[#list + 1] = { self.tags[i], self.tags[i] } end
    local fits = 0
    for i, t in ipairs(list) do
        local w = self:text(t[1], 0, 0, 34, { measure = true }) + px(48)
        if x + w > edge and i > 2 then break end
        fits = i
        local here = t[2] == (self.wearing or "")
        self:rect(x, y, w, px(70), here and self.SLATE or self.MIST, 35)
        self:text(t[1], x + px(24), y + px(47), 34, { color = here and self.WHITE, width = edge - x })
        self:hit(x, y - px(6), w, px(82), "tag", t[2])
        x = x + w + px(14)
    end
    if (self.tagfrom or 0) > 0 then
        self:icon("i-left", px(24), y + px(35), 44, 0x44)
        self:hit(0, y - px(6), self.M, px(82), "tags", math.max(0, self.tagfrom - 3))
    end
    if fits < #list then
        self:icon("i-right", self.W - self.M - px(24), y + px(35), 44, 0x44)
        self:hit(self.W - self.M - px(80), y - px(6), px(128), px(82), "tags", (self.tagfrom or 0) + math.max(1, fits - 1))
    end
    return px(88)
end

function Shelves:back() self.app:go("shelves") end
function Shelves:earlier()
    self.from = self.before and self.before[1] or 1
    self.before = self.before and self.before[2]
    self:refresh()
end
function Shelves:swiped(way)
    if (way == "north" or way == "west") and self.forth then self.before = { self.from, self.before }; self.from = self.forth; self:refresh()
    elseif way == "south" or way == "east" then
        if self.from > 1 then self:earlier() elseif self.group then self:back() end
    end
end

function Shelves:tapped(what, t)
    if what == "turn" then
        if t > self.from then self.before = { self.from, self.before } else self.before = nil end
        self.from = t
        self:refresh()
    elseif what == "tag" then
        wearing = t ~= "" and t ~= wearing and t or nil
        self.from, self.before = 1, nil
        self:sort()
        self:refresh()
    elseif what == "tags" then self.tagfrom = t; self:refresh()
    elseif what == "earlier" then self:earlier()
    elseif what == "along" then self.nowfrom = t; self:sort(); self:refresh()
    elseif what == "storage" then self.app:go("setup", { what = "storage" })
    elseif t.set and self.lib.manga then
        for _i, s in ipairs(self.lib.manga) do if s == t.set then
            if #s.items == 1 then self.app:look(s.items[1]) else self.app:go("series", { series = s }) end
            return
        end end
        self.app:go("shelves", { group = t.set })
    else self.app:look(t.item) end
end

return Shelves
