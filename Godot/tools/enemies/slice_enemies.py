#!/usr/bin/env python3
"""Cut the enemies out of data/actors/enemies/Sprites.png.

The sheet's first ten rows of 16x16 tiles hold the enemies: five color
variants (red, blue, green, orange, purple), each two rows tall, the rows
being two animation frames. Each enemy takes one to three columns.

For every enemy this writes data/actors/enemies/<name>/<name>.png: its
columns side by side, with the five color bands stacked 32 px apart (the
Enemy script's `palette` picks one; see core/enemy.gd). It also writes a
starting <name>.tscn, unless one is already there, so later edits made in
Godot are kept. Pass --scenes to rewrite the scenes anyway.

It also cuts the fireball (two frames) to data/actors/items/fireball.png.

Usage: python3 tools/enemies/slice_enemies.py [--scenes]
"""

import os
import sys

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
SHEET = os.path.join(ROOT, "data", "actors", "enemies", "Sprites.png")
OUT_DIR = os.path.join(ROOT, "data", "actors", "enemies")
TILE = 16
BANDS = 5
BAND_HEIGHT = 2 * TILE

ENEMY_SCRIPT = "res://core/enemy.gd"
BEHAVIOR = "res://data/actors/enemies/behaviors/%s.gd"

# Frames are (column within the enemy, row 0 or 1). An animation is
# (frames, fps, loop). Animations follow the Actor naming: a name plus
# Down/Up/Side, or a bare name for enemies drawn one way only.
def walk3(fps=6.0):
    return {
        "WalkDown": ([(0, 0), (0, 1)], fps, True),
        "WalkUp": ([(1, 0), (1, 1)], fps, True),
        "WalkSide": ([(2, 0), (2, 1)], fps, True),
    }


