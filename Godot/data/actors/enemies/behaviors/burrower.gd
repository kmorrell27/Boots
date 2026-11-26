extends Enemy
## Travels underground, where it can't be hurt, toward the player. It
## surfaces close to them, chases for a while, then burrows again: the
## burrower and the mole. Animations: Underground (the mound it travels
## as), Emerge and Burrow (one-shots), Walk.

## Speed while underground, in px/s. `speed` is the speed above ground.
@export var underground_speed: float = 30.0
## Surfaces when this close to the player, or after underground_time.
@export var surface_distance: float = 24.0
@export var underground_time: float = 2.0
## How long it stays up before burrowing again.
@export var surface_time: float = 3.0
## How often it turns toward the player while up.
@export var turn_time: float = 0.6

var _above: bool = false
# Time spent above ground since emerging. Kept apart from elapsed_state_time
# so being hit doesn't reset it.
var _time_above: float = 0.0


func _ready() -> void:
  super._ready()
  _set_tangible(false)


func state_default(_delta: float) -> void:
  if _above:
    move_direction = _axis_of(_to_player())
    _change_state(state_chase)
  else:
    _state_length = _vary(underground_time)
    _change_state(state_underground)


func state_underground(_delta: float) -> void:
  var to_player: Vector2 = _to_player()
  velocity = to_player.normalized() * underground_speed
  _move_on_ground()
  _play_animation("Underground")
  if elapsed_state_time > _state_length or (
    to_player != Vector2.ZERO and to_player.length() <= surface_distance
  ):
    _change_state(state_emerge)


func state_emerge(_delta: float) -> void:
  velocity = Vector2.ZERO
  _play_animation("Emerge")
  if elapsed_state_time >= _animation_length(sprite.animation):
    _above = true
    _time_above = 0.0
    _set_tangible(true)
    _change_state(state_default)


func state_chase(delta: float) -> void:
  _time_above += delta
  if elapsed_state_time > turn_time:
    _change_state(state_default)
    return
  velocity = move_direction * speed
  if _move_on_ground():
    move_direction = -move_direction
  _check_collisions()
  _play_animation("Walk")
  if _time_above > surface_time:
    _above = false
    _set_tangible(false)
    _change_state(state_burrow)


func state_burrow(_delta: float) -> void:
  velocity = Vector2.ZERO
  _play_animation("Burrow")
  if elapsed_state_time >= _animation_length(sprite.animation):
    _change_state(state_default)
