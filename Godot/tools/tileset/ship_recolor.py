"""Turn the dungeon block (rows 15-18) of the GBC tileset into a weathered wooden ship.

1. Palette-swap each color family onto a weathered-wood ramp (brightness order kept).
2. Repaint the woven floor tiles as horizontal deck planks.

Usage (from the Godot/ folder), run on the GBC sheet:
    python3 tools/tileset/ship_recolor.py data/maps/PixelPackTOPDOWN8BIT_GBC.png \
        data/maps/PixelPackTOPDOWN8BIT_Ship.png

Tweak the colors in FAMILIES / SEAM..LIGHT, and the board layouts in PLANKS.
"""
import sys
from collections import Counter
from PIL import Image

SRC, DST = sys.argv[1], sys.argv[2]
ROW0, ROW1 = 15, 19  # tile rows to recolor (exclusive end)
T = 16
COLS = 16
BLACK = (0, 0, 0)

def lum(c):
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]

# ---------- deck plank colors (4 max per tile) ----------
SEAM = (50, 42, 38)     # gaps between boards
GRAIN = (92, 82, 72)    # grain streaks / knots
BASE = (124, 112, 96)   # board surface
LIGHT = (164, 152, 130) # sun-bleached top edge of each board

# ---------- palette swap ----------
FAMILIES = {
    "wall": {  # maroon / peach brick -> darker, warmer weathered hull wood
        "src": [(36, 20, 44), (59, 6, 58), (69, 12, 40), (57, 41, 70), (105, 23, 73),
                (143, 87, 101), (207, 150, 140), (240, 194, 151)],
        "ramp": [(24, 19, 17), (38, 29, 25), (50, 38, 32), (62, 50, 42), (80, 62, 50),
                 (110, 90, 72), (150, 130, 104), (190, 174, 146)],
    },
    "floor": {  # teal / green -> grey deck wood (same ramp as the planks)
        "src": [(21, 60, 74), (44, 100, 94), (16, 144, 142), (66, 144, 88), (40, 192, 116)],
        "ramp": [SEAM, GRAIN, BASE, (136, 124, 106), LIGHT],
    },
    "blue": {  # dark blue room -> tarred, waterlogged hold planks
        "src": [(5, 33, 55), (19, 34, 67), (26, 70, 107), (20, 68, 145), (91, 83, 125)],
        "ramp": [(18, 18, 20), (28, 27, 29), (42, 40, 40), (58, 55, 52), (86, 82, 76)],
    },
    "moss": {  # moss / vines -> frayed rope
        "src": [(119, 176, 42), (198, 216, 49)],
        "ramp": [(138, 122, 86), (186, 170, 128)],
    },
}
FLOOR_SRC = set(FAMILIES["floor"]["src"])

cmap = {}
for name, fam in FAMILIES.items():
    src = sorted(fam["src"], key=lum)
    assert len(src) == len(fam["ramp"]), name
    cmap.update(zip(src, fam["ramp"]))

# ---------- plank pattern ----------
# Boards are 4px tall: row 0 bleached edge, rows 1-2 surface, row 3 gap.
# joints[k] = x of the butt joint in board k (None = board runs through); grain[k] = (row, x0, x1) streaks.
def plank_tile(joints, grain, knots=()):
    t = [[BASE] * T for _ in range(T)]
    for y in range(T):
        k, r = divmod(y, 4)
        for x in range(T):
            if r == 3:
                t[y][x] = SEAM
            elif joints[k] is not None and x == joints[k] % T:
                t[y][x] = SEAM
            elif r == 0:
                t[y][x] = LIGHT
        for (gr, x0, x1) in grain[k]:
            if r == gr:
                for x in range(x0, x1):
                    if t[y][x % T] == BASE:
                        t[y][x % T] = GRAIN
    for (x, y) in knots:
        t[y][x] = GRAIN
    return t

PLANKS = {
    257: plank_tile([None, 12, None, 4],
                    [[(1, 8, 12)], [(2, 1, 6), (1, 15, 19)], [(1, 11, 15)], [(2, 4, 8), (1, 12, 14)]]),
    292: plank_tile([7, None, None, 14],
                    [[(2, 1, 4), (1, 13, 15)], [(1, 6, 11)], [(2, 2, 7)], [(1, 9, 13)]], knots=[(5, 6)]),
    293: plank_tile([None, 3, 10, None],
                    [[(1, 4, 8)], [(2, 11, 15)], [(1, 8, 12), (2, 14, 17)], [(2, 2, 6)]], knots=[(11, 13)]),
}
PARTIAL = (267, 268, 283, 284)  # pit tiles: plank only the floor part
PLANK_FOR_PARTIAL = PLANKS[257]

# ---------- apply ----------
src_im = Image.open(SRC).convert("RGBA")
im = src_im.copy()
spx, px = src_im.load(), im.load()
W = im.size[0]

unmapped = Counter()
for y in range(ROW0 * T, ROW1 * T):
    for x in range(W):
        p = px[x, y]
        if p[3] == 0:
            continue
        if p[:3] in cmap:
            px[x, y] = cmap[p[:3]] + (255,)
        else:
            unmapped[p[:3]] += 1

def tile_origin(t):
    return (t % COLS) * T, (t // COLS) * T

for t, pat in PLANKS.items():
    ox, oy = tile_origin(t)
    for y in range(T):
        for x in range(T):
            px[ox + x, oy + y] = pat[y][x] + (255,)

for t in PARTIAL:
    ox, oy = tile_origin(t)
    for y in range(T):
        for x in range(T):
            if spx[ox + x, oy + y][:3] not in FLOOR_SRC:
                continue
            near_hole = any(
                0 <= x + dx < T and 0 <= y + dy < T and spx[ox + x + dx, oy + y + dy][:3] == BLACK
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            c = SEAM if near_hole else PLANK_FOR_PARTIAL[y][x]
            if c == GRAIN:  # keep pit tiles at 4 colors: black + seam/base/light
                c = BASE
            px[ox + x, oy + y] = c + (255,)

im.save(DST)
print("left unchanged:", unmapped.most_common())

for ty in range(ROW0, ROW1):
    for tx in range(W // T):
        box = (tx * T, ty * T, tx * T + T, ty * T + T)
        n = len(set(im.crop(box).get_flattened_data()))
        if n > 4:
            print(f"tile {ty * COLS + tx}: {n} colors (over limit)")
