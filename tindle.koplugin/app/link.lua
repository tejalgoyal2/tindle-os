--[[
The line to the website: asking it things safely, and Wi-Fi only for as long as that takes.
KOReader itself doesn't check who answers. Tindle must, because its own updates come this way.
]]
local Device = require("device")
local NetworkMgr = require("ui/network/manager")
local Safe = require("tindle/safe")

local Link = {}

-- Is this certificate really for this address?
local function belongs(cert, host)
    if not cert then return false end
    for _, part in pairs(cert:extensions() or {}) do
        for _i, name in ipairs(type(part) == "table" and part.dNSName or {}) do
            name = name:lower()
            if name == host or (name:sub(1, 2) == "*." and host:match("^[^.]+(%..+)$") == name:sub(2)) then return true end
        end
    end
    return false
end
Link.belongs = belongs

local function secure()
    local open = require("ssl.https").tcp{ protocol = "any", options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1", "no_tlsv1_1" },
        verify = "peer", cafile = "data/ca-bundle.crt" }
    return function()
        local conn = open()
        local connect = conn.connect
        function conn:connect(host, port)
            connect(self, host, port)
            if not belongs(self.sock:getpeercertificate(), host:lower()) then
                self.sock:close()
                require("socket").try(nil, "certificate is for another address")
            end
            return 1
        end
        return conn
    end
end

-- One request. Gives back the status and the body, or nil and what went wrong.
function Link.call(method, url, key, body, sink, total)
    local http, ltn12, socketutil = require("socket.http"), require("ltn12"), require("socketutil")
    local out = {}
    socketutil:set_timeout(15, total or 60)
    local ok, code = http.request{
        method = method, url = url,
        headers = {
            ["authorization"] = key and ("Bearer " .. key) or nil,
            ["content-type"] = "application/json",
            ["content-length"] = body and #body or 0,
        },
        source = body and ltn12.source.string(body) or nil,
        sink = sink or ltn12.sink.table(out),
        create = url:match("^https:") and secure() or nil,
        redirect = false,
    }
    socketutil:reset_timeout()
    if not ok then return nil, tostring(code) end
    return tonumber(code), table.concat(out)
end

-- Joins the network the Kindle already knows, quietly, and says whether that worked.
-- Wi-Fi you turned on yourself is left alone; only what was raised here is lowered again.
function Link.up(done)
    if NetworkMgr:isConnected() then return done(true) end
    if not (Device:hasWifiToggle() and Device:hasWifiRestore()) then return done(false) end
    NetworkMgr:restoreWifiAsync()
    local waited = 0
    local function look()
        waited = waited + 1
        if NetworkMgr:isConnected() then
            NetworkMgr:queryNetworkState()
            Link.raised = true
            Safe.later(1, "wifi", function() done(true) end) -- an address comes a moment before the names work
        elseif waited > 40 then
            Link.raised = true
            Link.down()
            done(false)
        else Safe.later(1, "wifi", look) end
    end
    Safe.later(1, "wifi", look)
end
function Link.down()
    if not Link.raised then return end
    Link.raised = false
    NetworkMgr:turnOffWifi()
    Safe.later(2, "wifi", function() NetworkMgr:queryNetworkState() end)
end

return Link
