extends Enemy
## Lies hidden in the ground until the player comes near, crawls up out of
## it, then shambles toward them: the ghoul. Animations: Rise (one-shot),
## Walk.

## Rises when the player comes this close.
@export var wake_distance: float = 40.0
## Chance each walk heads toward the player rather than a random way.
@export_range(0.0, 1.0) var pursuit: float = 0.75

var _risen: bool = false


func _ready() -> void:
  super._ready()
  sprite.visible = false
  _set_tangible(false)


func state_default(delta: float) -> void:
  if _risen:
    super.state_default(delta)
  else:
    _change_state(state_buried)


func state_buried(_delta: float) -> void:
  if _player_within(wake_distance):
    sprite.visible = true
    _change_state(state_rise)


func state_rise(_delta: float) -> void:
  _play_animation("Rise")
  if elapsed_state_time >= _animation_length(sprite.animation):
    _risen = true
    _set_tangible(true)
    _change_state(state_default)


func _wander_direction() -> Vector2:
  var to_player: Vector2 = _to_player()
  if to_player != Vector2.ZERO and randf() < pursuit:
    return _axis_of(to_player)
  return super._wander_direction()
