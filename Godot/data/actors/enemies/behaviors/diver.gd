extends Enemy
## The crow, as LADX's (src/code/entities/06_crow.asm; see
## docs/ladx_reference.md, "Crow"). It sits on its perch facing the player,
## out of reach, until they come close. Then it flaps straight up for 34
## frames, swoops at them for 48 frames, and flies off, gone once it leaves
## the room. It isn't defeated by leaving, so it's back on its perch the
## next time the room loads. It flies over walls. Animations: PerchSide,
## FlySide.
##
## Speeds here are in LADX units, 1/16 px per frame, and steps are frames.
## `speed` (px/s) is its top flying speed: 120, LADX's $20.

const FPS: float = 60.0
## Takes off when the player is within this many px on each axis.
const WAKE_X: float = 24.0
const WAKE_Y: float = 48.0
## Take off: rises at $08 for $22 frames, about 17 px.
const TAKEOFF_FRAMES: int = 0x22
const RISE_SPEED: float = 0x08
## Dive: steers toward the player at up to `speed` for $30 frames, each axis
## stepping 1 toward the target every other frame.
const DIVE_FRAMES: int = 0x30
const DIVE_STEER_EVERY: int = 2
## Flight away: the same steering away from the player, every 4th frame.
const FLEE_STEER_EVERY: int = 4

enum Phase { PERCHED, TAKEOFF, DIVE, FLEE }

var _phase: Phase = Phase.PERCHED
# Frames into the current phase. Kept apart from elapsed_state_time so being
# hit doesn't restart a phase.
var _phase_frames: int = 0
# Speed in 1/16 px per frame, stepped by whole units as LADX does.
var _speed: Vector2i = Vector2i.ZERO
var _height: float = 0.0
var _room: Vector2


func _init() -> void:
  ignores_pits = true


func _ready() -> void:
  super._ready()
  set_collision_mask_value(1, false)
  # LADX skips the damage handler on the perch: it can't be hit or hurt you.
  _set_tangible(false)


func state_default(_delta: float) -> void:
  match _phase:
    Phase.PERCHED:
      _change_state(state_perch)
    Phase.TAKEOFF:
      _change_state(state_takeoff)
    Phase.DIVE:
      _change_state(state_dive)
    Phase.FLEE:
      _change_state(state_flee)


func state_perch(_delta: float) -> void:
  velocity = Vector2.ZERO
  var to_player: Vector2 = _to_player()
  if to_player.x != 0:
    move_direction = Vector2(signf(to_player.x), 0)
  _play_animation("Perch")
  if _player_within_box(WAKE_X, WAKE_Y):
    _room = GridCamera.world_to_grid(global_position)
    _set_tangible(true)
    _start_phase(Phase.TAKEOFF)


func state_takeoff(_delta: float) -> void:
  _phase_frames += 1
  _height += RISE_SPEED / 16.0
  _set_height(_height)
  velocity = Vector2.ZERO
  _touch_overlapping_actors()
  _play_animation("Fly")
  if _phase_frames >= TAKEOFF_FRAMES:
    _start_phase(Phase.DIVE)


func state_dive(_delta: float) -> void:
  _phase_frames += 1
  if _phase_frames % DIVE_STEER_EVERY == 0:
    _steer(_target_speed(1))
  _fly()
  if _phase_frames >= DIVE_FRAMES:
    _start_phase(Phase.FLEE)


func state_flee(_delta: float) -> void:
  _phase_frames += 1
  if _phase_frames % FLEE_STEER_EVERY == 0:
    _steer(_target_speed(-1))
  _fly()
  if GridCamera.world_to_grid(global_position) != _room:
    # Gone without being defeated, so the room brings it back.
    queue_free()


# Knockback drops our drawn height in Enemy.hit(); put it back.
func hit(amount: float, pos: Vector2) -> void:
  super.hit(amount, pos)
  _set_height(_height)


func _start_phase(phase: Phase) -> void:
  _phase = phase
  _phase_frames = 0
  _change_state(state_default)


# A speed of `speed` toward the player (toward 1) or away (toward -1), in whole
# LADX units, or our current speed if there's no player.
func _target_speed(toward: int) -> Vector2i:
  var to_player: Vector2 = _to_player()
  if to_player == Vector2.ZERO:
    return _speed
  var target: Vector2 = to_player.normalized() * (speed / FPS * 16.0) * toward
  return Vector2i(roundi(target.x), roundi(target.y))


# Moves each axis of our speed 1 unit toward target.
func _steer(target: Vector2i) -> void:
  _speed.x += signi(target.x - _speed.x)
  _speed.y += signi(target.y - _speed.y)


func _fly() -> void:
  _set_height(_height)
  velocity = Vector2(_speed) / 16.0 * FPS
  move_and_slide()
  _touch_overlapping_actors()
  if _speed.x != 0:
    move_direction = Vector2(signi(_speed.x), 0)
  _play_animation("Fly")


func _player_within_box(half_width: float, half_height: float) -> bool:
  var to_player: Vector2 = _to_player()
  var player: Node2D = _player()
  return (
    player != null
    and absf(to_player.x) < half_width
    and absf(to_player.y) < half_height
  )
