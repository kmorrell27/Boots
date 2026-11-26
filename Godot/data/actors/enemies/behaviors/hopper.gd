extends Enemy
## Rests, crouches, then hops at the player: the slime and the spider.
## Animations: Idle (resting), Crouch (winding up and landing), Jump (in
## the air).

## Peak height of a hop, in px.
@export var hop_height: float = 8.0
@export var hop_time: float = 0.4
@export var crouch_time: float = 0.2
## Hops aim at a player this close, and go a random way otherwise.
@export var notice_distance: float = 80.0
## How far off the player's direction a hop may stray, in degrees.
@export var aim_spread: float = 30.0

var _hop_velocity: Vector2 = Vector2.ZERO


func state_default(_delta: float) -> void:
  _state_length = _vary(wait_time)
  _change_state(state_rest)


func state_rest(_delta: float) -> void:
  velocity = Vector2.ZERO
  _check_collisions()
  _play_animation("Idle")
  if elapsed_state_time > _state_length:
    _change_state(state_crouch)


func state_crouch(_delta: float) -> void:
  velocity = Vector2.ZERO
  _check_collisions()
  _play_animation("Crouch")
  if elapsed_state_time > crouch_time:
    _hop_velocity = _hop_direction() * speed
    _change_state(state_hop)


func state_hop(_delta: float) -> void:
  var t: float = minf(elapsed_state_time / hop_time, 1.0)
  _set_height(sin(t * PI) * hop_height)
  velocity = _hop_velocity
  if _move_on_ground():
    _hop_velocity = Vector2.ZERO
  _check_collisions()
  _play_animation("Jump")
  if t >= 1.0:
    _set_height(0)
    _state_length = _vary(wait_time)
    _change_state(state_land)


# A short crouch on landing, then rest.
func state_land(_delta: float) -> void:
  velocity = Vector2.ZERO
  _check_collisions()
  _play_animation("Crouch")
  if elapsed_state_time > crouch_time * 0.5:
    _change_state(state_rest)


func _hop_direction() -> Vector2:
  var to_player: Vector2 = _to_player()
  if to_player == Vector2.ZERO or to_player.length() > notice_distance:
    return Vector2.RIGHT.rotated(randf() * TAU)
  var spread: float = deg_to_rad(aim_spread)
  return to_player.normalized().rotated(randf_range(-spread, spread))
