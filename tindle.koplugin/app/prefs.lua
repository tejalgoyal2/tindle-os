-- How you like to read and sleep. The website and the Kindle show the same choices; this puts
-- them where KOReader looks for them, and tells the website when they were changed here.
local UIManager = require("ui/uimanager")
local Store = require("tindle/store")

local function plain(key, otherwise)
    return { get = function() return G_reader_settings:readSetting(key) or otherwise end, set = function(v) G_reader_settings:saveSetting(key, v) end }
end

local Prefs = {}

-- KOReader's own line at the bottom of a book can show ten things at once, and every tap on it changes
-- it. Should it ever come back, it's the time and the page, and a tap there opens the reading bar (app.lua).
function Prefs.footer()
    local f = G_reader_settings:readSetting("footer")
    f = type(f) == "table" and f or {}
    for _, name in ipairs{ "battery", "book_author", "book_chapter", "book_time_to_read", "book_title", "bookmark_count", "chapter_progress", "chapter_time_to_read", "frontlight",
        "frontlight_warmth", "mem_usage", "pages_left", "pages_left_book", "percentage", "wifi_status", "custom_text", "additional_content", "page_turning_inverted", "dynamic_filler",
        "chapter_progress_bar", "bottom_horizontal_separator", "skim_widget_on_hold", "auto_refresh_time", "toc_markers" } do f[name] = false end
    f.page_progress, f.time, f.disable_progress_bar, f.all_at_once, f.lock_tap, f.reclaim_height, f.align, f.item_prefix = true, true, true, true, true, false, "center", "compact_items"
    G_reader_settings:saveSetting("footer", f)
end

local FIELDS = {
    clock = {
        h24 = {
            get = function() return not G_reader_settings:isTrue("twelve_hour_clock") end,
            set = function(v) G_reader_settings:saveSetting("twelve_hour_clock", not v) end,
        },
    },
    start = { -- what Home opens
        page = {
            get = function() local p = Store.file:readSetting("start_page"); return (p == "shelves" or p == "month") and p or "home" end,
            set = function(v) Store.keep("start_page", v) end,
        },
    },
    sync = { -- how often it looks for news by itself: 0 never, 4 every few hours, or every 1, 7 or 30 days
        auto = {
            low = 0, high = 30,
            get = function() local n = tonumber(Store.file:readSetting("sync_auto")); return (n == 0 or n == 4 or n == 7 or n == 30) and n or 1 end,
            set = function(v) Store.keep("sync_auto", v) end,
        },
    },
    reading = {
        size = plain("copt_font_size", 22),
        lines = plain("copt_line_spacing", 100),
        margins = {
            get = function() local m = G_reader_settings:readSetting("copt_h_page_margins"); return type(m) == "table" and m[1] or 10 end,
            set = function(v) G_reader_settings:saveSetting("copt_h_page_margins", { v, v }) end,
        },
        -- Besides itself a page shows the time, always, and a line along the top if you like: "top" or "off". In a
        -- book the line is KOReader's own, and the text makes room for it (0 is on); in a manga it's ours (line.lua).
        books = {
            get = function() return G_reader_settings:readSetting("copt_status_line") == 0 and "top" or "off" end,
            set = function(v)
                Prefs.footer()
                G_reader_settings:saveSetting("copt_status_line", v == "top" and 0 or 1)
                G_reader_settings:saveSetting("reader_footer_mode", 0) -- its line at the bottom has nothing left to say
            end,
        },
        manga = {
            get = function() return (Store.file:readSetting("manga_line") or "top") == "top" and "top" or "off" end,
            set = function(v) Store.keep("manga_line", v == "top" and "top" or "off") end,
        },
        clean = { get = function() return (UIManager:getRefreshRate()) end, set = function(v) UIManager:setRefreshRate(v, v) end },
        dark = {
            low = 0, high = 3,
            get = function() local w = tonumber(G_reader_settings:readSetting("copt_font_base_weight")) or 0; return w >= 1.5 and 3 or w >= 1 and 2 or w >= 0.5 and 1 or 0 end,
            set = function(v) G_reader_settings:saveSetting("copt_font_base_weight", v / 2) end,
        },
        sides = {
            get = function() return G_reader_settings:isTrue("inverse_reading_order") and "swapped" or "normal" end,
            set = function(v) G_reader_settings:saveSetting("inverse_reading_order", v == "swapped") end,
        },
        words = {
            get = function() return (G_reader_settings:readSetting("vocabulary_builder") or {}).enabled == true end,
            set = function(v)
                local s = G_reader_settings:readSetting("vocabulary_builder") or {}
                s.enabled, s.with_context = v, true
                G_reader_settings:saveSetting("vocabulary_builder", s)
                require("tindle/lean").words(v)
            end,
        },
    },
    sleep = {
        after = {
            get = plain("auto_suspend_timeout_seconds", 900).get,
            set = function(v, app)
                G_reader_settings:saveSetting("auto_suspend_timeout_seconds", v)
                local timer = app and app.ui.autosuspend
                if timer then timer.auto_suspend_timeout_seconds = v; timer:_unschedule(); timer:_start() end
            end,
        },
        own = {
            get = function() return not Store.file:isFalse("sleep_screen") end,
            set = function(v) local Sleep = require("tindle/sleep"); if v then Sleep.turnOn(); Sleep.prepare() else Sleep.turnOff() end end,
        },
    },
}

