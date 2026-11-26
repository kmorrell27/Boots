extends Enemy
## Perches until the player comes near, then flutters around them in loose,
## jittery loops before settling again: the bat. Animations: Perch, Fly.

## Takes off when the player comes this close.
@export var wake_distance: float = 48.0
## How long a flight lasts, give or take 40%.
@export var flight_time: float = 3.0
## How often it picks a new heading.
@export var turn_time: float = 0.25
## How far each new heading strays from the player's direction (0 to 1+).
@export var jitter: float = 0.9
## How quickly it swings onto a new heading (0 to 1, per frame).
@export var steering: float = 0.1

var _flying: bool = false
var _heading: Vector2 = Vector2.ZERO
var _flight_left: float = 0.0
var _turn_left: float = 0.0


func _init() -> void:
  ignores_pits = true


func state_default(_delta: float) -> void:
  _change_state(state_fly if _flying else state_perch)


func state_perch(_delta: float) -> void:
  velocity = Vector2.ZERO
  _touch_overlapping_actors()
  _play_animation("Perch")
  if _player_within(wake_distance):
    _flying = true
    _flight_left = _vary(flight_time)
    _turn_left = 0.0
    _change_state(state_fly)


func state_fly(delta: float) -> void:
  _flight_left -= delta
  _turn_left -= delta
  if _turn_left <= 0:
    _turn_left = turn_time
    var random: Vector2 = Vector2.RIGHT.rotated(randf() * TAU) * jitter
    _heading = (_to_player().normalized() + random).normalized()
  velocity = velocity.lerp(_heading * speed, steering)
  move_and_slide()
  _touch_overlapping_actors()
  _play_animation("Fly")
  if _flight_left <= 0:
    _flying = false
    _change_state(state_perch)
