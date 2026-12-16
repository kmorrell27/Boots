# Boots

Since the age of myths, history has repeated: A great evil rises and a hero
armed with the legendary sword strikes him down. But one day the hero fails.
The populace prays to the gods for help and resigns themselves to the rule of
darkness, but a group of kids refuses to accept that. They sneak into a museum
honoring the hero to take the legendary sword for themselves. They are not
chosen by fate, don't have any magic, but refuse to let the world fall to ruin.

Boots (better name to come) is a top-down action-adventure in the style of the
Game Boy Zelda games, specifically Link's Awakening. There will be a massive
overworld, intricate dungeons, monsters to fight, and puzzles to solve.

Very much a work in progress!

| | |
|---|---|
| ![Hitting an Octorok with the sword](Godot/docs/screenshots/sword.png) | ![A bomb going off between two enemies](Godot/docs/screenshots/bomb.png) |
| ![Firing an arrow at a spider](Godot/docs/screenshots/bow.png) | ![The old man asking "Shall I show you something?"](Godot/docs/screenshots/old_man.png) |
| ![A pond in the rain](Godot/docs/screenshots/overworld_pond.png) | ![A graveyard lit by lightning](Godot/docs/screenshots/overworld_graveyard.png) |

## What it's like

- **No inventory juggling.** Every item has its own button. No pausing to equip
items.
- **Room-by-room dungeons.** The camera scrolls between single-screen rooms.
  Clear a room of enemies and a key might drop, which opens a locked door.
- **Lots of monsters.** Around 20 kinds so far with distinct behavior.
- **Weather.** Borrowing a bit more from Link to the Past, I have stormy
behavior to set the mood.
- **Characters and cutscenes.** Talk to people, answer their questions and
  follow them around.

## Controls

| Key | Action |
|---|---|
| Arrow keys | Move (double-tap the way you're facing to roll) |
| `X` | Talk, lift, throw, or drop a bomb |
| `Z` | Jump (feather) |
| `A` | Sword (hold, then release, for a spin attack) |
| `S` | Bow (release to fire) |
| `D` | Run (hold; boots) |
| `C` | Shield (hold) |
| `Esc` | Back to the map picker |

## Running it

1. Install [Godot 4.7](https://godotengine.org/download)
2. Import `Godot/project.godot` in the project manager.
3. Press F5, choose a map with the arrow keys and press `X`.

## What's in this repo

| Folder | Contents |
|---|---|
| `Godot/` | The current game |
| `Godot/core/` | Engine-level code: maps, camera, actors, dialog, cutscenes, weather |
| `Godot/data/` | Game content: player, enemies, items, objects, maps, sounds |
| `Godot/Boots/` | Source maps and tilesets for the [Tiled](https://www.mapeditor.org/) editor |
| `Godot/docs/` | Design brainstorming and notes on how Link's Awakening works |
| `Godot/tools/` | Python scripts for preparing art |
| `Assets/` | Art packs and source files |
| `Game Maker/`, `Unity/` | Earlier versions in other engines |
