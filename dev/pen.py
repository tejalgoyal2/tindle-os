"""Makes website/public/pen-set.js: the hand-drawn things on the pen wallpapers, from three collections that are free to use.

  uv run --no-project --with pyarrow --with svgelements python dev/pen.py FOLDER

FOLDER holds them as their makers packed them: `open` and `peeps` (react-open-doodles and react-peeps from npm)
and the two .parquet files of kmewhort/tu-berlin-svgs. They are read as text; nothing in
them is run. What to take is in dev/pen.json.
"""
import glob, json, math, os, re, sys
import pyarrow.parquet as pq
from svgelements import Arc, Close, Line, Matrix, Move, Path

HERE = os.path.dirname(os.path.abspath(__file__))
FOLDER, WANT = sys.argv[1], json.load(open(HERE + "/pen.json"))

# React.createElement("g", {...}, ...) as a plain tree.
TOKEN = re.compile(r'''\s*(?:(?P<str>"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*')|(?P<num>-?\d+(?:\.\d+)?)|(?P<id>[A-Za-z_$][\w$.]*)|(?P<p>\|\||[(){}\[\],:+?]))''')
class Reader:
    def __init__(self, text, at): self.text, self.at = text, at
    def next(self):
        m = TOKEN.match(self.text, self.at)
        self.at = m.end()
        return m.lastgroup, m.group(m.lastgroup)
    def peek(self):
        at, token = self.at, self.next()
        self.at = at
        return token[1]
    def value(self):
        kind, v = self.next()
        if kind == "str": out = v[1:-1]
        elif kind == "num": out = v
        elif v == "{":
            out = {}
            while self.peek() != "}":
                name = self.next()[1].strip("\"'"); self.next(); out[name] = self.value()
                if self.peek() == ",": self.next()
            self.next()
        elif v.endswith("createElement"):
            self.next(); name = self.value(); props, kids = {}, []
            if self.peek() == ",": self.next(); props = self.value()
            while self.peek() == ",": self.next(); kids.append(self.value())
            self.next(); out = (name, props if isinstance(props, dict) else {}, kids)
        else: out = "$" + v
        while self.peek() in ("+", "||"):
            sign, more = self.next()[1], self.value()
            if sign == "+": out = str(out) + str(more)
        return out
def tree(text, at=0): return Reader(text, re.compile(r"[\w$.]*createElement\(").search(text, at).start()).value()

def thin(p, much):
    """Leaves out the points a line doesn't need."""
    if len(p) < 3: return p
    keep, todo = {0, len(p) - 1}, [(0, len(p) - 1)]
    while todo:
        a, b = todo.pop(); (ax, ay), (bx, by) = p[a], p[b]; far, at, long = 0, None, math.hypot(bx - ax, by - ay)
        for i in range(a + 1, b):
            d = abs((bx - ax) * (ay - p[i][1]) - (ax - p[i][0]) * (by - ay)) / long if long > 1e-6 else math.dist(p[i], p[a])
            if d > far: far, at = d, i
        if far > much: keep.add(at); todo += [(a, at), (at, b)]
    return [p[i] for i in sorted(keep)]

LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
def number(n):
    n = (-n << 1) | 1 if n < 0 else n << 1; out = ""
    while True:
        n, d = n >> 5, n & 31
        out += LETTERS[d | 32 if n else d]
        if not n: return out
def line(p):
    """Steps from point to point, written the way source maps write them."""
    out, x, y = "", 0, 0
    for a, b in p:
        a, b = round(a), round(b)
        if out and a == x and b == y: continue
        out += number(a - x) + number(b - y); x, y = a, b
    return out

def outline(d, place, much):
    """A filled shape as rings of points."""
    rings, now = [], []
    for s in abs(Path(d) * place):
        if isinstance(s, Move):
            if len(now) > 2: rings.append(now)
            now = [(s.end.x, s.end.y)]
        elif isinstance(s, (Line, Close)):
            if s.end is not None: now.append((s.end.x, s.end.y))
        else:
            ends = [s.start, *(getattr(s, c) for c in ("control", "control1", "control2") if hasattr(s, c)), s.end]
            n = max(3, min(24, int(sum(abs(b - a) for a, b in zip(ends, ends[1:])) / 5) + 2)); now += [(q.x, q.y) for q in (s.point(i / n) for i in range(1, n + 1))]
    if len(now) > 2: rings.append(now)
    return [thin(r, much) for r in rings if max(x for x, _ in r) - min(x for x, _ in r) > 1.5 or max(y for _, y in r) - min(y for _, y in r) > 1.5]