ENEMIES = {
    "slime": {
        "columns": [0],
        "script": BEHAVIOR % "hopper",
        "anims": {
            "Idle": ([(0, 0)], 1.0, True),
            "Crouch": ([(0, 1)], 1.0, True),
            "Jump": ([(0, 0)], 1.0, True),
        },
        "props": {"speed": 60.0, "hearts": 0.5},
    },
    "crab": {"columns": [2, 3, 4], "anims": walk3(),
             "props": {"speed": 30.0, "hearts": 1.0}},
    "burrower": {
        "columns": [5, 6],
        "script": BEHAVIOR % "burrower",
        "anims": {
            "Walk": ([(0, 0), (1, 0)], 6.0, True),
            "Underground": ([(0, 1)], 1.0, True),
            "Emerge": ([(0, 1), (1, 1)], 6.0, False),
            "Burrow": ([(1, 1), (0, 1)], 6.0, False),
        },
        "props": {"speed": 30.0, "hearts": 1.0},
    },
    "frog": {"columns": [7, 8, 9], "anims": walk3(),
             "props": {"speed": 40.0, "hearts": 1.0}},
    "brute": {"columns": [10, 11, 12], "anims": walk3(),
              "props": {"speed": 30.0, "hearts": 1.5, "damage": 1.0}},
    "knight": {"columns": [13, 14, 15], "anims": walk3(),
               "script": BEHAVIOR % "archer",
               "props": {"speed": 30.0, "hearts": 2.0, "damage": 1.0,
                         "wait_time": 1.0}},
    "wizard": {"columns": [16, 17, 18], "anims": walk3(),
               "props": {"speed": 30.0, "hearts": 1.0}},
    "skeleton": {"columns": [19, 20, 21], "anims": walk3(),
                 "props": {"speed": 30.0, "hearts": 1.0}},
    "ghoul": {
        "columns": [22, 23, 24],
        "script": BEHAVIOR % "riser",
        "anims": {
            "WalkDown": ([(0, 0), (0, 1)], 4.0, True),
            "WalkUp": ([(1, 0), (1, 1)], 4.0, True),
            "Rise": ([(2, 1), (2, 0)], 3.0, False),
        },
        "props": {"speed": 30.0, "hearts": 1.0},
    },
    "mummy": {
        "columns": [25, 26],
        "anims": {
            "WalkDown": ([(0, 0), (0, 1)], 4.0, True),
            "WalkUp": ([(1, 0), (1, 1)], 4.0, True),
        },
        "props": {"speed": 30.0, "hearts": 2.0, "damage": 1.0},
    },
    "ghost": {
        "columns": [27],
        "script": BEHAVIOR % "floater",
        "anims": {
            "Float": ([(0, 0)], 1.0, True),
            "Bite": ([(0, 0), (0, 1)], 4.0, True),
        },
        "props": {"speed": 18.0, "hearts": 1.0},
    },
    "bat": {
        "columns": [28, 29],
        "script": BEHAVIOR % "flutterer",
        "anims": {
            "Perch": ([(1, 0)], 1.0, True),
            "Fly": ([(0, 0), (0, 1)], 10.0, True),
        },
        "props": {"speed": 52.5, "hearts": 0.5},
    },
    "rat": {"columns": [30, 31, 32], "anims": walk3(8.0),
            "props": {"speed": 45.0, "hearts": 0.5}},
    "snake": {
        "columns": [33, 34, 35],
        "anims": {
            "WalkSide": ([(0, 0), (0, 1)], 6.0, True),
            "WalkDown": ([(1, 0), (1, 1)], 6.0, True),
            "WalkUp": ([(2, 0), (2, 1)], 6.0, True),
        },
        "props": {"speed": 30.0, "hearts": 0.5},
    },
    "spider": {
        "columns": [36],
        "script": BEHAVIOR % "hopper",
        "anims": {
            "Idle": ([(0, 0)], 1.0, True),
            "Crouch": ([(0, 0)], 1.0, True),
            "Jump": ([(0, 1)], 1.0, True),
        },
        "props": {"speed": 60.0, "hearts": 1.0},
    },
    "crow": {
        "columns": [37, 38],
        "script": BEHAVIOR % "diver",
        "anims": {
            "PerchSide": ([(0, 0)], 1.0, True),
            "FlySide": ([(1, 0), (1, 1)], 7.5, True),
        },
        "props": {"speed": 120.0, "hearts": 0.5},
    },
    "spitter": {
        "columns": [39, 40],
        "script": BEHAVIOR % "spitter",
        "anims": {
            "Surface": ([(0, 0), (1, 0)], 4.0, True),
            "Open": ([(0, 1), (1, 1)], 6.0, False),
        },
        "props": {"hearts": 1.0},
    },
    "mole": {
        "columns": [41, 42],
        "script": BEHAVIOR % "burrower",
        "anims": {
            "WalkSide": ([(0, 0), (0, 1)], 6.0, True),
            "Underground": ([(1, 1)], 1.0, True),
            "Emerge": ([(1, 1), (1, 0)], 6.0, False),
            "Burrow": ([(1, 0), (1, 1)], 6.0, False),
        },
        "props": {"speed": 30.0, "hearts": 1.0},
    },
    "slug": {"columns": [43],
             "anims": {"WalkSide": ([(0, 0), (0, 1)], 3.0, True)},
             "props": {"speed": 12.0, "hearts": 0.5, "side_faces_left": True}},
    "snail": {"columns": [44],
              "anims": {"WalkSide": ([(0, 0), (0, 1)], 3.0, True)},
              "props": {"speed": 10.0, "hearts": 1.0, "side_faces_left": True}},
}

# The fireball's two frames: the round orbs in the effects area, below the
# flames. Each is centered in a 16x16 frame.
FIREBALL_SEARCH = (32, 434, 64, 446)


def cut_enemy(sheet, columns):
    out = Image.new("RGBA", (len(columns) * TILE, BANDS * BAND_HEIGHT))
    for i, col in enumerate(columns):
        for band in range(BANDS):
            y = band * BAND_HEIGHT
            tile = sheet.crop((col * TILE, y, col * TILE + TILE, y + BAND_HEIGHT))
            out.paste(tile, (i * TILE, y))
    return out


