-- Asking the website something right now, for pages that show what's going on this minute. Wi-Fi goes
-- on for it and stays on until the page is left, so a second tap doesn't have to join again.
local json = require("json")
local Job = require("tindle/job")
local Link = require("tindle/link")
local Sync = require("tindle/sync")

local Live = {}

function Live.ready() return Sync.paired() and true or false end
function Live.online() local on, busy = Link.wifi() return on and not busy end
-- `done` gets what the website said, or nothing and why: "wifi" or "offline".
function Live.ask(method, path, body, done)
    if not Live.ready() then return done(nil, "website") end
    local site = Sync.settings()
    Link.up(function(up)
        if not up then return done(nil, "wifi") end
        local sent = body and json.encode(body) or nil
        local started = Job.run("the website", function()
            local code, text = Link.call(method, site.url .. "/api/kindle/live/" .. path, site.key, sent, nil, 20)
            return code == 200 and text or nil
        end, function(text)
            local ok, data = pcall(json.decode, text or "")
            if ok and type(data) == "table" then done(data) else done(nil, "offline") end
        end, 30)
        if not started then done(nil, "offline") end
    end, "live")
end
function Live.rest() Link.down("live") end

return Live
