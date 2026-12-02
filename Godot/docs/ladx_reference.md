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

### Other entities and pits

`ApplyEntityInteractionWithBackground` (`entities/bank3.asm`, around
`03:799C`) handles every other entity. At Z > 0 pits are ignored. On the
ground, an entity only falls (`.fall`, status `ENTITY_STATUS_FALLING`) if its
`wEntitiesIgnoreHitsCountdownTable` entry is nonzero, i.e. it's being knocked
back or was thrown while stunned. Otherwise the collision check (around
`03:7B6F`) treats pits and lava as **walls**. BowWow, the Rooster, heart
containers and Marin never fall.

- **Pots and rocks** (`LiftableRockEntityHandler`): thrown with status
  `ACTIVE` and ignore-hits 0 (`func_014_53A3`, `bank14.asm`), so they never
  fall. They fly over pits and shatter when they land, on a pit or not.
- **Bombs** (`03_bomb.asm`): also thrown or placed as `ACTIVE` with
  ignore-hits 0, so they never fall in a pit either. The only exception is the
  Yarna Desert quicksand hole (`CheckForEntityFallingDownQuicksandHole`).
- **Pushed blocks** (`PushedBlockEntityHandler`, `03_pushed_block.asm`): when
  the push finishes (33 frames, `$21`), the block sets ignore-hits and runs
  the background check once, so a block pushed onto a pit falls in.
- Thrown stunned enemies (status `THROWN`, ignore-hits 2 in
  `EntityThrownHandler`) and knocked-back enemies also fall.

**Why walking enemies stop at pits but knockback drops them in:** both checks
read the same per-entity timer, `wEntitiesIgnoreHitsCountdownTable`. At 0
(walking) a pit is a wall and nothing falls. Anything that knocks an enemy
back starts it, which turns the pit into open floor and lets `.fall` fire:
`EnemyCollidedWithSword` sets it to 16 frames with recoil velocity (32 for a
power hit), and `ConfigureEntityRecoil` → `StartIgnoringHitsForEntity` sets
10. The fall check uses the tile under the entity, so it falls once its
center is over the pit. Walls are probed at `EntityCollisionPointsX/Y`,
about 5–6 px ahead of the entity's center in the direction it moves.
Moldorm always treats pits as walls.

**Octoroks and Moblins** keep the `$6F` countdown instead of `$48`, so they
spend 48 frames flailing (`SetEntityVariantForDirection_03` called three
times a frame, i.e. the walk animation at triple speed) before the 64-frame
fall.

**Falling** (`EntityFallHandler`): the countdown is set to `$48` (`$2F` for
knocked-back enemies). Above `$40` the entity keeps running its own handler,
so a pushed block sits still for 8 frames. From `$3F` it plays
`JINGLE_ITEM_FALLING` and animates in 16-frame steps (sprite variant =
countdown >> 4): full size, then medium (tile `$3E`, 4 px lower), then small
(tile `$24`) for 32 frames, then it's unloaded. It drifts toward the pit
tile's center at 6, 3, 1, 0 (1/16 px/frame) per step.

## Ledges (jumping off cliffs)

Ledges are solid tiles with a direction: `OBJ_PHYSICS_LEDGE` (`$D0`) plus
0–3 for right, left, up, down (`constants/physics.asm`). You can't walk off
a cliff edge; you hop off a ledge tile in its one direction.

**Starting the jump** (`bank2.asm`, around `02:7053`, inside
`ApplyCollisionWithObject`): when one of Link's front collision points is in
a ledge tile:
- Link must be facing the ledge's direction. Otherwise it's a wall.
- No jump during `wIgnoreLinkCollisionsCountdown` or a spin attack.
- **Walking:** the D-pad must be held in that direction. Each frame adds 1 to
  `wC191`, and the tile stays solid until it reaches `$0C` (12 frames, 0.2 s).
  Any frame without that push resets it (`label_002_7461`, `label_002_70D8`).
- **Running with the Pegasus Boots:** jumps straight away and ends the run
  (`ResetPegasusBoots`).
