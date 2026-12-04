-- Nothing of ours may ever take KOReader down. Whatever runs later, or from inside KOReader's own
-- code, goes through here: an error is written down for the website and otherwise forgotten.
local UIManager = require("ui/uimanager")
local logger = require("logger")
local on = require("tindle/on")

local Safe = {}

function Safe.oops(where, err)
    on.problem = where .. ": " .. tostring(err)
    logger.err("Tindle:", on.problem)
end
-- Run fn now. Gives back what it returned, or nothing.
function Safe.call(where, fn, ...)
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    Safe.oops(where, a)
end
function Safe.wrap(where, fn) return function(...) return Safe.call(where, fn, ...) end end
-- Run fn in a while. Gives back what UIManager:unschedule wants.
function Safe.later(seconds, where, fn)
    local job = Safe.wrap(where, fn)
    UIManager:scheduleIn(seconds, job)
    return job
end

return Safe
