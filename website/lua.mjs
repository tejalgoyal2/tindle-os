// Turns the Kindle's own code (Lua) into code a browser runs, so the Kindle on the website is not a
// copy that falls behind but Tindle OS itself. Only the Lua that Tindle uses; anything else, and
// any name nobody declared, is an error at build time. public/kindle/lua.js is what it runs on.
//
// Lua strings are bytes, so they stay bytes here: one character per byte, read in as latin1.

const WORDS = new Set("and break do else elseif end false for function if in local nil not or repeat return then true until while".split(" "));
const TAKEN = new Set("arguments await break case catch class const continue debugger default delete do else enum eval export extends false finally for function if implements import in instanceof interface let new null package private protected public return static super switch this throw true try typeof undefined var void while with yield G L get set fn add mod str is isnt all first multi list ret len Table Multi pow".split(" "));
const LIBS = new Set(["math", "string", "table", "os", "io", "debug", "package"]);
const GLOBALS = new Set([...LIBS, "require", "pairs", "ipairs", "type", "tostring", "tonumber", "pcall", "xpcall", "error", "select", "unpack", "next", "setmetatable", "getmetatable", "loadstring", "loadfile", "collectgarbage", "assert", "rawget", "rawequal", "G_reader_settings"]);

function lex(src, where) {
  const out = [];
  let i = 0, line = 1;
  const fail = (what) => { throw new Error(`${where}:${line}: ${what}`); };
  const long = () => { // [[ ]] and [=[ ]=]
    const open = /^\[(=*)\[/.exec(src.slice(i, i + 20));
    if (!open) return null;
    const end = src.indexOf(`]${open[1]}]`, i);
    if (end < 0) fail("a long string that never ends");
    let s = src.slice(i + open[0].length, end);
    i = end + open[0].length;
    line += s.split("\n").length - 1;
    if (s[0] === "\n") s = s.slice(1);
    return s;
  };
  while (i < src.length) {
    const c = src[i];
    if (c === "\n") { line++; i++; continue; }
    if (c === " " || c === "\t" || c === "\r") { i++; continue; }
    if (src.startsWith("--", i)) { i += 2; if (src[i] !== "[" || long() === null) while (i < src.length && src[i] !== "\n") i++; continue; }
    const at = line;
    if (c === "[" && /^\[=*\[/.test(src.slice(i, i + 20))) { out.push({ t: "string", v: long(), line: at }); continue; }
    if (c === '"' || c === "'") {
      let s = ""; i++;
      while (src[i] !== c) {
        if (i >= src.length || src[i] === "\n") fail("a string that never ends");
        if (src[i] !== "\\") { s += src[i++]; continue; }
        const e = src[++i], d = /^\d{1,3}/.exec(src.slice(i, i + 3)), plain = { n: "\n", t: "\t", r: "\r", a: "\x07", b: "\b", f: "\f", v: "\v", "\\": "\\", '"': '"', "'": "'", "\n": "\n" }[e];
        if (d) { s += String.fromCharCode(+d[0]); i += d[0].length; } else if (e === "x") { s += String.fromCharCode(parseInt(src.slice(i + 1, i + 3), 16)); i += 3; } else if (plain !== undefined) { s += plain; i++; } else fail("an odd escape: \\" + e);
      }
      i++; out.push({ t: "string", v: s, line: at }); continue;
    }
    const n = /^(0[xX][\da-fA-F]+|(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?)/.exec(src.slice(i, i + 40));
    if (n && (c !== "." || /\d/.test(src[i + 1]))) { out.push({ t: "number", v: Number(n[0]), line: at }); i += n[0].length; continue; }
    const w = /^[A-Za-z_]\w*/.exec(src.slice(i, i + 80));
    if (w) { out.push({ t: WORDS.has(w[0]) ? w[0] : "name", v: w[0], line: at }); i += w[0].length; continue; }
    const op = ["...", "..", "==", "~=", "<=", ">="].find((o) => src.startsWith(o, i)) ?? ("+-*/%^#<>=(){}[];:,.".includes(c) ? c : fail("what is " + c));
    out.push({ t: op, line: at }); i += op.length;
  }
  out.push({ t: "eof", line });
  return out;
}

// An expression is { js, is }: its code, and what's known about it already: number, bool, string,
// thing (never nil or false), call (may give back several values), many (...), or nothing.
export function translate(src, where = "lua") {
  const toks = lex(src, where);
  let p = 0, scope = null, fun = null;
  const used = new Map();
  const peek = (t) => toks[p].t === t;
  const fail = (what) => { throw new Error(`${where}:${toks[p].line}: ${what}`); };
  const take = (t) => (peek(t) ? toks[p++] : null);
  const need = (t) => take(t) ?? fail(`expected ${t}, found ${toks[p].t}`);

  const inScope = (fn) => { scope = { names: new Map(), up: scope, fun }; try { return fn(); } finally { scope = scope.up; } };
  const declare = (name) => {
    // A second local with the same name in one function once lost a look on its way to the Kindle.
    for (let s = scope; s; s = s.up) if (s.fun === fun && s.names.has(name) && name[0] !== "_") fail(`"${name}" hides another local of the same function`);
    scope.fun = fun;
    const n = used.get(name) ?? 0, js = name + (n || TAKEN.has(name) ? "$" + (n || "") : "");
    used.set(name, n + 1); scope.names.set(name, js);
    return js;
  };
  const sums = new Set(); // locals that hold one of math's own functions, so what they give back is a number
  const find = (name) => { for (let s = scope; s; s = s.up) if (s.names.has(name)) return s.names.get(name); };
  const temp = () => { const t = "$" + fun.temps.length; fun.temps.push(t); return t; };
  const q = (s) => JSON.stringify(s);

  const one = (e) => (e.is === "call" ? { js: `first(${e.js})` } : e.is === "many" ? { js: `${e.js}[0]` } : e);
  const num = (e) => one(e).js;
  const cond = (e) => (e = one(e), e.test ?? (e.is === "bool" ? e.js : e.is === "number" || e.is === "string" || e.is === "thing" ? `(${e.js}, true)` : `is(${e.js})`));
  const listed = (es) => es.map((e, i) => (i < es.length - 1 ? one(e).js : e.is === "call" ? `...all(${e.js})` : e.is === "many" ? `...${e.js}` : e.js)).join(", ");
  const several = (es) => es.length && ["call", "many"].includes(es[es.length - 1].is);

  function block(...ends) {
    const out = [];
    while (!ends.includes(toks[p].t)) {
      if (peek("eof")) fail("the file ends too early");
      if (take(";")) continue;
      if (peek("return")) {
        p++;
        const es = peek(";") || ends.includes(toks[p].t) ? [] : exprs();
        take(";");
        if (!ends.includes(toks[p].t)) fail("something after return");
        out.push(!es.length ? "return;" : es.length === 1 ? (es[0].is === "many" ? `return ret(${es[0].js});` : `return ${es[0].js};`) : `return new Multi([${listed(es)}]);`);
        break;
      }
      out.push(statement());
    }
    return out.join("\n");
  }
  const body = (...ends) => inScope(() => block(...ends));

  function func(method) {
    need("(");
    return inScope(() => {
      const outer = fun; fun = { temps: [], many: null };
      const params = method ? [declare("self")] : [];
      while (!peek(")")) {
        if (take("...")) { fun.many = declare("more"); params.push("..." + fun.many); break; }
        params.push(declare(need("name").v));
        if (!take(",")) break;
      }
      need(")");
      const inner = block("end"); need("end");
      const js = `(${params.join(", ")}) => {${fun.temps.length ? `let ${fun.temps.join(", ")};` : ""}\n${inner}\n}`;
      fun = outer;
      return { js: `(${js})`, is: "thing" };
    });
  }

  function statement() {
    const t = toks[p];
    if (take("do")) { const b = body("end"); need("end"); return `{\n${b}\n}`; }
    if (take("break")) return "break;";
    if (take("while")) { const c = cond(expr()); need("do"); const b = body("end"); need("end"); return `while (${c}) {\n${b}\n}`; }
    if (take("repeat")) return inScope(() => { const b = block("until"); need("until"); return `for (;;) {\n${b}\nif (${cond(expr())}) break;\n}`; });
    if (take("if")) {
      let js = `if (${cond(expr())}) {`; need("then");
      js += `\n${body("elseif", "else", "end")}\n}`;
      for (;;) {
        if (take("elseif")) { const c = cond(expr()); need("then"); js += ` else if (${c}) {\n${body("elseif", "else", "end")}\n}`; }
        else if (take("else")) { js += ` else {\n${body("end")}\n}`; need("end"); return js; }
        else { need("end"); return js; }
      }
    }
    if (take("for")) return loop();
    if (take("function")) {
      const name = need("name").v;
      let at = variable(name), path = null, method = false;
      while (peek(".") || peek(":")) {
        method = toks[p++].t === ":";
        if (path) at = { js: `get(${at.js}, ${path})` };
        path = q(need("name").v);
        if (method) break;
      }
      const f = func(method);
      return path ? `set(${at.js}, ${path}, ${f.js});` : `${at.js} = ${f.js};`;
    }
    if (take("local")) {
      if (take("function")) { const js = declare(need("name").v); return `let ${js}; ${js} = ${func().js};`; }
      const names = [need("name").v];
      while (take(",")) names.push(need("name").v);
      const es = take("=") ? exprs() : [];
      if (names.length > es.length && several(es)) {
        const js = names.map(declare);
        return `let [${js.join(", ")}] = ${es.length === 1 ? (es[0].is === "many" ? es[0].js : `all(${es[0].js})`) : `[${listed(es)}]`};`;
      }
      const vals = es.map((e) => one(e).js), js = names.map(declare);
      js.forEach((n, i) => { if (/^G\.math\.\w+$/.test(vals[i])) sums.add(n); });
      const extra = vals.slice(names.length).map((v) => `${v};`).join(" ");
      return `let ${js.map((n, i) => (vals[i] === undefined ? n : `${n} = ${vals[i]}`)).join(", ")};${extra}`;
    }
    // A call, or something being given a value.
    const first = suffixed();
    if (!peek("=") && !peek(",")) { if (first.is !== "call" && !first.call) fail("this does nothing"); return first.js + ";"; }
    const to = [first];
    while (take(",")) to.push(suffixed());
    need("=");
    const es = exprs();
    if (to.some((v) => !v.to)) { p--; fail("can't be given a value"); }
    if (to.length === 1) return to[0].to(one(es[0]).js) + ";" + es.slice(1).map((e) => e.js + ";").join("");
    const id = temp(), keep = to.map((v) => (v.parts ? v.parts.map((x) => { const n = temp(); return [n, x]; }) : null));
    return `${id} = [${listed(es)}]; ${keep.flat().filter(Boolean).map(([n, x]) => `${n} = ${x};`).join(" ")} ${to.map((v, i) => (keep[i] ? `set(${keep[i][0][0]}, ${keep[i][1][0]}, ${id}[${i}]);` : v.to(`${id}[${i}]`) + ";")).join(" ")}`;
  }

  function loop() {
    const a = need("name").v;
    if (take("=")) {
      const from = num(expr()); need(",");
      const to = num(expr()), step = take(",") ? num(expr()) : "1"; need("do");
      return inScope(() => {
        const v = declare(a), i = `${v}$i`, end = `${v}$e`, by = `${v}$s`, b = block("end"); need("end");
        const fixed = /^-?\d+$/.test(step) || /^\(?-\(?\d+\)*$/.test(step), down = fixed && step.includes("-");
        return `for (let ${i} = ${from}, ${end} = ${to}${fixed ? "" : `, ${by} = ${step}`}; ${fixed ? `${i} ${down ? ">=" : "<="} ${end}` : `${by} > 0 ? ${i} <= ${end} : ${i} >= ${end}`}; ${i} += ${fixed ? step : by}) {\nlet ${v} = ${i};\n${b}\n}`;
      });
    }
    const names = [a];
    while (take(",")) names.push(need("name").v);
    need("in");
    const es = exprs(); need("do");
    return inScope(() => {
      const vars = names.map(declare), b = block("end"); need("end");
      const each = es.length === 1 && es[0].each, k = `${vars[0]}$k`;
      if (each?.how === "ipairs") return `for (let ${k} = 1, ${k}t = ${each.of}, ${k}v; (${k}v = get(${k}t, ${k})) !== undefined; ${k}++) {\nlet ${vars[0]} = ${k}${vars[1] ? `, ${vars[1]} = ${k}v` : ""};\n${b}\n}`;
      if (each?.how === "pairs") return `for (const ${k} of L.keys(${each.of})) {\nlet ${vars[0]} = ${k}[0], ${vars[1] ?? k + "v"} = get(${k}[1], ${k}[0]); if (${vars[1] ?? k + "v"} === undefined) continue;\n${b}\n}`;
      return `for (let ${k} = L.walk([${listed(es)}]), ${k}r; (${k}r = ${k}()) !== undefined;) {\nlet [${vars.join(", ")}] = ${k}r;\n${b}\n}`;
    });
  }

  const exprs = () => { const es = [expr()]; while (take(",")) es.push(expr()); return es; };
  function variable(name) {
    const js = find(name);
    if (js) return { js, to: (v) => `${js} = ${v}` };
    if (!GLOBALS.has(name)) { p--; fail(`nobody declared ${name}`); }
    return { js: `G.${name}`, lib: LIBS.has(name) ? name : null, global: name, is: "thing" };
  }

  function table() {
    const flat = [], named = [];
    while (!peek("}")) {
      if (take("[")) { const k = one(expr()).js; need("]"); need("="); named.push(`[${k}, ${one(expr()).js}]`); }
      else if (peek("name") && toks[p + 1].t === "=") { const k = q(toks[p].v); p += 2; named.push(`[${k}, ${one(expr()).js}]`); }
      else flat.push(expr());
      if (!take(",") && !take(";")) break;
    }
    need("}");
    return { js: `new Table(${flat.length ? `[${listed(flat)}]` : "null"}${named.length ? `, [${named.join(", ")}]` : ""})`, is: "thing" };
  }

  function args() {
    if (peek("string")) return [{ js: q(toks[p++].v), is: "string" }];
    if (take("{")) return [table()];
    need("(");
    const es = peek(")") ? [] : exprs(); need(")");
    return es;
  }

  function suffixed() {
    let e;
    if (take("(")) { e = one(expr()); need(")"); e = { js: `(${e.js})`, is: e.is, test: e.test }; }
    else e = variable(need("name").v);
    for (;;) {
      const at = e;
      if (take(".")) {
        const k = need("name").v;
        if (at.lib) { e = { js: `${at.js}.${k}` }; continue; }
        const o = one(at).js;
        e = { js: `get(${o}, ${q(k)})`, parts: [o, q(k)], to: (v) => `set(${o}, ${q(k)}, ${v})` };
      } else if (take("[")) {
        const o = one(at).js, k = one(expr()).js; need("]");
        e = { js: `get(${o}, ${k})`, parts: [o, k], to: (v) => `set(${o}, ${k}, ${v})` };
      } else if (take(":")) {
        const k = need("name").v, a = listed(args()), o = one(at).js;
        if (/^[\w$]+$/.test(o)) e = { js: `fn(${o}, ${q(k)})(${o}${a ? ", " + a : ""})`, is: "call" };
        else { const t = temp(); e = { js: `fn(${t} = ${o}, ${q(k)})(${t}${a ? ", " + a : ""})`, is: "call" }; }
      } else if (peek("(") || peek("{") || peek("string")) {
        if (peek("(") && toks[p].line !== toks[p - 1].line) return e; // a new statement that starts with a bracket
        const es = args(), a = listed(es);
        e = { js: `${one(at).js}(${a})`, is: "call" };
        if ((at.global === "ipairs" || at.global === "pairs") && es.length === 1) e.each = { how: at.global, of: one(es[0]).js };
        if (/^G\.math\./.test(at.js) || sums.has(at.js)) { e.is = "number"; e.call = true; }
      } else return e;
    }
  }

  function simple() {
    const t = toks[p];
    if (take("number")) return { js: String(t.v), is: "number" };
    if (take("string")) return { js: q(t.v), is: "string" };
    if (take("nil")) return { js: "undefined", is: "nil" };
    if (take("true")) return { js: "true", is: "bool" };
    if (take("false")) return { js: "false", is: "bool" };
    if (take("...")) { if (!fun.many) { p--; fail("... outside a function that has it"); } return { js: fun.many, is: "many" }; }
    if (take("{")) return table();
    if (take("function")) return func();
    return suffixed();
  }

  const ORDER = { or: 1, and: 2, "<": 3, ">": 3, "<=": 3, ">=": 3, "~=": 3, "==": 3, "..": 5, "+": 6, "-": 6, "*": 7, "/": 7, "%": 7, "^": 10 };
  const sure = (e) => e.is === "number" || e.is === "string" || e.is === "thing";
  function expr(least = 0) {
    let l;
    if (take("not")) { const e = expr(8); l = { js: `!${cond(e)}`, is: "bool" }; }
    else if (take("-")) l = { js: `(-${num(expr(8))})`, is: "number" };
    else if (take("#")) l = { js: `len(${num(expr(8))})`, is: "number" };
    else l = simple();
    for (;;) {
      const op = toks[p].t, rank = ORDER[op];
      if (!rank || rank <= least) return l;
      p++;
      const r = expr(op === ".." || op === "^" ? rank - 1 : rank);
      l = join(op, l, r);
    }
  }
  function join(op, l, r) {
    if (op === "and") {
      const a = one(l), b = one(r), test = `(${cond(a)} && ${cond(b)})`;
      if (a.is === "bool") return b.is === "bool" ? { js: test, is: "bool" } : { js: `(${a.js} ? ${b.js} : false)`, test, pick: sure(b) && [a.js, b] };
      if (sure(b)) { const t = temp(); return { js: `(is(${t} = ${a.js}) ? ${b.js} : ${t})`, test, pick: [cond(a), b] }; }
      const t = temp();
      return { js: `(is(${t} = ${a.js}) ? ${b.js} : ${t})`, test };
    }
    if (op === "or") {
      const a = one(l), b = one(r), test = `(${cond(a)} || ${cond(b)})`;
      if (a.pick) return { js: `(${a.pick[0]} ? ${a.pick[1].js} : ${b.js})`, is: a.pick[1].is === b.is ? b.is : sure(b) ? "thing" : undefined };
      if (a.is === "bool" && b.is === "bool") return { js: test, is: "bool" };
      const t = temp();
      return { js: `(is(${t} = ${a.js}) ? ${t} : ${b.js})`, test, is: sure(b) ? "thing" : undefined };
    }
    const a = num(l), b = num(r);
    if (op === "==") return { js: `(${a} === ${b})`, is: "bool" };
    if (op === "~=") return { js: `(${a} !== ${b})`, is: "bool" };
    if (ORDER[op] === 3) return { js: `(${a} ${op} ${b})`, is: "bool" };
    if (op === "..") return { js: `(${l.is === "string" ? a : `str(${a})`} + ${r.is === "string" ? b : `str(${b})`})`, is: "string" };
    if (op === "+") return { js: l.is === "number" && r.is === "number" ? `(${a} + ${b})` : `add(${a}, ${b})`, is: l.is === "number" && r.is === "number" ? "number" : "thing" };
    if (op === "%") return { js: `mod(${a}, ${b})`, is: "number" };
    if (op === "^") return { js: `pow(${a}, ${b})`, is: "number" };
    return { js: `(${a} ${op} ${b})`, is: "number" };
  }

  fun = { temps: [], many: null };
  const js = inScope(() => block("eof"));
  return `(G, L) => {\nconst { get, set, fn, add, mod, pow, str, is, all, first, ret, len, Table, Multi } = L;\n${fun.temps.length ? `let ${fun.temps.join(", ")};\n` : ""}${js}\n}`;
}
