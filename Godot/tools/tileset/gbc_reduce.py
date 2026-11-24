"""Reduce a 16x16 tileset to <=4 colors per tile (Game Boy Color style).

Each tile keeps 4 of its own colors (no new colors are invented), chosen to
minimize visible change, then adjusted so neighboring tiles - on the sheet and
in the given Tiled maps - map shared colors the same way and keep seams matching.

Usage:
    python3 gbc_reduce.py SRC_PNG DST_PNG [MAP.tmx ...]

Example (from the Godot/ folder):
    python3 tools/tileset/gbc_reduce.py data/maps/PixelPackTOPDOWN8BIT.png \
        data/maps/PixelPackTOPDOWN8BIT_GBC.png "Boots/Dungeon 1.tmx"
"""
import sys, re, itertools
from collections import Counter, defaultdict
from PIL import Image

SRC, DST = sys.argv[1], sys.argv[2]
MAPS = sys.argv[3:]
T = 16
K = 4                # max colors per tile
MAX_CANDS = 250      # candidate palettes kept per tile for the consistency pass
LAMBDA = 0.6         # weight of neighbor-consistency vs. own error
L_W = 4.0            # lightness weight in color distance (GB palettes are light->dark ramps)
EDGE_W = 0.5         # penalty for merging two colors that touch inside a tile (lost detail)
TILESET = "PixelPackTOPDOWN8BIT"  # maps reference this tileset (or a _GBC/_Ship copy of it)
TRANSPARENT = (0, 0, 0, 0)

