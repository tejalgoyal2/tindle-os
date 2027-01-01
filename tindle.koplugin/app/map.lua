-- A map of the whole Kindle. Over USB you only see your own part of it; this writes down what else there is, how
-- big it is and what it's for, as a text file in that part. It only looks: nothing is opened, moved or changed.
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local Facts = require("tindle/facts")

local Map = { NAME = "tindle-map.txt" }

-- What's where, in plain words. The longest name that fits says it.
local WHAT = {
    ["/"] = "Amazon's system. Locked while it runs, and an update replaces all of it. Leave it alone.",
    ["/app"] = "Amazon's own apps: the reader, the store, the home screen.",
    ["/bin"] = "Small programs the system is made of.",
    ["/etc"] = "How the system is set up, and what starts when.",
    ["/lib"] = "Parts that programs share.",
    ["/opt"] = "More of Amazon's software, with its fonts, keyboards and dictionaries.",
    ["/usr"] = "Most of the system's programs. Amazon's updater is in /usr/bin.",
    ["/var"] = "What the system writes while it runs. Mostly in memory, gone after a restart.",
    ["/var/local"] = "Settings, sign-ins and Amazon's databases. Stays after an update, and so does the part of the jailbreak in here. It breaks things when it's full.",
    ["/var/local/log"] = "What the system wrote down about itself.",
    ["/var/local/kmc"] = "The jailbreak.",
    ["/var/local/mkk"] = "The jailbreak.",
    ["/mnt/us"] = "Yours. This is the part you see over USB, and the only one to change anything in.",
    ["/mnt/us/koreader"] = "KOReader, with Tindle in koreader/plugins and what Tindle keeps in koreader/tindle.",
    ["/mnt/us/documents"] = "Books and notes of Amazon's reader.",
    ["/mnt/us/system"] = "Made by Amazon's software: covers, search, the words you looked up.",
    ["/mnt/us/extensions"] = "What KUAL shows in its menu.",
    ["/mnt/us/libkh"] = "Part of the jailbreak.",
    ["/mnt/us/mrpackages"] = "Where packages wait to be installed.",
}
-- Not really on the disk, or a second door to something that's already in the list.
local SKIP = { ["/proc"] = true, ["/sys"] = true, ["/dev"] = true, ["/mnt/base-us"] = true, ["/var/base-local"] = true, ["/var/tmp/chroot"] = true }
local function skipped(path) for p in pairs(SKIP) do if path == p or path:sub(1, #p + 1) == p .. "/" then return true end end end

local function big(n) return n >= 1e9 and ("%.1f GB"):format(n / 1e9) or n >= 1e6 and ("%.0f MB"):format(n / 1e6) or ("%.0f KB"):format(math.ceil(n / 1e3)) end

-- Is Amazon's own updater able to start? Nothing when this Kindle keeps it somewhere else.
function Map.updates(bin)
    bin = bin or "/usr/bin/"
    local function there(name) return lfs.attributes(bin .. name, "mode") ~= nil end
    if there("otaupd") or there("otav3") then return true end
    if there("otaupd.bck") or there("otav3.bck") then return false end
end

-- One folder and everything below it: how much it holds. Writes a line for the first few levels.
local function walk(path, level, lines, root)
    local at, sum, n = #lines + 1, 0, 0
    lines[at] = ""
    local names = {}
    if pcall(function() for name in lfs.dir(path) do if name ~= "." and name ~= ".." then names[#names + 1] = name end end end) then
        table.sort(names)
        for _i, name in ipairs(names) do
            local file = (path == "/" and "" or path) .. "/" .. name
            local a = lfs.symlinkattributes(file)
            local short = file:sub(#root + 1)
            if a and a.mode == "directory" and not SKIP[short] then
                local s, c = walk(file, level + 1, lines, root)
                sum, n = sum + s, n + c
            elseif a and a.mode == "file" then sum, n = sum + a.size, n + 1 end
        end
    end
    local short = path:sub(#root + 1)
    if short == "" then short = "/" end
    -- Inside what's yours one level is enough: what your books are called is nobody's business.
    if level <= (short:match("^/mnt/us") and 3 or short:match("^/var/local") and 4 or 2) then
        lines[at] = ("%9s %6d  %s%s%s"):format(big(sum), n, ("  "):rep(level), short, WHAT[short] and "   " .. WHAT[short] or "")
    end
    return sum, n
end

-- The text of it. `root` is only another one in a test.
function Map.text(root)
    root = root or ""
    local out = { "What's on this Kindle, " .. os.date("%Y-%m-%d %H:%M"), "", "Made by Tindle OS. It only looked, and it didn't send this anywhere.", "" }
    local function add(s) out[#out + 1] = s end
    local firmware = util.readFromFile(root .. "/etc/prettyversion.txt")
    if type(firmware) == "string" then add("System:            " .. firmware:gsub("%s+$", "")) end
    local on = Map.updates(root .. "/usr/bin/")
    add("Amazon's updates:  " .. (on == nil and "can't tell" or on and "ON. Its updater can start." or "off. Its updater was renamed and can't start."))
    local waiting = {}
    pcall(function() for name in lfs.dir(root .. "/mnt/us") do if name:match("^[Uu]pdate.*%.bin") then waiting[#waiting + 1] = name end end end)
    add("Update files here: " .. (#waiting > 0 and table.concat(waiting, ", ") .. ". Delete them over USB." or "none"))
    add("")
    add("The parts it's divided into")
    for line in (util.readFromFile(root .. "/proc/mounts") or ""):gmatch("[^\n]+") do
        local from, at, kind, how = line:match("^(%S+) (%S+) (%S+) (%w+)")
        if from and not skipped(at) then
            local ok, d = pcall(util.diskUsage, root .. at)
            add(("  %-16s %-8s %-10s %s"):format(at, kind, how == "ro" and "locked" or "can change", ok and d and d.total and d.total > 0 and big(d.available) .. " free of " .. big(d.total) or ""))
        end
    end
    add("")
    add("The folders: how big, how many files, and what they're for")
    local lines = {}
    walk(root == "" and "/" or root, 0, lines, root)
    for _i, line in ipairs(lines) do if line ~= "" then add(line) end end
    return table.concat(out, "\n") .. "\n"
end

-- Walking through all of it takes a few seconds, so that happens in another process.
function Map.make(done)
    return require("tindle/job").run("a map", function()
        local file = require("datastorage"):getFullDataDir():gsub("/koreader/?$", "") .. "/" .. Map.NAME
        return util.writeToFile(Map.text(), file) and "yes" or ""
    end, done, 180)
end

return Map
