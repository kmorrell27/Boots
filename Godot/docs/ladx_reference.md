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

**Placed fuse:** `PlaceBomb` (`bank0.asm`) calls `ConvertToBombArrowIfNeeded`
(`bank20.asm`), which sets the fuse countdown to `$A0`. That's the same as a
throw, so a placed bomb also explodes 136 frames (~2.27s) later. The
explosion runs until the countdown hits 0, another 24 frames (~0.4s), so the
bomb is gone about 160 frames (~2.67s) after it was placed.

**Flashing:** at `$48` the bomb sets its flash countdown to `$30` (48
frames). `UpdateEntityTimers` (`bank14.asm`) swaps the palette while bit 2 of
that countdown is set, so the flash toggles every 4 frames. There's no blinking
before that. From `$22` to `$18` (10 frames) it draws
`BombRightBeforeExplodingSprite` instead of the bomb.

**Placement:** the same function moves the bomb from Link's position by a
per-direction offset (`Data_020_4B79` X, `Data_020_4B7D` Y): 8 px right or
left, 3 px up, 4 px down. A bomb placed up or down overlaps Link.

**While carried:** `EntityLiftedHandler` (`entities/bank3.asm`) runs instead of
`BombEntityHandler`. It reuses the countdown to time the lift steps and clears
the flash countdown. The fuse therefore never runs out overhead, and the
throw resets it to `$A0`. In effect it resets and pauses while held.

## Pegasus Boots

**`UsePegasusBoots`** (`bank0.asm`): the charge meter goes up by 1 each frame
the button is held. At `MAX_PEGASUS_BOOTS_CHARGE` (`$20`, 32 frames) Link
starts running at 32/16 = 2 px/frame (120 px/s) in the direction he faces.

**Sword held out:** `CheckItemsToUse` (`home/check_items_to_use.asm`) puts
the sword in `SWORD_ANIMATION_STATE_HOLDING` every frame of the run, as long
as the sword is equipped. It's pointed straight ahead and hurts enemies on
contact. `CheckStaticSwordCollision` (`bank0.asm`) also runs while running,
so the held sword cuts grass and bushes. If the shield is equipped instead,
it's held up.

**Bonk:** `label_002_74AD` (`bank2.asm`) runs when Link hits a wall while
running:
- X and Y speeds become −1/4 of the run speed (`cpl`, `inc`, `sra` twice):
  0.5 px/frame (30 px/s) backward.
- Z speed is set to `$18` (1.5 px/frame, 90 px/s) upward, so Link hops.
  Link's gravity (`ApplyLinkGroundMotion`) takes 2 off Z speed per frame, the
  same as other entities. The hop lasts about 24 frames and peaks around 10 px.
- `wScreenShakeCountdown` = `$20` (32 frames). `func_014_54F8` (`bank14.asm`)
  cycles the offset 0, 2, 0, −2 px one step a frame, horizontally for left
  and right runs, vertically for up and down (tables `Data_014_54E8` and
  `Data_014_54F0`).
- Plays `JINGLE_STRONG_BUMP`, and `func_020_49BA` (`bank20.asm`) marks the
  spot just ahead of Link for the impact effect.

## Bottomless pits

Pits are a ground physics type (`OBJ_PHYSICS_PIT`, `constants/physics.asm`).
They are not walls; Link walks onto them and slips in.

**Only on the ground:** `ApplyLinkGroundPhysics` (`bank2.asm`) is only called
when Link's Z is 0, so jumping with Roc's Feather clears a pit. Landing on one
starts the slip like walking onto it.

**Which tile:** `GetObjectUnderLink` samples Link's X and Y − 4.

**Slipping** (`ApplyLinkGroundPhysics_part2.slipIntoPit`): every frame over a
pit sets `wLinkGroundStatus` to `GROUND_STATUS_PIT` and adds 1 to
`wPitSlippingCounter`. Every 4th frame Link is pulled 1 px toward the pit
tile's center on each axis (15 px/s). `ApplyLinkGroundPhysics_Default`
resets the counter as soon as Link is off the pit.

