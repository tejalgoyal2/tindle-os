-- Test Kindle only: runs whatever dev/ko.sh lua hands it, inside the KOReader that is already open.
local UIManager = require("ui/uimanager")
local function look()
    local f = io.open("/ko/out/cmd.lua", "r")
    if f then
        f:close()
        local ok, said = pcall(function() return assert(loadfile("/ko/out/cmd.lua"))() end)
        os.remove("/ko/out/cmd.lua")
        local out = io.open("/ko/out/said.tmp", "w")
        out:write((ok and "" or "ERROR ") .. tostring(said) .. "\n"); out:close()
        os.rename("/ko/out/said.tmp", "/ko/out/said")
    end
    UIManager:scheduleIn(0.1, look)
end
UIManager:scheduleIn(1, look)
