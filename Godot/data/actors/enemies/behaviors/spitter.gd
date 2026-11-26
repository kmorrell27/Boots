extends Enemy
## Hides under water, surfaces with a splash, opens its mouth to spit a
## fireball at the player, then sinks again. It stays where it's placed, so
## put it in water. Animations: Surface, Open (one-shot).

const FIREBALL: PackedScene = preload("res://data/actors/items/fireball.tscn")

## Time under water between attacks, give or take 40%.
@export var submerged_time: float = 2.0
## Time up before it opens its mouth.
@export var surfaced_time: float = 0.75
## Time from opening its mouth to sinking; it spits halfway through.
@export var mouth_time: float = 0.6
## Only surfaces when the player is this close.
@export var notice_distance: float = 112.0

var _up: bool = false
var _spat: bool = false


func _init() -> void:
  ignores_pits = true


func _ready() -> void:
  super._ready()
  _hide()


func state_default(_delta: float) -> void:
  if _up:
    _change_state(state_surfaced)
  else:
    _state_length = _vary(submerged_time)
    _change_state(state_submerged)


func state_submerged(_delta: float) -> void:
  if elapsed_state_time > _state_length and _player_within(notice_distance):
    _oneshot_vfx(DROWN_VFX)
    _up = true
    sprite.visible = true
    _set_tangible(true)
    _change_state(state_surfaced)


func state_surfaced(_delta: float) -> void:
  velocity = Vector2.ZERO
  _touch_overlapping_actors()
  _play_animation("Surface")
  if elapsed_state_time > surfaced_time:
    _spat = false
    _change_state(state_mouth)


func state_mouth(_delta: float) -> void:
  _touch_overlapping_actors()
  _play_animation("Open")
  if not _spat and elapsed_state_time > mouth_time * 0.5:
    _spat = true
    _use_item(FIREBALL)
  if elapsed_state_time > mouth_time:
    _oneshot_vfx(DROWN_VFX)
    _hide()
    _change_state(state_default)


# Knockback can't push it out of its spot.
func hit(amount: float, pos: Vector2) -> void:
  super.hit(amount, pos)
  velocity = Vector2.ZERO


func _hide() -> void:
  _up = false
  sprite.visible = false
  _set_tangible(false)
