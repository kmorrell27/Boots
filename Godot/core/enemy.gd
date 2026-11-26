@icon("res://editor/svg/Actor.svg")
class_name Enemy
extends Actor
## Base for the enemies cut from data/actors/enemies/Sprites.png by
## tools/enemies/slice_enemies.py. Each enemy's sheet stacks its five color
## variants 32 px apart, and `palette` picks one. With no script of its own
## an Enemy wanders: it walks a random way, pauses, and repeats.

const PALETTE_STRIDE: int = 32

## Which color variant of the sheet to draw. The editor always shows Red.
@export_enum("Red", "Blue", "Green", "Orange", "Purple") var palette: int = 0
## Whether the Side animations are drawn facing left (most face right).
@export var side_faces_left: bool = false
## Never falls into a pit when knocked back (fliers, swimmers).
@export var ignores_pits: bool = false
## Wandering: how long each walk and each pause lasts, give or take 40%.
@export var move_time: float = 1.0
@export var wait_time: float = 0.75

# Recolored SpriteFrames, shared between enemies of the same scene and
# palette: {SpriteFrames: {palette: SpriteFrames}}.
static var _palette_cache: Dictionary = {}

# How long the current timed state lasts; set when entering it.
var _state_length: float = 0.0


func _ready() -> void:
  _apply_palette()
  super._ready()


# -------------------
# Wandering
func state_default(_delta: float) -> void:
  move_direction = _wander_direction()
  _state_length = _vary(move_time)
  _change_state(state_wander)


func state_wander(_delta: float) -> void:
  velocity = move_direction * speed
  if _move_on_ground():
    move_direction = -move_direction
  _check_collisions()
  _play_animation("Walk")
  if elapsed_state_time > _state_length:
    _state_length = _vary(wait_time)
    _change_state(state_pause)


func state_pause(_delta: float) -> void:
  velocity = Vector2.ZERO
  _check_collisions()
  _show_idle()
  if elapsed_state_time > _state_length:
    _change_state(state_default)


# The way to walk next. Override to steer the wandering.
func _wander_direction() -> Vector2:
  return _get_random_direction()


# -------------------
# Helpers for the behaviors in data/actors/enemies/behaviors/.

# The player, or null when there isn't one (such as during a room reset).
func _player() -> Node2D:
  return get_tree().get_first_node_in_group("player") as Node2D


# From us to the player, or zero when there's no player.
func _to_player() -> Vector2:
  var player: Node2D = _player()
  return player.global_position - global_position if player else Vector2.ZERO


func _player_within(distance: float) -> bool:
  var player: Node2D = _player()
  return player != null and global_position.distance_to(player.global_position) <= distance


# The orthogonal direction along the longer axis of vector.
static func _axis_of(vector: Vector2) -> Vector2:
  if absf(vector.x) > absf(vector.y):
    return Vector2(signf(vector.x), 0)
  if vector.y != 0:
    return Vector2(0, signf(vector.y))
  return Vector2.DOWN


# time, give or take 40%, so a room of the same enemy doesn't move in step.
static func _vary(time: float) -> float:
  return time * randf_range(0.6, 1.4)


# Whether we can be hit and touched, and block the player. Off for an enemy
# that's underground, under water or not up yet.
func _set_tangible(on: bool) -> void:
  set_collision_layer_value(BODY_LAYERS["Enemy"], on)
  set_collision_mask_value(BODY_LAYERS["Player"], on)
  if hurtbox:
    hurtbox.set_deferred("monitorable", on)
    hurtbox.set_deferred("monitoring", on)


# Draws us height px off the ground, for hops.
func _set_height(height: float) -> void:
  sprite.offset.y = -height


# How long a non-looping animation takes to play through once.
func _animation_length(animation: String) -> float:
  var frames: SpriteFrames = sprite.sprite_frames
  var total: float = 0.0
  for i: int in frames.get_frame_count(animation):
    total += frames.get_frame_duration(animation, i)
  return total / frames.get_animation_speed(animation)


# -------------------
# Actor overrides

# Plays animation for the way we face. Not every enemy is drawn every way,
# so it falls back: sideways to Down, up or down to Side, then to the bare
# name. Side animations flip to face left or right.
func _play_animation(animation: String) -> void:
  var frames: SpriteFrames = sprite.sprite_frames
  var horizontal: bool = move_direction.x != 0
  var suffixes: Array[String] = ["Side", "Down", ""]
  if not horizontal:
    suffixes = [sprite_direction, "Down", "Side", ""]
  for suffix: String in suffixes:
    if not frames.has_animation(animation + suffix):
      continue
    sprite.play(animation + suffix)
    if suffix != "Side":
      sprite.flip_h = false
    elif horizontal:
      sprite.flip_h = (move_direction.x < 0) != side_faces_left
    return
  push_warning("%s has no %s animation" % [name, animation])


# Standing still: the first frame of the walk for the way we face.
func _show_idle() -> void:
  _play_animation(_walk_animation())
  sprite.stop()


func _try_fall_into_pit() -> bool:
  if ignores_pits:
    return false
  return super._try_fall_into_pit()


func hit(amount: float, pos: Vector2) -> void:
  _set_height(0)
  super.hit(amount, pos)


# Swaps in a copy of our SpriteFrames whose regions are moved down to
# palette's color band.
func _apply_palette() -> void:
  if palette == 0:
    return
  var source: SpriteFrames = sprite.sprite_frames
  var by_palette: Dictionary = _palette_cache.get_or_add(source, {})
  if not by_palette.has(palette):
    by_palette[palette] = _recolored(source, palette * PALETTE_STRIDE)
  sprite.sprite_frames = by_palette[palette]


static func _recolored(source: SpriteFrames, offset: int) -> SpriteFrames:
  var frames: SpriteFrames = SpriteFrames.new()
  frames.remove_animation(&"default")
  for animation: StringName in source.get_animation_names():
    frames.add_animation(animation)
    frames.set_animation_loop(animation, source.get_animation_loop(animation))
    frames.set_animation_speed(animation, source.get_animation_speed(animation))
    for i: int in source.get_frame_count(animation):
      var texture: Texture2D = source.get_frame_texture(animation, i)
      var atlas: AtlasTexture = texture as AtlasTexture
      if atlas:
        atlas = atlas.duplicate() as AtlasTexture
        atlas.region.position.y += offset
        texture = atlas
      frames.add_frame(animation, texture, source.get_frame_duration(animation, i))
  return frames