- Outdoors, left and right ledges only count on their own half of the tile
  (low nibble of the collision X ≥ 8 for right, < 8 for left). Indoors the
  whole tile counts.
- In the patched revisions (`__PATCH_0__`), a ledge is just a wall while Link
  is already in the air.

**The jump:**
- X/Y speed from `Data_002_6E3D` / `Data_002_6E41`: `$10` (1 px/frame,
  60 px/s) in the ledge's direction, 0 on the other axis.
- Z speed `$1C` (28/16 px/frame, 105 px/s) upward. Gravity is Link's usual
  2 per frame (`ApplyLinkGroundMotion`), so the jump lasts about 28 frames,
  travels about 28 px, and peaks at about 12 px.
- Sets `wIsLinkInTheAir` and `wC10A`, and plays `JINGLE_FALL_DOWN`.
- While `wC10A` is set, `BackgroundCollisionHandler` returns at once (no tile
  collision at all) and `ApplyLinkGroundMotion` ignores the D-pad, so Link
  can't steer.

**Landing** (`ApplyLinkGroundMotion`, `02:456C`): once Z drops to 0, the
in-air flags and `wC10A` are cleared and ground physics runs. Landing on a
pit or water behaves as if Link had walked onto it.

`OBJ_PHYSICS_LEDGE_OVERWORLD` (`$10`, "only downwards") is a different,
rarer object handled by `ApplyCollisionWithLedge`. It snaps Link through via
`LINK_MOTION_UNSTUCKING`. It isn't implemented here.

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

## Crystal switches and switch blocks

**State.** `wSwitchBlocksState` (`wram.asm`) holds one shared state: `0` =
kind A lowered and kind B raised, `2` = the reverse. Hitting a crystal switch
(`CrystalSwitchEntityHandler`, `entities/15_crystal_switch.asm`) flips it, and
the tiles swap over a short animation (`wSwitchableObjectAnimationStage`,
stages 1-9). The tiles are `OBJECT_LOWERED_BLOCK` (`$DB`) and
`OBJECT_RAISED_BLOCK` (`$DC`), physics `OBJ_PHYSICS_OCEAN_SWITCH_BLOCK`.

**Standing on top.** `ApplyLinkGroundPhysics_Default` (`bank2.asm`, around
`02:77B2`): if the tile under Link is a switch block that is currently raised,
it sets **`wLinkStandingOnSwitchBlock`** and lifts Link's sprite (`wC13B`) by
`Data_002_786F[animation stage]`: `-1, -1, -2, -2, -2, -3, -3, -3, -4...`, so
he rides up 4 px as the blocks rise (`-4` once settled). The only way to get
the flag is to be on a block when it rises, since raised blocks are otherwise
solid.

**Walking on top.** `ApplyCollisionWithOceanOrSwitchBlock` (`bank2.asm`,
`02:723D`) skips switch-block collision entirely while the flag is set, so
Link can walk across every raised block. Other walls still collide.

**Stepping off.** The same ground routine clears the flag as soon as the tile
under Link isn't a raised switch block, playing `NOISE_SFX_FOOTSTEP`. There's
no drop or hop. Lowering the blocks under Link clears it the same way. Ground
physics only runs on the ground, so jumping off keeps Link up until he lands.

**Other entities** (`entities/bank3.asm`, around `03:7C43`): bombs and the
wrecking ball ignore switch blocks. The hookshot chain ignores them while Link
is standing on one. Everything else treats raised blocks as walls.

## Octorok rocks

**`SpawnOctorokRock`** (`entities/03_moblin.asm`): the rock starts 8 px in
front of the Octorok and flies at `$20` (2 px/frame, 120 px/s).

**`OctorokRockEntityHandler`** (`entities/bank3.asm`) moves it with the
arrow code, **`ArrowRenderAndMove`** (`entities/03_arrow.asm`). It never
bounces around. On hitting a wall:
- Both X and Y speeds are negated and divided by 8 (`.enemyProjectileBounce`,
  then `EntityBounceOffWallY` and `EntityBounceOffWallX`). Player arrows
  divide by 4 instead.
