"""Render a Tiled map with a given tileset image, for previewing reskins.

Assumes the map's first tileset (firstgid 1, 512 tiles) is the PixelPack sheet.

Usage (from the Godot/ folder):
    python3 tools/tileset/render_map.py "Boots/Dungeon 1.tmx" \
        data/maps/PixelPackTOPDOWN8BIT_Ship.png preview.png
"""
import re, sys
from PIL import Image
tmx, png, out = sys.argv[1:4]
t = open(tmx).read()
mw = int(re.search(r'<map [^>]*\swidth="(\d+)"', t).group(1)); mh = int(re.search(r'<map [^>]*\sheight="(\d+)"', t).group(1))
sheet = Image.open(png).convert("RGBA"); cols = sheet.size[0] // 16
img = Image.new("RGBA", (mw * 16, mh * 16), (0, 0, 0, 255))
for d in re.findall(r'<data encoding="csv">(.*?)</data>', t, re.S):
    g = [int(v) for v in d.replace("\n", "").split(",") if v.strip()]
    for i, v in enumerate(g):
        v &= 0x1FFFFFFF
        if 1 <= v <= 512:
            i0 = v - 1; tile = sheet.crop(((i0 % cols) * 16, (i0 // cols) * 16, (i0 % cols) * 16 + 16, (i0 // cols) * 16 + 16))
            img.alpha_composite(tile, ((i % mw) * 16, (i // mw) * 16))
img.save(out)
