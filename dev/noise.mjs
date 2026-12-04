// Makes tindle.koplugin/app/art/grain: 64 x 64 bytes of evenly spread grain, so soft greys look
// like paper and never fall into bands. Run once: node dev/noise.mjs
import { writeFileSync } from "node:fs";
const N = 64, A = N * N, R = 6, s2 = 2 * 1.5 ** 2;
let seed = 7; const rnd = () => ((seed = (seed * 48271) % 2147483647) / 2147483647);
const kernel = []; for (let y = -R; y <= R; y++) for (let x = -R; x <= R; x++) kernel.push([x, y, Math.exp(-(x * x + y * y) / s2)]);
const on = new Uint8Array(A), e = new Float64Array(A), rank = new Int32Array(A);
const add = (i, k) => { const x = i % N, y = (i / N) | 0; on[i] = k > 0; for (const [dx, dy, w] of kernel) e[((y + dy + N) % N) * N + ((x + dx + N) % N)] += k * w; };
const pick = (want, best) => { let at = -1; for (let i = 0; i < A; i++) if (on[i] === want && (at < 0 || (best ? e[i] > e[at] : e[i] < e[at]))) at = i; return at; };
const start = A / 10 | 0; for (let n = 0; n < start;) { const i = (rnd() * A) | 0; if (!on[i]) { add(i, 1); n++; } }
for (;;) { const a = pick(1, true); add(a, -1); const b = pick(0, false); add(b, 1); if (a === b) break; }
const keep = on.slice(), was = e.slice();
for (let n = start - 1; n >= 0; n--) { const a = pick(1, true); add(a, -1); rank[a] = n; }
on.set(keep); e.set(was);
for (let n = start; n < A; n++) { const b = pick(0, false); add(b, 1); rank[b] = n; }
writeFileSync(new URL("../tindle.koplugin/app/art/grain", import.meta.url), Uint8Array.from(rank, (r) => (r * 256) / A));