-- Once: books and manga both get the line along the top, and nothing at the bottom. Whoever had the time and
-- the page at the bottom of a book keeps the time, in the corner.
function Prefs.oneLine() FIELDS.reading.books.set("top"); FIELDS.reading.manga.set("top") end
function Prefs.oneCorner() FIELDS.reading.books.set(FIELDS.reading.books.get()) end

function Prefs.get(kind, name) return FIELDS[kind][name].get() end

-- What the website and we last agreed on, by date. A choice that came in while an older version was
-- running, or just before the battery died, is still waiting to be made so.
local function agreed(kind, at)
    local dates = Store.file:readSetting("agreed") or {}
    if at then dates[kind] = at; Store.keep("agreed", dates) end
    return dates[kind]
end
local function news(kind) local at = (Store.settings[kind] or {}).at; return at and at ~= agreed(kind) and at end

local function copy(kind) local new = {}; for k, v in pairs(Store.settings[kind] or {}) do new[k] = v end return new end
function Prefs.share(kind, name, value)
    local new = copy(kind)
    new[name] = value
    Store.put("s", kind, new)
    if FIELDS[kind] then agreed(kind, new.at) end
    Store.save()
end
function Prefs.set(kind, name, value, app)
    FIELDS[kind][name].set(value, app)
    Prefs.share(kind, name, value)
end

-- Something came from the website: make it so. Anything that isn't what it should be is left alone.
function Prefs.apply(app)
    for kind, fields in pairs(FIELDS) do
        local at = news(kind)
        if at then
            local did
            for name, f in pairs(fields) do
                local want, have = Store.settings[kind][name], f.get()
                if want ~= nil and want ~= have and type(want) == type(have) and (type(want) ~= "number" or want >= (f.low or 1) and want <= (f.high or 86400)) then f.set(want, app); did = true end
            end
            if did then G_reader_settings:flush() end -- a dead battery mustn't undo it
            agreed(kind, at)
        end
    end
end

-- Before a sync: whatever was changed here, also in KOReader's own menus, goes along. A choice the
-- website hasn't heard of yet keeps the old date, so it never beats one just made over there.
function Prefs.tell(app)
    Prefs.apply(app)
    for kind, fields in pairs(FIELDS) do
        local new, extra, changed = copy(kind), false, false
        for name, f in pairs(fields) do
            local have = f.get()
            if new[name] == nil then new[name], extra = have, true elseif new[name] ~= have then new[name], changed = have, true end
        end
        if changed then Store.put("s", kind, new) elseif extra then Store.put("s", kind, new, new.at or 1) end
        if changed or extra then agreed(kind, new.at) end
    end
    Store.save()
end

return Prefs
