-- Something slow, done in a process of its own: the screen never waits for it, and the memory it
-- used is gone when it ends. `fn` gives back text, `done` gets it, or nothing when it went wrong.
local ffiutil = require("ffi/util")
local util = require("util")
local Safe = require("tindle/safe")

local Job = {}
local count = 0

function Job.run(what, fn, done, most)
    count = count + 1
    local out = require("tindle/art").dir("tmp") .. "job-" .. count
    os.remove(out)
    local pid = ffiutil.runInSubProcess(function()
        local ok, text = pcall(fn)
        util.writeToFile(ok and type(text) == "string" and text or "", out .. ".tmp")
        os.rename(out .. ".tmp", out)
    end)
    if not pid then return false end
    local tries, stopped = 0, false
    local function look()
        tries = tries + 1
        if not ffiutil.isSubProcessDone(pid) then
            if tries > (most or 60) * 2 and not stopped then
                stopped = true
                ffiutil.terminateSubProcess(pid)
                done(nil)
            end
            if tries < (most or 60) * 2 + 20 then Safe.later(0.5, what, look) end
            return
        end
        local text = util.readFromFile(out)
        os.remove(out)
        if not stopped then done(text ~= "" and text or nil) end
    end
    Safe.later(0.3, what, look)
    return true
end

return Job