**Your own movement over a pit** (`bank2.asm` around `02:4486`): Link's
walking only applies every 2nd frame while the counter is below
`PIT_MAX_SLIPPING` (24 frames), then every 8th frame. With a 60 px/s walk you
can step back out at first, but after 24 frames the pull wins.

**Falling:** once Link is within about 2 px of the pit's center on both axes,
`.makeLinkFallInPit` sets `LINK_MOTION_FALLING_DOWN` and plays
`WAVE_SFX_LINK_FALL`. `LinkMotionFallingDownHandler` steps the animation every
16 frames through `LinkFallingDownAnimation`: three shrinking frames (the last
held twice) then hidden, 96 frames (1.6 s) in all.

**Afterwards** (`label_002_52B9`): Link goes back to where he entered the room
(`wLinkMapEntryPositionX/Y`), gets 64 frames of invincibility, and loses half
a heart (`wSubtractHealthBuffer` += 4; health is in 1/8 hearts). Some pits
(`OBJ_PHYSICS_PIT_WARP`) instead drop Link to the room below.

## Enemy respawning

**`LoadRoomEntities`** (`bank0.asm`) runs on every room load and first calls
**`UpdateRecentRoomsList`** (`bank1.asm`). `wRecentRooms` holds the last 6
rooms in the order they were first entered. A room already in the list isn't
moved, so it's first-in first-out rather than least-recently-used.

**`DidKillEnemy`** (`home/entities.asm`) sets a bit for the killed entity in
`wEntitiesClearedRooms[room]`. Only the first 8 entities of a room (by load
order) get a bit. When the room loads again, **`LoadEntityFromDefinition`**
(`bank0.asm`) skips entities whose bit is set. Every other entity is created
fresh from the room's definition, at its starting spot.

When a room is pushed off the recent list, its `wEntitiesClearedRooms` entry
is cleared. So killed enemies come back once you've entered 6 other rooms
that weren't already in the list.

## Where this lives in the Godot project

| Behaviour | Code |
|---|---|
| Lift, carry, throw, gravity, bounce, wall rebound, shattering | `core/liftable.gd` (constants at top) |
| Bomb throw speeds | `throw_speed = 90`, `throw_lift = 60` on the `Liftable` node in `data/actors/items/bomb.tscn` |
| Bomb placement | `PLACE_OFFSETS` in `data/actors/items/bomb.gd` |
| Fuse (placed, thrown, paused while carried) | `FUSE` in `data/actors/items/bomb.gd`; flash timing in the `Bomb` animation in `bomb.tscn` |
| Pot | `data/actors/liftables/Pot.tscn` (`shatters = true`, default throw speeds) |
| Boots sword | `hold()` and `HOLD_POSES` in `data/actors/items/sword.gd`; `_sync_run_sword` in `player.gd` |
| Boots run speed | `RUN_SPEED` in `data/actors/player/player.gd` |
| Boots bonk | `BONK_*` constants and `state_bonk` in `data/actors/player/player.gd`; `shake()` in `core/camera.gd` |
| Enemy respawning | `RECENT_ROOMS_SIZE`, `respawn_enemies` and `_visit_room` in `core/map.gd`; called from `_on_camera_scroll_started` in `core/instance.gd` |
| Pits | `is_pit` tile property (set in Tiled); `is_pit()` in `core/map.gd`; `PIT_*`/`FALL_*` constants, `_apply_pit` and `state_fall` in `player.gd` |

## Where the Godot version differs on purpose

- **Carry height** is 12 px rather than 14, tuned to these sprites.
- **Boots** charge for 1 second rather than 32 frames. The run speed
  (`RUN_SPEED`, 120 px/s) and bonk (1/4 of that backward) match the original.
- **Pickup** uses the player's facing ray (physics layer 4, "Liftable"),
  not touching.
- **Not implemented:**
  - thrown objects damaging enemies
  - fairy drops from pots
  - the boots' held sword cutting grass and bushes
  - the bonk's impact effect
  - pot-smash and bump sounds (no sound files for them yet)
  - the pit fall sound (no sound file yet), pit invincibility frames, warp
    pits, and enemies or thrown objects falling into pits
- **Pit fall** shrinks the normal standing sprite instead of using dedicated
  falling frames.
