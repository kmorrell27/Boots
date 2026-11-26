"""Reduce Seliel's rain and lightning sheets to Game Boy Color sprite limits.

The source sheets are 8 frames of 32x128, drawn at 63% alpha with 12 colors
(two families of drops, each a 6-step dark-to-light ramp). Every frame is
just frame 0 shifted down 16 px, so we keep only frame 0 and the Weather
node scrolls it.

The output is one 32x128 tile per layer with 3 opaque colors + transparent
(a GBC sprite palette): no alpha blending, no new colors. Both drop families
share the palette, but the lighter family is ramped one step brighter so the
two still read differently.

Usage (from the Godot/ folder):
    python3 tools/vfx/gbc_weather.py
"""
from PIL import Image

SRC_DIR = "data/vfx/20.07b - Weather Effects 2.0"
OUT_DIR = "data/vfx"
LAYERS = {"heavy": "rain_heavy.png", "light": "rain_light.png"}
W, H = 32, 128

# Which of the 3 output colors (0 dark, 1 mid, 2 light) each step of a
# family's 6-step ramp becomes, darkest step first.
RAMP_DARK_FAMILY = [0, 0, 0, 1, 1, 2]
RAMP_LIGHT_FAMILY = [0, 1, 1, 1, 2, 2]


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def reduce(name):
    src = Image.open(f"{SRC_DIR}/weather effects, rain {name} anim 32x128.png")
    frame = src.convert("RGBA").crop((0, 0, W, H))
    px = frame.load()
    colors = sorted({px[x, y][:3] for x in range(W) for y in range(H) if px[x, y][3]}, key=lum)
    assert len(colors) == 12, colors

    # Split into the two families: walk each 1 px column, collecting the
    # colors that appear together in one drop.
    families = []
    for x in range(W):
        drop = set()
        for y in range(H * 2):  # twice, so drops wrapping the bottom stay whole
            p = px[x, y % H]
            if p[3]:
                drop.add(p[:3])
            elif drop:
                fam = next((f for f in families if f & drop), None)
                if fam is not None:
                    fam |= drop
                else:
                    families.append(set(drop))
                drop = set()
    assert len(families) == 2 and all(len(f) == 6 for f in families), families
    dark_fam, light_fam = sorted((sorted(f, key=lum) for f in families), key=lambda f: lum(f[0]))

    # Palette: darkest step of the dark family, the middle of the whole ramp,
    # and the second-brightest step of the light family. Opaque drops read
    # much louder than the 63% alpha originals, so the very brightest tip
    # color is left out and the light color covers only the drops' ends.
    palette = [dark_fam[0], colors[len(colors) // 2 - 1], light_fam[-2]]
    mapping = {}
    for fam, ramp in ((dark_fam, RAMP_DARK_FAMILY), (light_fam, RAMP_LIGHT_FAMILY)):
        for c, i in zip(fam, ramp):
            mapping[c] = palette[i] + (255,)

    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    opx = out.load()
    for x in range(W):
        for y in range(H):
            if px[x, y][3]:
                opx[x, y] = mapping[px[x, y][:3]]
    out.save(f"{OUT_DIR}/{LAYERS[name]}")
    print(name, "->", LAYERS[name], palette)


for layer in LAYERS:
    reduce(layer)


# ---------- lightning ----------
# Two 32x128 bolts side by side, impact flare at the bottom. The source glow
# is a translucent pure blue; opaque, the faint outer haze (34, 27, 254) turns
# into a thick saturated outline, so it's dropped and the bolt keeps three
# steps: white core, pale blue, and the blue glow.
LIGHTNING_SRC = f"{SRC_DIR}/weather effects, lightning full 32x128.png"
LIGHTNING_OUT = f"{OUT_DIR}/lightning.png"
WHITE, PALE, BLUE = (250, 255, 255), (190, 210, 255), (86, 114, 255)
LIGHTNING_MAP = {
    (250, 255, 255): WHITE,
    (213, 228, 255): PALE,
    (190, 210, 255): PALE,
    (147, 181, 255): PALE,
    (86, 114, 255): BLUE,
    (70, 66, 251): BLUE,
    (34, 27, 254): None,
}

src = Image.open(LIGHTNING_SRC).convert("RGBA")
spx = src.load()
out = Image.new("RGBA", src.size, (0, 0, 0, 0))
opx = out.load()
for x in range(src.width):
    for y in range(src.height):
        p = spx[x, y]
        if p[3]:
            c = LIGHTNING_MAP[p[:3]]
            if c:
                opx[x, y] = c + (255,)
out.save(LIGHTNING_OUT)
print("lightning ->", LIGHTNING_OUT, [WHITE, PALE, BLUE])
