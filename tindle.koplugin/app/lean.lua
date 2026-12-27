-- KOReader starts some forty extras and makes each of them again for every book. Tindle needs few.
-- The rest are switched off in KOReader's own list, and we remember which ones were our doing, so
-- giving them back touches nothing you chose yourself. It counts from KOReader's next start.
local Lean = {}

local EXTRAS = { "SSH", "archiveviewer", "autodim", "autoturn", "batterystat", "bookshortcuts", "calibre", "cloudstorage", "coverimage", "docsettingtweak",
    "exporter", "externalkeyboard", "hello", "hotkeys", "httpinspector", "japanese", "keepalive", "kosync", "movetoarchive", "newsdownloader", "opds",
    "perceptionexpander", "profiles", "qrclipboard", "readtimer", "systemstat", "terminal", "texteditor", "timesync", "vocabbuilder", "wallabag" }

-- Kept as { on = bool, ours = { name = true } }.
local function state() return G_reader_settings:readSetting("tindle_lean") end
local function words() return (G_reader_settings:readSetting("vocabulary_builder") or {}).enabled == true end

local function take(list, ours, name)
    if not list[name] and not (name == "vocabbuilder" and words()) then list[name], ours[name] = true, true end
end
local function give(list, ours, name)
    if ours[name] and list[name] then list[name] = nil end
    ours[name] = nil
end
local function change(on, fn)
    local s, list = state() or {}, G_reader_settings:readSetting("plugins_disabled") or {}
    s.on, s.ours = on, s.ours or {}
    fn(list, s.ours)
    G_reader_settings:saveSetting("plugins_disabled", list)
    G_reader_settings:saveSetting("tindle_lean", s)
    G_reader_settings:flush()
end

function Lean.set(on)
    change(on, function(list, ours)
        for _, name in ipairs(EXTRAS) do
            if on then take(list, ours, name) else give(list, ours, name) end
        end
    end)
end
-- Once, the first time this version starts. After that only your switch changes it.
function Lean.start() if not state() then Lean.set(true) end end
function Lean.on() return (state() or {}).on == true end
-- How many are switched off because of us.
function Lean.count()
    local n, list = 0, G_reader_settings:readSetting("plugins_disabled") or {}
    for name in pairs((state() or {}).ours or {}) do if list[name] then n = n + 1 end end
    return n
end
-- Keeping looked-up words needs the vocabulary extra, so it comes back with that setting.
function Lean.words(keep)
    if not Lean.on() then return end
    change(true, function(list, ours)
        if keep then give(list, ours, "vocabbuilder") else take(list, ours, "vocabbuilder") end
    end)
end

return Lean
