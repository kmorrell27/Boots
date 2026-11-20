# Link's Awakening reference

Notes from reading the Link's Awakening DX disassembly, used to match the
game's feel. Source: https://github.com/zladx/LADX-Disassembly (read November
2026). Labels below are from that repo and can be found with
`grep -rn "^LabelName" src/code`.

## Units

- The game runs at 60 frames per second.
- Speeds are in **1/16 px per frame**: `$10` = 1 px/frame = 60 px/s.
- To convert to Godot px/s: `value / 16 * 60`.
- Gravity converts to px/s²: `value / 16 * 60 * 60`.
- Speed values are signed bytes: `$E8` = -24, `$D0` = -48.
- Direction order in tables: right, left, up, down (`constants/directions.asm`).
- Height off the ground is a separate Z axis (`wEntitiesPosZTable`). Walls are
  always checked at ground position, whatever the height.

## Throwing (Link)

`src/code/bank14.asm`, routine around `func_014_53A3`. Speeds come from three
tables indexed by direction. Bombs use entries 4–7; everything else uses 0–3.

| Table | Meaning | Bombs | Pots, rocks |
|---|---|---|---|
| `Data_014_5313` | X speed | `$18` = 1.5 px/frame | `$30` = 3 px/frame |
| `Data_014_5323` | Y speed | ±`$18` | ±`$30` |
| `Data_014_5333` | Z (upward) speed | `$10` = 1 px/frame | `$04` = 0.25 px/frame |

Throwing a bomb also sets its fuse countdown to `$A0`. Bombs explode when the
countdown drops below `$18`, so a thrown bomb goes off 136 frames (~2.27s)
later.

## Lifting

- **`EntityGetLiftedUp`** (`entities/bank3.asm`): Link must be touching the
  object and press the button the item is equipped to (A or B).
- **`EntityLiftedHandler`** (`entities/bank3.asm`): the lift is animated in
  steps, timed by `Data_003_56EE`. For bombs that's 1, then 4, then 4 frames.
- **Lift positions** come from tables `Data_003_5701` (X), `Data_003_5711` (Y)
  and `Data_003_5721` (Z):
  1. in front of Link on the ground
  2. 8 px forward and 8 px up
  3. overhead, Z = `$0E` (14 px)

## Gravity and bouncing

**`func_003_6B7B`** (`entities/bank3.asm`): every frame, the position moves by
the speed, then Z speed decreases by `2` (0.125 px/frame², 450 px/s²).

**`BouncingEntityPhysics`** (`entities/bank3.asm`) handles reaching the ground
(Z < 0):
- The new Z speed is half the falling speed, pointing up (`sra` then `cpl`).
- If that's at least `7` (7/16 px/frame), the object bounces, playing
  `JINGLE_BUMP` for bombs.
- Otherwise X, Y and Z speeds are all set to 0 and the object stops.
- On each bounce X and Y speeds halve, and a result of -1 rounds to 0.

## Hitting walls

**`EntityBounceOffWallX` / `EntityBounceOffWallY`** (`entities/03_arrow.asm`)
negate the speed on the axis that hit and shift it right 3 times, so it
becomes **−1/8 of the speed**.

A bomb thrown at a wall therefore stops at it, drifts back 1–2 px, and keeps
hopping in place until it settles. Bombs call this from
`BombEntityHandler.BounceOffWalls`, and any thrown entity does through
`EntityThrownHandler`.

## Pots, rocks, bushes, skulls

**`LiftableRockEntityHandler`** (`entities/03_liftable_rock.asm`):
- The object smashes as soon as Z reaches 0 or it touches a wall. It never
  bounces.
- The smash animation lasts 15 frames for pots and 31 for bushes.
- Pots play `NOISE_SFX_POT_SMASHED` and bushes `NOISE_SFX_CUT_GRASS`.
- A smashed object can sometimes drop a fairy.
- Thrown objects damage enemies (`DAMAGE_TYPE_THROW_AT`).

## Bomb entity

**`BombEntityHandler`** (`entities/03_bomb.asm`):
- The bomb is removed if it leaves the screen.
- It explodes when the fuse countdown drops below `$18`.
- It starts flashing at `$48`.
- It can be picked up while sitting on the ground.

The fuse length when a bomb is placed wasn't found (search
`SpawnPlayerProjectile` in `bank0.asm`).

## Where this lives in the Godot project

| Behaviour | Code |
|---|---|
| Lift, carry, throw, gravity, bounce, wall rebound, shattering | `core/liftable.gd` (constants at top) |
| Bomb throw speeds | `throw_speed = 90`, `throw_lift = 60` on the `Liftable` node in `data/actors/items/bomb.tscn` |
| Thrown fuse | `THROWN_FUSE` in `data/actors/items/bomb.gd` |
| Pot | `data/actors/liftables/Pot.tscn` (`shatters = true`, default throw speeds) |

## Where the Godot version differs on purpose

- **Carry height** is 12 px rather than 14, tuned to these sprites.
- **Fuse:** a throw tops the fuse up to at least ~2.27s but never shortens
  it, because the placed fuse here (4s) is longer.
- **Pickup** uses the player's facing ray (physics layer 4, "Liftable"),
  not touching.
- **Not implemented:**
  - thrown objects damaging enemies
  - fairy drops from pots
  - pot-smash and bump sounds (no sound files for them yet)
