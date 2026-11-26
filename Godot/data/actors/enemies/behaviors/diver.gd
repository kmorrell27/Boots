extends Enemy
## Sits on its perch until the player is close, then takes off and dives
## at them in wide swoops, over walls: the crow. Animations: PerchSide,
## FlySide.

## Takes off when the player comes this close.
@export var wake_distance: float = 56.0
## How hard it turns toward the player, in px/s². Lower makes wider swoops.
@export var turn_accel: float = 140.0

var _flying: bool = false


func _init() -> void:
  ignores_pits = true


func _ready() -> void:
  super._ready()
  set_collision_mask_value(1, false)


func state_default(_delta: float) -> void:
  _change_state(state_dive if _flying else state_perch)


func state_perch(_delta: float) -> void:
  velocity = Vector2.ZERO
  _touch_overlapping_actors()
  var to_player: Vector2 = _to_player()
  if to_player.x != 0:
    move_direction = Vector2(signf(to_player.x), 0)
  _play_animation("Perch")
  if _player_within(wake_distance):
    _flying = true
    _change_state(state_dive)


func state_dive(delta: float) -> void:
  var desired: Vector2 = _to_player().normalized() * speed
  velocity = velocity.move_toward(desired, turn_accel * delta)
  move_and_slide()
  _touch_overlapping_actors()
  if absf(velocity.x) > 1.0:
    move_direction = Vector2(signf(velocity.x), 0)
  _play_animation("Fly")