def shapes(node, colour, place=None, out=None):
    """Every filled shape in a tree: black or white, back to front."""
    place, out = place or Matrix(), [] if out is None else out
    if not isinstance(node, tuple): return out
    name, a, kids = node
    if name in ("defs", "mask", "clipPath"): return out
    if isinstance(a.get("transform"), str): place = Matrix(a["transform"]) * place
    fill = colour(a["fill"]) if isinstance(a.get("fill"), str) else None
    if fill: colour = lambda v, was=colour, mine=fill: was(v)
    if name == "path" and isinstance(a.get("d"), str):
        ink = fill or out_fill[-1]
        if ink != "none": out.append((ink, outline(a["d"], place, 0.55)))
    out_fill.append(fill or out_fill[-1])
    for k in kids: shapes(k, colour, place, out)
    out_fill.pop()
    return out
out_fill = ["b"]

def packed(parts, move=(0, 0)): return " ".join(ink + ",".join(line([(x + move[0], y + move[1]) for x, y in r]) for r in rings) for ink, rings in parts if rings)
def boxed(parts):
    p = [q for _, rings in parts for r in rings for q in r]; l, t = min(x for x, _ in p), min(y for _, y in p)
    return packed(parts, (-l, -t))

out = {"people": [], "parts": {}, "things": {}}
# Open Doodles: whole people.
text = open(FOLDER + "/open/package/dist/index.es.js").read()
ink = lambda v: "w" if "accent" in v else "b" if "ink" in v else "none" if v == "none" else "b"
for name in WANT["open"]: out["people"].append(boxed(shapes(tree(text, text.index(f"var {name}Doodle = function")), ink)))
# Open Peeps: heads, faces and clothes that fit together.
tone = lambda v: "none" if v == "none" else "b" if "stroke" in v.lower() else "w"
for part, names in WANT["peeps"].items():
    out["parts"][part] = {n: packed(shapes(tree(open(f"{FOLDER}/peeps/package/lib/peeps/{part if part in ('hair', 'face') else 'pose/' + part}/{n}.js").read()), tone)) for n in names}
# "How do humans sketch objects?": strokes, in the order they were made.
labels, numbers = WANT["labels"], re.compile(r"-?\d+(?:\.\d+)?"); all = {}
for f in sorted(glob.glob(FOLDER + "/*.parquet")):
    for row in pq.read_table(f).to_pylist(): all.setdefault(labels[row["label"]], []).append(row["svg"])
def strokes(svg):
    found = []
    for d in re.findall(r'<path[^>]* d="([^"]+)"', svg):
        n = [float(x) for x in numbers.findall(d)]; p = list(zip(n[::2], n[1::2]))
        if len(p) < 2: continue
        q = [p[0]]
        for i in range(1, len(p) - 2, 3):
            a, b, c, e = q[-1], p[i], p[i + 1], p[i + 2]; k = max(2, min(12, int(math.dist(a, e) / 6)))
            q += [tuple((1 - t) ** 3 * a[z] + 3 * (1 - t) ** 2 * t * b[z] + 3 * (1 - t) * t * t * c[z] + t ** 3 * e[z] for z in (0, 1)) for t in (j / k for j in range(1, k + 1))]
        found.append(q)
    x, y = [a for s in found for a, _ in s], [b for s in found for _, b in s]; l, t = min(x), min(y); k = 400 / max(max(x) - l, max(y) - t, 1)
    return [[((a - l) * k, (b - t) * k) for a, b in s] for s in found]
for theme, kinds in WANT["sketches"].items():
    for kind, which in kinds.items():
        for i in which: out["things"].setdefault(theme, {}).setdefault(kind, []).append("s" + ",".join(line(thin(s, 0.9)) for s in strokes(all[kind][i])))

NOTE = """// Made by dev/pen.py from drawings their makers gave away. Every drawing is a list of parts: b black, w white, s a pen stroke.
// People: Open Doodles and Open Peeps by Pablo Stanley (CC0), opendoodles.com and openpeeps.com
// Animals, plants and things: from "How Do Humans Sketch Objects?" by Mathias Eitz, James Hays and Marc Alexa,
// SIGGRAPH 2012 (CC BY 4.0, creativecommons.org/licenses/by/4.0), picked, smoothed and inked again
"""
with open(HERE + "/../website/public/pen-set.js", "w") as f: f.write(NOTE + "export default " + json.dumps(out, separators=(",", ":")) + ";\n")
print({k: sum(map(len, v.values())) for k, v in out["things"].items()}, len(out["people"]), {k: len(v) for k, v in out["parts"].items()}, os.path.getsize(HERE + "/../website/public/pen-set.js") // 1024, "KB")
