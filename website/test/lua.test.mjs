// The translator that lets a browser run the Kindle's Lua: the language itself, then every file.
import { translate } from "../lua.mjs";
import * as R from "../public/kindle/lua.js";
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
assert.throws(() => translate("return nowhere_declared", "t"), "a name nobody declared is refused");
assert.throws(() => translate("return function(a) local a = 1 return a end", "t"), /hides/, "and so is a name used twice in one function");
const run = (src) => { const js = translate(src, "t"); try { return R.fromLua(R.first((0, eval)(js)(R.G, R.L))); } catch (e) { console.log(js); throw e; } };
assert.deepEqual(run(`
local function two() return 1, 2 end
local t = { two(), two() }
local a, b, c = two()
local s = 0
for i = 3, 1, -1 do s = s * 10 + i end
local n = 0
for k, v in pairs{ x = 1, y = 2 } do n = n + v end
local out = {}
for w in ("the big cat"):gmatch("%a+") do out[#out + 1] = w:sub(1, 1):upper() .. w:sub(2) end
local x = false or nil
local y = x and 1 or 2
local C = { hi = function(self, z) return self.q + z end }
local o = setmetatable({ q = 5 }, { __index = C })
local arr = { 1, 2, 3 }
arr[#arr] = nil
arr[#arr + 1] = 9
a, b = b, a
local r = {}
r[1], r[2] = 7, 8
local f = {}
for i = 1, 3 do f[i] = function() return i end end
local q = 10
while q > 3 do q = q - 4 if q == 2 then break end end
return { #t, a, b, c == nil, s, n, table.concat(out, " "), y, o:hi(3), table.concat(arr, ","), r[1] + r[2], f[1]() + f[3](), q, -2 ^ 2, 7 % -3, -7 % 3, ("%04d-%02d|%g|%x"):format(5, 3, 2.50, 255), select("#", two()), ("a.b.c"):gsub("%.", "-"),
 ("x = 12, y=3"):match("y%s*=%s*(%d+)"), ("(a(b)c)d"):match("%b()"), tostring(1/3), 10 / 2 .. "", ("  hi "):gsub("^%s+", ""):gsub("%s+$", ""), os.date("%Y-%m-%d", os.time{ year = 2026, month = 3, day = 0, hour = 12 }), not nil == true, 2^31 % 7, "é":len() }
`.replace('"é":len()', '("\xc3\xa9"):len()')), [3, 2, 1, true, 321, 3, "The Big Cat", 2, 8, "1,2,9", 15, 4, 2, -4, -2, 2, "0005-03|2.5|ff", 2, "a-b-c", "3", "(a(b)c)", "0.33333333333333", "5", "hi", "2026-02-28", true, 2, 2]);
assert.equal(R.md5("hello"), "5d41402abc4b2a76b9719d911017c592"); assert.equal(R.md5("x".repeat(200)), (await import("node:crypto")).createHash("md5").update("x".repeat(200)).digest("hex"));
const dir = new URL("../../tindle.koplugin/app/", import.meta.url); let n = 0;
for (const f of readdirSync(dir).filter((f) => f.endsWith(".lua"))) { const js = translate(readFileSync(new URL(f, dir), "latin1"), f); (0, eval)(js); n += js.length; }
console.log("translator good,", n, "characters");
