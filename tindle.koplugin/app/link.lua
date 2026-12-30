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

-- Wi-Fi ----------------------------------------------------------------------------------
-- The radio takes a few seconds to do as it's told, and until then it still says the old thing. So for
-- that long, what was asked for is what counts. Without this the switch showed "on" after a sync had
-- already turned it off, and the next tap turned it on again.
local want, since, watching
local function real() return Safe.call("wifi", function() return NetworkMgr:isWifiOn() end) == true end
local function joined() return Safe.call("wifi", function() return NetworkMgr:isConnected() end) == true end
local function changed() if Link.heard then Safe.call("wifi", Link.heard) end end

-- Is it on, and is it still on its way there?
function Link.wifi()
    if want ~= nil then
        local age = os.time() - since
        if age < 0 or age > 25 or (want and joined()) or (not want and not real()) then want = nil end
    end
    if want ~= nil then return want, true end
    return real(), false
end
-- Whoever shows the switch hears when it settles, so it never keeps saying something old.
local function watch(tries)
    watching = true
    Safe.later(1, "wifi", function()
        local _is, busy = Link.wifi()
        if busy and tries < 26 then watch(tries + 1) return end
        watching = false
        NetworkMgr:queryNetworkState()
        Safe.call("wifi", Link.lookout)
        changed()
    end)
end
local function expect(yes)
    want, since = yes, os.time()
    if not watching then watch(1) end
    changed()
end

-- Leaving for the Kindle's own system: airplane mode. This is KOReader's own switch, which on a Kindle is that one.
local flag = require("datastorage"):getDataDir() .. "/tindle/online"
function Link.away()
    Link.held, Link.raised, want = {}, false, nil
    if Device:hasWifiToggle() then NetworkMgr:turnOffWifi() end
    os.remove(flag)
end
-- And if KOReader ever falls over while Wi-Fi is on, nobody is left to do that. So as long as it's on, and only
-- then, a few words of shell wait next to KOReader and do it instead.
function Link.lookout()
    if not (Device:isKindle() or Link.pretend) then return end
    if not real() then os.remove(flag) return end
    local f = io.open("/proc/self/stat", "r")
    local pid = f and f:read("*n")
    if f then f:close() end
    if not pid or require("util").readFromFile(flag) == tostring(pid) then return end
    require("util").writeToFile(tostring(pid), flag, true)
    os.execute(("(while [ -e '%s' ] && kill -0 %d; do sleep 5; done; [ -e '%s' ] && rm -f '%s' && lipc-set-prop -i com.lab126.wifid enable 0 && lipc-set-prop -i com.lab126.cmd wirelessEnable 0) >/dev/null 2>&1 &"):format(flag, pid, flag, flag))
end

-- By hand. Not while a sync is using it: that turns it off again by itself.
function Link.toggle()
    if next(Link.held) then return false end
    if Link.wifi() then
        expect(false)
        NetworkMgr:toggleWifiOff(nil, true)
    else
        expect(true)
        NetworkMgr:toggleWifiOn(changed, false, true)
    end
    return true
end

-- Joins the network the Kindle already knows, quietly, and says whether that worked. Wi-Fi you turned
-- on yourself is left alone; only what was raised here is lowered again, once nobody holds it any more.
Link.held = {}
function Link.up(done, who)
    who = who or "sync"
    if joined() and want ~= false then Link.held[who] = true return done(true) end
    if not (Device:hasWifiToggle() and Device:hasWifiRestore()) then return done(false) end
    Link.held[who] = true
    if not real() or want == false then Link.raised = true end
    expect(true)
    NetworkMgr:restoreWifiAsync()
    local waited = 0
    local function look()
        waited = waited + 1
        if not Link.held[who] then return end -- let go of in the meantime
        if joined() then
            NetworkMgr:queryNetworkState()
            Safe.later(1, "wifi", function() if Link.held[who] then done(true) end end) -- an address comes a moment before the names work
        elseif waited > 40 then
            Link.down(who)
            done(false)
        else Safe.later(1, "wifi", look) end
    end
    Safe.later(1, "wifi", look)
end
function Link.down(who)
    Link.held[who or "sync"] = nil
    if not Link.raised or next(Link.held) then return end
    Link.raised = false
    NetworkMgr:turnOffWifi()
    expect(false)
end

return Link
