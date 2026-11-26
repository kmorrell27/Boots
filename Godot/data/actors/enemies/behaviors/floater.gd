extends Enemy
## Drifts straight at the player through walls, bobbing, and opens its
## mouth once close: the ghost. Animations: Float, Bite.

## Opens its mouth when the player is this close.
@export var bite_distance: float = 24.0
@export var bob_height: float = 2.0
## Bobs per second.
@export var bob_rate: float = 0.75

var _bob_time: float = 0.0


func _init() -> void:
  ignores_pits = true


func _ready() -> void:
  super._ready()
  # Through walls, and over pits and water.
  set_collision_mask_value(1, false)


func state_default(_delta: float) -> void:
  _change_state(state_float)


func state_float(delta: float) -> void:
  _bob_time += delta
  _set_height(bob_height + sin(_bob_time * bob_rate * TAU) * bob_height)
  var to_player: Vector2 = _to_player()
  velocity = to_player.normalized() * speed
  move_and_slide()
  _touch_overlapping_actors()
  var close: bool = to_player != Vector2.ZERO and to_player.length() <= bite_distance
  _play_animation("Bite" if close else "Float")