def cut_fireball(sheet):
    x0, y0, x1, y1 = FIREBALL_SEARCH
    area = sheet.crop(FIREBALL_SEARCH)
    px = area.load()
    filled = [any(px[x, y][3] for y in range(area.height)) for x in range(area.width)]
    spans, start = [], None
    for x, f in enumerate(filled + [False]):
        if f and start is None:
            start = x
        elif not f and start is not None:
            spans.append((start, x))
            start = None
    if len(spans) != 2:
        sys.exit("fireball: expected 2 frames, found %d" % len(spans))
    out = Image.new("RGBA", (2 * TILE, TILE))
    for i, (a, b) in enumerate(spans):
        frame = area.crop((a, 0, b, area.height))
        bbox = frame.getbbox()
        frame = frame.crop(bbox)
        out.paste(frame, (i * TILE + (TILE - frame.width) // 2,
                          (TILE - frame.height) // 2))
    return out


def gd_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, str):
        return '"%s"' % v
    return str(v)


def write_scene(name, spec, path):
    script = spec.get("script", ENEMY_SCRIPT)
    texture = "res://data/actors/enemies/%s/%s.png" % (name, name)
    lines = ["[gd_scene format=3]", ""]
    lines.append('[ext_resource type="Script" path="%s" id="1_script"]' % script)
    lines.append('[ext_resource type="Texture2D" path="%s" id="2_sheet"]' % texture)
    lines.append("")

    atlas_ids = {}
    for frames, _fps, _loop in spec["anims"].values():
        for col, row in frames:
            if (col, row) in atlas_ids:
                continue
            sub_id = "AtlasTexture_%d_%d" % (col, row)
            atlas_ids[(col, row)] = sub_id
            lines.append('[sub_resource type="AtlasTexture" id="%s"]' % sub_id)
            lines.append('atlas = ExtResource("2_sheet")')
            lines.append("region = Rect2(%d, %d, 16, 16)" % (col * TILE, row * TILE))
            lines.append("")

    anim_blocks = []
    for anim, (frames, fps, loop) in spec["anims"].items():
        frame_list = ", ".join(
            '{\n"duration": 1.0,\n"texture": SubResource("%s")\n}' % atlas_ids[f]
            for f in frames)
        anim_blocks.append(
            '{\n"frames": [%s],\n"loop": %s,\n"name": &"%s",\n"speed": %s\n}'
            % (frame_list, gd_value(loop), anim, gd_value(float(fps))))
    lines.append('[sub_resource type="SpriteFrames" id="SpriteFrames_1"]')
    lines.append("animations = [%s]" % ", ".join(anim_blocks))
    lines.append("")
    lines.append('[sub_resource type="RectangleShape2D" id="RectangleShape2D_1"]')
    lines.append("size = Vector2(8, 8)")
    lines.append("")

    node_name = name.capitalize()
    lines.append('[node name="%s" type="CharacterBody2D"]' % node_name)
    lines.append("collision_layer = 5")
    lines.append("collision_mask = 3")
    lines.append("motion_mode = 1")
    lines.append('script = ExtResource("1_script")')
    lines.append('actor_type = "Enemy"')
    for key, value in spec.get("props", {}).items():
        lines.append("%s = %s" % (key, gd_value(value)))
    lines.append("")
    first = next(iter(spec["anims"]))
    lines.append('[node name="AnimatedSprite2D" type="AnimatedSprite2D" parent="."]')
    lines.append('sprite_frames = SubResource("SpriteFrames_1")')
    lines.append('animation = &"%s"' % first)
    lines.append('autoplay = "%s"' % first)
    lines.append("")
    lines.append('[node name="CollisionShape2D" type="CollisionShape2D" parent="."]')
    lines.append("rotation = 0.785398")
    lines.append('shape = SubResource("RectangleShape2D_1")')
    lines.append("")
    with open(path, "w") as f:
        f.write("\n".join(lines))


def main():
    rewrite_scenes = "--scenes" in sys.argv[1:]
    sheet = Image.open(SHEET).convert("RGBA")
    for name, spec in ENEMIES.items():
        folder = os.path.join(OUT_DIR, name)
        os.makedirs(folder, exist_ok=True)
        cut_enemy(sheet, spec["columns"]).save(os.path.join(folder, name + ".png"))
        scene = os.path.join(folder, name + ".tscn")
        if rewrite_scenes or not os.path.exists(scene):
            write_scene(name, spec, scene)
            print("wrote", os.path.relpath(scene, ROOT))
    fireball = os.path.join(ROOT, "data", "actors", "items", "fireball.png")
    cut_fireball(sheet).save(fireball)
    print("cut %d enemies and the fireball" % len(ENEMIES))


if __name__ == "__main__":
    main()