im = Image.open(SRC).convert("RGBA")
W, H = im.size
px = im.load()
cols = W // T
ntiles = cols * (H // T)

# ---------- hand touch-ups applied to the source before reducing ----------
def remove_tree_shadow():
    """Top-row tree (tiles 9-10 / 25-26): drop its shadow so the ground matches the
    other sand tiles. Shadow outside the outline -> sand, the underside inside the
    outline -> the tree's dark teal, yellow-green highlights -> mid green."""
    SAND, DARK, MID, YG = (248, 255, 184, 255), (21, 60, 74, 255), (66, 144, 88, 255), (198, 216, 49, 255)
    shadow = {(245, 161, 93, 255), (255, 207, 142, 255), (189, 64, 53, 255),
              (237, 123, 57, 255), (255, 184, 74, 255)}
    X0, Y0, X1, Y1 = 144, 0, 176, 32
    # flood fill from the block border through sand/shadow = "outside the tree"
    outside, stack = set(), [(x, y) for x in range(X0, X1) for y in range(Y0, Y1)
                             if x in (X0, X1 - 1) or y in (Y0, Y1 - 1)]
    while stack:
        x, y = stack.pop()
        if not (X0 <= x < X1 and Y0 <= y < Y1) or (x, y) in outside:
            continue
        if px[x, y] != SAND and px[x, y] not in shadow:
            continue
        outside.add((x, y))
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    for x in range(X0, X1):
        for y in range(Y0, Y1):
            p = px[x, y]
            if p in shadow:
                px[x, y] = SAND if (x, y) in outside else DARK
            elif p == YG:
                px[x, y] = MID

if (W, H) == (256, 512):  # only for the PixelPack sheet
    remove_tree_shadow()

# ---------- color space ----------
def _lin(c):
    c /= 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def _f(t):
    return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116

lab_cache = {}
def lab(c):
    if c in lab_cache:
        return lab_cache[c]
    r, g, b = (_lin(v) for v in c[:3])
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    fx, fy, fz = _f(x), _f(y), _f(z)
    v = (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    lab_cache[c] = v
    return v

dcache = {}
def d2(a, b):
    if a == b:
        return 0.0
    k = (a, b) if a < b else (b, a)
    v = dcache.get(k)
    if v is None:
        if (a[3] == 0) != (b[3] == 0):
            v = 1e6  # never merge transparent with opaque
        else:
            la, lb = lab(a), lab(b)
            v = L_W * (la[0] - lb[0]) ** 2 + (la[1] - lb[1]) ** 2 + (la[2] - lb[2]) ** 2
        dcache[k] = v
    return v

# ---------- tiles ----------
def tile_pixels(t):
    tx, ty = (t % cols) * T, (t // cols) * T
    out = []
    for y in range(T):
        row = []
        for x in range(T):
            p = px[tx + x, ty + y]
            row.append(p if p[3] > 0 else TRANSPARENT)
        out.append(row)
    return out

tiles = [tile_pixels(t) for t in range(ntiles)]
hists = [Counter(c for row in tl for c in row) for tl in tiles]

def mapping(hist, pal):
    return {c: min(pal, key=lambda p: d2(c, p)) for c in hist}

def adj_pairs(tl):
    pc = Counter()
    for y in range(T):
        for x in range(T):
            a = tl[y][x]
            for b in ((tl[y][x + 1],) if x + 1 < T else ()) + ((tl[y + 1][x],) if y + 1 < T else ()):
                if a != b:
                    pc[(a, b) if a < b else (b, a)] += 1
    return pc

pairs = [adj_pairs(tl) for tl in tiles]

def own_error(hist, m, t):
    e = sum(n * d2(c, m[c]) for c, n in hist.items())
    for (a, b), n in pairs[t].items():
        if m[a] == m[b]:
            e += EDGE_W * n * d2(a, b)
    return e

# candidates per tile: (palette, mapping, own_error), sorted by error
cands = []
for t in range(ntiles):
    h = hists[t]
    colors = list(h)
    if len(colors) <= K:
        pal = tuple(colors)
        cands.append([(pal, {c: c for c in colors}, 0.0)])
        continue
    lst = []
    for pal in itertools.combinations(colors, K):
        m = mapping(h, pal)
        lst.append((pal, m, own_error(h, m, t)))
    lst.sort(key=lambda x: x[2])
    cands.append(lst[:MAX_CANDS])

# ---------- adjacency ----------
# edge[(a, b, dir)] = weight ; dir 'h' means a is left of b, 'v' means a is above b
adj = defaultdict(float)
for t in range(ntiles):
    if t % cols < cols - 1:
        adj[(t, t + 1, "h")] += 1.0
    if t + cols < ntiles:
        adj[(t, t + cols, "v")] += 1.0

FLIP = 0x1FFFFFFF
for path in MAPS:
    txt = open(path).read()
    m = re.search(r'<tileset firstgid="(\d+)" source="' + TILESET + r'(?:_\w+)?\.tsx"', txt)
    if not m:
        print(f"{path}: doesn't use {TILESET}, skipped")
        continue
    first = int(m.group(1))
    mw = int(re.search(r'<map [^>]*\swidth="(\d+)"', txt).group(1))
    counts = Counter()
    for data in re.findall(r'<data encoding="csv">(.*?)</data>', txt, re.S):
        g = [int(v) & FLIP for v in data.replace("\n", "").split(",") if v.strip()]
        loc = [v - first if first <= v < first + ntiles else -1 for v in g]
        for i, a in enumerate(loc):
            if a < 0:
                continue
            if (i + 1) % mw and i + 1 < len(loc) and loc[i + 1] >= 0 and loc[i + 1] != a:
                counts[(a, loc[i + 1], "h")] += 1
            if i + mw < len(loc) and loc[i + mw] >= 0 and loc[i + mw] != a:
                counts[(a, loc[i + mw], "v")] += 1
    for k, n in counts.items():
        adj[k] += 1.0 + min(n, 20) / 10.0   # real map neighbors count up to 3x a sheet neighbor
    print(f"{path}: {len(counts)} distinct neighbor pairs")

neighbors = defaultdict(list)  # t -> [(other, dir, t_is_first, weight)]
for (a, b, d), w in adj.items():
    if a == b:
        continue
    neighbors[a].append((b, d, True, w))
    neighbors[b].append((a, d, False, w))

def edge(t, side):
    tl = tiles[t]
    if side == "R": return [tl[y][T - 1] for y in range(T)]
    if side == "L": return [tl[y][0] for y in range(T)]
    if side == "B": return tl[T - 1]
    return tl[0]

def pair_cost(a, ma, b, mb, d, a_first):
    """Consistency penalty between tile a (mapping ma) and tile b (mapping mb)."""
    # 1) shared original colors should become the same output color
    ha, hb = hists[a], hists[b]
    cost = 0.0
    for c in ha:
        if c in hb:
            cost += min(ha[c], hb[c]) * d2(ma[c], mb[c]) * 0.5
    # 2) seam: preserve the original contrast across the shared edge
    if a_first:
        ea, eb = edge(a, "R" if d == "h" else "B"), edge(b, "L" if d == "h" else "T")
    else:
        ea, eb = edge(a, "L" if d == "h" else "T"), edge(b, "R" if d == "h" else "B")
    for ca, cb in zip(ea, eb):
        orig = d2(ca, cb) ** 0.5
        new = d2(ma[ca], mb[cb]) ** 0.5
        cost += 4 * (orig - new) ** 2
    return cost

# ---------- iterated conditional modes ----------
choice = [0] * ntiles
for it in range(12):
    changed = 0
    for t in range(ntiles):
        if len(cands[t]) == 1:
            continue
        best_i, best_c = None, None
        for i, (pal, m, err) in enumerate(cands[t]):
            if best_c is not None and err >= best_c:
                break  # sorted by err; nothing later can win
            c = err
            for (o, d, first, w) in neighbors[t]:
                c += LAMBDA * w * pair_cost(t, m, o, cands[o][choice[o]][1], d, first)
                if c >= (best_c if best_c is not None else float("inf")):
                    break
            if best_c is None or c < best_c:
                best_i, best_c = i, c
        if best_i != choice[t]:
            choice[t] = best_i
            changed += 1
    print(f"pass {it}: {changed} tiles changed")
    if not changed:
        break

# ---------- write ----------
out = im.copy()
op = out.load()
tot_err = 0.0
for t in range(ntiles):
    m = cands[t][choice[t]][1]
    tot_err += cands[t][choice[t]][2]
    tx, ty = (t % cols) * T, (t // cols) * T
    for y in range(T):
        for x in range(T):
            op[tx + x, ty + y] = m[tiles[t][y][x]]
out.save(DST)

# verify
o = Image.open(DST).convert("RGBA").load()
worst = max(len({o[(t % cols) * T + x, (t // cols) * T + y] for x in range(T) for y in range(T)})
            for t in range(ntiles))
print("max colors per tile in output:", worst)
print("changed tiles:", sum(1 for t in range(ntiles) if len(hists[t]) > K))
print("mean per-pixel dE:", (tot_err / (W * H)) ** 0.5)