- Z speed is set to `$10` (1 px/frame up), and gravity applies
  (`func_003_6B7B`). Nothing stops it at the ground.
- `JINGLE_SWORD_POKING` plays.
- A countdown is set to `$18`. While it runs the rock can't hit Link, and it
  is unloaded at 1, so it lasts 23 frames (`ArrowRockAfterHittingWall`).
  Unlike arrows, rocks don't spin.

**`CheckLinkCollisionWithProjectile`** (`entities/bank3.asm`) uses the same
pop-off:
- **Hitting Link:** damages him (`func_003_6CC0`), then the rock pops off as
  if it hit a wall. Moblin arrows and laser beams are removed instead.
- **Link's shield**, facing the rock: plays `JINGLE_SHIELD_TING` and pops the
  rock off the same way, without the poke sound. It is not reflected.

## Spin attack

**Charging** (`bank2.asm`, around `02:42EE`): when a swing ends with the
button still held, the sword goes to `SWORD_ANIMATION_STATE_HOLDING`, held
out in front. Link can walk but keeps facing the same way. Each frame held
adds 1 to `wSwordCharge`, up to `MAX_SWORD_CHARGE` (`$28`, 40 frames), and
reaching it plays `JINGLE_CHARGING_SWORD`. The held sword hurts enemies it
touches, and hurting one resets the charge (`bank3.asm`, around `03:715E`
and `03:7476`). Running with the Pegasus Boots also resets it.

**Poking:** `wC16D` is a 12-frame (`$0C`) poke countdown. While it runs,
`UpdateLinkAnimation` (`label_002_476B`) shows the sword in
`SWORD_ANIMATION_STATE_SWING_MIDDLE` and Link can't move. Every frame,
`label_002_4827` overwrites the walk animation with a fixed arm-out pose
(`LINK_ANIMATION_STATE_HOOKSHOT_CHAIN_*` in `LinkDirectionToLinkAnimationState1`),
and `wC13C` shifts Link's sprite 3 px toward a poke to the left or right
(none up or down). While just holding, that table says `HIDDEN` (leave the
animation alone), so Link walks, in place against a wall, since holding
skips the push check. The sword offset
tables (`LinkDirectionTo_wC13A`/`wC139`) put that pose further out than
holding: 8 px for left and right, 5 px up, 3 px down. When the countdown
ends the sword goes back to being held if the button still is. Each poke
also resets `wSwordCharge`. Pokes start when the held sword (`wC16A` =
5, never while running with the boots):
- **hits an enemy** (`bank3.asm`, `03:7159`, and the recoil path at
  `03:7486`);
- **cuts a bush or similar** (`bank0.asm`, around `00:1643`);
- **is pushed into a wall** (`ApplyCollisionWithObject`, `bank2.asm`
  around `02:72FA`): Link must face the wall, and `wC1C3` counts the
  frames he pushes. It is cleared on any frame without a collision, and
  at 12 the poke starts. `CheckItemsSwordCollision` then plays
  `JINGLE_SWORD_POKING`, or `NOISE_SFX_CLINK` for objects `$90`-`$9F`.

**Releasing** (`.lowerSword`): below full charge the sword is just put
away. At full charge `wIsUsingSpinAttack` is set to `USING_SPIN_ATTACK_MAX`
(`$20`) and `NOISE_SFX_SPIN_ATTACK` plays.

**The spin** (`UpdateSpinAttackAnimation`, `bank2.asm`): Link can't move
(`hLinkInteractiveMotionBlocked`). Every frame the counter goes down by 1,
and by 1 more when `hFrameCounter & 3` is 0, so the spin lasts about 26
frames. The sword's position is `counter >> 2`, an index into
`LinkDirectionToSwordAnimationState` and `LinkDirectionToAbsolute` (8 bytes
per facing direction, read row by row despite the table's column comments).
Run through `LinkDirectionToSwordDirection`, that gives 8 sword directions,
starting 45° past the facing direction and ending on it:

| Facing | Sword directions, in order |
|---|---|
| Right | down-right, down, down-left, left, up-left, up, up-right, right (clockwise) |
| Left | down-left, down, down-right, right, up-right, up, up-left, left |
| Up | up-left, left, down-left, down, down-right, right, up-right, up |
| Down | down-right, right, up-right, up, up-left, left, down-left, down |

Link's sprite turns with the sword. The hit area is fixed while spinning:
`wC141`/`wC143` = `$18`, compared against the distance from Link's center,
so anything within 24 px on both axes is hit. The sword also runs
`CheckStaticSwordCollision` at each step, cutting grass all the way round.
No ledge jumps happen during a spin.

## Getting hit

**Link** (`src/code/entities/bank3.asm`, from `.jr_6D73` in the enemy
collision handler):

- Nothing happens while `wInvincibilityCounter` is nonzero.
- A hit sets `wInvincibilityCounter` to `$50` (80 frames, 1.33 s). It counts
  down once a frame (`bank0.asm`, `.normalFlow`), knockback included.
- Knockback: `func_003_7565` with `a = $14` sets Link's speed to a vector
  of length `$14` (1.25 px/frame, 75 px/s) pointing from the enemy to Link.
  `wIgnoreLinkCollisionsCountdown = $10`: for 16 frames `func_002_44C2`
  moves Link by that speed and skips his input (`pop af`), so 20 px with no
  control.
- While invincible, Link's palette swaps whenever `counter & 4` is set
  (`home/animated_tiles.asm`, around `00:1D37`): he flashes every 4 frames.
  He doesn't blink out.

**Enemies hit by the sword** (`EnemyCollidedWithSword`, `bank3.asm`): recoil
is `SWORD_RECOIL_DEFAULT` (`$30`, 3 px/frame, 180 px/s) away from Link
(`ConfigureEntityRecoil`). `StartIgnoringHitsForEntity` sets the ignore-hits
countdown to `$0A`, and `ApplyRecoilIfNeeded_03` moves the enemy at the
recoil speed while it runs, so about 30 px over 10 frames.

## Movement speeds

Link walks at `$10` (60 px/s), and `$0C` (45 px/s) on each axis diagonally
(`HorizontalIncrementForLinkPosition` / `VerticalIncrementForLinkPosition`,
`bank2.asm`). Enemies (`src/code/entities/`, from their speed tables or the
`a` passed to `ApplyVectorTowardsLink`):

| LADX enemy | Speed | px/s | Ours |
|---|---|---|---|
| Octorok, Moblin (`RoamingEnemySpeedXPerDirection`) | `$08` | 30 | octorok, brute, knight |
| Octorok rock, Moblin arrow | `$20` | 120 | rok, enemy arrow |
| Link's arrow (`data_13AD` / `data_13B5`, `bank0.asm`; up to `ARROW_MAX_ACTIVE_COUNT` = 2 in the air): normal / Piece of Power | `$30` / `$40` | 180 / 240 | player arrow (180; no Piece of Power yet), 2 in the air (`ARROW_MAX_ACTIVE` in `player.gd`) |
| Zol: inching / leap | `$04` / `$10` | 15 / 60 | slime (hops only) |
| Leever | `$08` | 30 | burrower, mole |
| Stalfos: walk / leap | `$08` / `$10` | 30 / 60 | skeleton (walk) |
| Zombie | random `$05`–`$0C` | 19–45 | ghoul (30) |
| Gibdo | `$08` | 30 | mummy |
| Snake (Rope): walk / dash | `$08` / `$10` | 30 / 60 | snake (walk) |
| Keese (circling, re-aimed every 10 frames) | up to `$0E` | 52.5 | bat |
| Tektite: jump / toward Link | `$10` / `$14` | 60 / 75 | spider (60) |
| Zora fireball | `$18` | 90 | fireball |
| Ghini (accelerates to it, bounces around the room) | `$0C` | 45 | ghost (18, see below) |
| Crow (see below) | up to `$20` | 120 | crow |
| Sand Crab: sideways / vertical | `$10` / `$05` | 60 / 19 | crab (30 both ways) |

## Crow

`src/code/entities/06_crow.asm` (the Kanalet Castle crow's extras aside):

- **Perched (state 0):** faces Link (`GetEntityXDistanceToLink`) and takes
  off once he's within 24 px horizontally (`add $18`, `cp $30`) and 48 px
  vertically (`add $30`, `cp $60`). It doesn't run
  `DefaultEnemyDamageCollisionHandler` here, so it can't hurt or be hurt.
- **Take off (state 1):** countdown `$22` (34 frames). Speed is cleared and
  Z speed is `$08` (0.5 px/frame), so it rises about 17 px straight up.
- **Dive (state 2):** countdown `$30` (48 frames). On every other frame it
  gets a vector of length `$20` toward Link and moves each axis of its speed
  1 (1/16 px/frame) toward it, starting from zero, so it accelerates into a
  swoop rather than homing. It moves every frame and faces the way its X
  speed points.
- **Flight away (state 3):** the same steering, every 4th frame, toward the
  vector pointing *away* from Link. It's cleared (not killed) once it's off
  screen (`func_006_5E54`), so it's back when the room reloads.
- It never checks the background, so it flies over walls. Its flap frame
  changes every 8 frames, and it plays the boomerang sound
  (`PlayBoomerangSfx`) while flying.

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
| Crystal switch, switch blocks | `data/objects/crystal_switch.gd`, `data/objects/switch_block.gd`; shared state `Global.switch_blocks_toggled` |
| Standing on switch blocks | `SWITCH_BLOCK_*` constants, `stand_on_switch_blocks` and `_update_switch_blocks` in `player.gd` |
| Pits | `is_pit` tile property (set in Tiled); `is_pit()` in `core/map.gd`; `PIT_*`/`FALL_*` constants, `_apply_pit` and `state_fall` in `player.gd` |
| Enemies and pits | `PIT_*` constants, `_move_on_ground`, `_try_fall_into_pit` and `state_pit_fall` in `core/actor.gd` (knockback = `state_hurt`/`state_bounce`); `pit_fall_delay`/`pit_fall_anim_speed` set in `_init` of `data/actors/enemies/octorok.gd` |
| Blocks falling in pits | `FALL_*` constants, `finish()`, `_fall()` and `_physics_process` in `data/objects/block.gd`; restored by `_reset()` on room entry |
| Ledges | `ledge` tile property (`up`/`down`/`left`/`right`, set in Tiled); `ledge_direction()` in `core/map.gd`; `LEDGE_*` constants, `_try_ledge_jump` and `state_ledge_jump` in `player.gd` |
| Octorok rock (pop-off from walls and hits, removed offscreen) | `WALL_*` constants, `_pop_off` and `_physics_process` in `data/actors/items/rok.gd` |
| Spin attack (charge, spin, hit box, turning) | `MAX_CHARGE`, `SPIN_*` constants, `_process_hold`, `spin()` and `_process_spin` in `data/actors/items/sword.gd`; `state_sword_charge`, `state_spin`, `hold_sword` and `face_spin` in `player.gd` |
| Getting hit (knockback, invincibility, flashing) | `knockback_speed`, `knockback_time`, `invincible_time`, `INVINCIBLE_FLASH_FRAMES`, `hit()` and `_update_invincibility` in `core/actor.gd` (enemy values); the player's in `_init` of `player.gd` |
| Crow (perch, take off, dive, flight away) | `data/actors/enemies/behaviors/diver.gd`; flap rate in `data/actors/enemies/crow/crow.tscn` |
| Enemy speeds | `speed` in each scene under `data/actors/enemies/`, and in `ENEMIES` in `tools/enemies/slice_enemies.py` |
| Sword poking (enemies, walls) | `POKE_FRAMES`, `POKE_POSES`, `strike_held`, `poke` and `poke_wall` in `sword.gd`; `SWORD_POKE_PUSH_FRAMES`, `SWORD_POKE_LUNGE`, `show_poke` and the wall check in `state_sword_charge` in `player.gd` |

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
  - the crow's shadow and boomerang sound (no sound file yet)
  - pot-smash and bump sounds (no sound files for them yet)
  - the pit fall sound (no sound file yet), pit invincibility frames, and
    warp pits
- **Switch blocks:**
  - Stepping off is checked against the player's whole body, not one point,
    so the player is never left partly inside a block. They stay up while
    any part of them overlaps a raised block.
  - Blocks pop up instantly. Only the player's 4 px ride is animated.
  - Only the player is lifted. A block won't rise into an enemy or a pot; it
    waits until they move.
  - The step-off sound is `LA_Link_Land.wav` (no footstep sound file yet).
  - The crystal is hit by the sword, arrows and bomb blasts, with a 0.5 s
    cooldown. LADX's exact hit rules and timing weren't checked.
- **Crow:** it's removed once it leaves its room rather than the screen,
  which is the same thing with one-room screens.
- **Getting hit:** enemies have no invincibility past their knockback.
  Invincibility ignores every hit, projectiles included, but a projectile
  still stops on an invincible player. Zero-damage bounces (shield) don't
  start invincibility.
- **Enemy speeds:** the ghost homes straight at the player through walls
  rather than bouncing around the room like Ghini, so it keeps a slower
  18 px/s. The crab walks at 30 px/s
  both ways. Enemies with no LADX counterpart (frog, wizard, rat, slug,
  snail) keep their own speeds.
- **Enemy pit fall:** "knocked back" means the hurt or bounce state
  (`knockback_time`, 10 frames) rather than LADX's ignore-hits timer. Pits block
  walking with one probe 6 px ahead of the center. During the pre-fall
  delay the enemy stands still with its current animation sped up, instead
  of running its own handler. The shrink uses the enemy's own sprite. Only
  enemies that move through `_move_on_ground` (the Octorok so far) stop at
  pits.
- **Block pit fall** shrinks the block sprite (1, 0.75, 0.5, 0.5) instead of
  LADX's dedicated tiles, and skips the drift to the pit's center since
  blocks are already grid-aligned.
- **Pit fall** shrinks the normal standing sprite instead of using dedicated
  falling frames.
- **Ledges:**
  - The ledge is found from the tile the player's body hits, not from LADX's
    two collision points. The outdoor half-tile rule for left and right
    ledges isn't copied.
  - Landing is pushed back while the player would land overlapping anything
    solid. They keep moving forward in the air until clear, so cliffs drawn
    more than one tile deep still work. LADX ledges are always one tile, so
    it never needs this.
  - The jump sound is `LA_Link_Jump.wav`; LADX plays `JINGLE_FALL_DOWN`.
  - The feather's `Jump` animation is used (`Carry` while carrying).
  - Only the player jumps ledges.
- **Octorok rocks:**
  - A shield reflects the rock back at enemies instead of popping it off.
  - A rock that leaves the screen is removed. LADX unloads entities on room
    transitions instead.
  - The wall sound is `LA_Sword_Tap.wav`.
- **Spin attack:**
  - It does double damage (`SPIN_DAMAGE_SCALE`). LADX's spin damage
    wasn't checked in the disassembly.
  - Sword poses come from the existing swing animations, plus one new
    down-right pose.
  - Grass is cut in the tile the sword points into at each step, not with
    LADX's static sword collision points.
  - Each enemy is hit at most once per spin.
  - Not implemented: a visual cue when it's fully charged (only the
    sound plays).
- **Poking:**
  - Any solid body the player pushes into counts as a wall, including
    blocks. The poke sound is `LA_Sword_Tap.wav`; there's no separate
    clink for special objects.
  - Hitting an enemy's shield pokes too, at most once per poke.
  - Cutting grass with the held sword doesn't poke.
  - The poke pose doesn't use LADX's offsets (8 px out for left and
    right, 5 up, 3 down), which leave a gap from these sprites' hands.
    The player shows the last swing frame (arm out) with the sword in the
    swing's last pose, so the sword moves 3 px for left and right, 1 px
    up, and not at all down. The 3 px lunge is applied on top, to the
    sprite and the sword together.
