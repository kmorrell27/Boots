@icon("res://editor/svg/Actor.svg")
class_name Actor
extends CharacterBody2D

signal on_hit
# Emitted when the actor is killed or otherwise lost (drowned, fallen), but
# not when it's simply removed, such as a room resetting its enemies.
signal defeated
# Emitted when a walk_to() arrives (or gives up, see SCRIPT_STUCK_TIME).
signal script_step_done

static var SHADER: Shader = preload("res://data/vfx/actor.gdshader")
static var DEATH_FX: SpriteFrames = preload("res://data/vfx/enemy_death.tres")
static var DROWN_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Wade1.wav")
static var DROWN_VFX: SpriteFrames = preload("res://data/vfx/drown.tres")
static var LAND_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Land.wav")
# Invincibility flashes the hurt palette on and off every 4 frames, as LADX
# does with wInvincibilityCounter & 4.
const INVINCIBLE_FLASH_FRAMES: int = 4

# Enemies and pits, as in LADX (see docs/ladx_reference.md, "Other entities
# and pits"). Walking, a pit is a wall; knocked back, an enemy falls in.
# How far ahead of our center a walking enemy checks for a pit.
const PIT_WALL_PROBE: float = 6.0
# The fall, in frames: pit_fall_delay frames still, then shrinking steps.
const PIT_FALL_STEP_FRAMES: int = 16
const PIT_FALL_SCALES: Array[float] = [1.0, 0.75, 0.5, 0.5]
# Drift toward the pit's center during each step, in px/frame.
const PIT_FALL_DRIFT: Array[float] = [6.0 / 16, 3.0 / 16, 1.0 / 16, 0.0]

# A scripted walk that makes no headway for this long gives up, so a
# cutscene can't hang on a wall.
const SCRIPT_STUCK_TIME: float = 0.5
# The physics layer each kind of actor's body is on.
const BODY_LAYERS: Dictionary[String, int] = { "Player": 2, "Enemy": 3, "NPC": 5 }
# Contact damage. Each side's hurtbox sits on its own layer and watches the
# other's, as LADX checks overlapping boxes regardless of facing. The bodies
# are solid to each other and never overlap, so a hurtbox is the body's
# shape grown by HURTBOX_MARGIN px each side. NPCs have none.
const HURTBOX_LAYERS: Dictionary[String, int] = { "Player": 6, "Enemy": 7 }
const HURTBOX_MARGIN: float = 1.0

const DIRECTION_NAMES: Dictionary = {
  Vector2.LEFT: "Left",
  Vector2.RIGHT: "Right",
  Vector2.UP: "Up",
  Vector2.DOWN: "Down",
}

@export_enum("Enemy", "Player", "NPC") var actor_type: String
@export var speed: float = 70.0
@export var hearts: float = 1.0
@export var damage: float = 0.5
@export var hit_sfx: AudioStreamWAV = preload("res://data/sfx/LA_Enemy_Hit.wav")
# Frames an enemy keeps going after being knocked into a pit before it
# starts to shrink, and how fast its animation runs meanwhile.
@export var pit_fall_delay: int = 8
@export var pit_fall_anim_speed: float = 1.0

# Getting hit (see docs/ladx_reference.md, "Getting hit"): knocked away from
# the hit at knockback_speed for knockback_time, out of our own control,
# then immune to further hits until invincible_time after the hit. These
# are LADX's enemy values (sword recoil $30 for 10 frames, no invincibility
# beyond that); the player sets its own in _init.
var knockback_speed: float = 180.0
var knockback_time: float = 10.0 / 60
var invincible_time: float = 0.0
var _invincible_left: float = 0.0
var current_action_node: Action = null
var current_state: Callable = state_default
var last_state: Callable = state_default
var elapsed_state_time: float = 0.0
# The orthogonal direction the actor is facing.
var move_direction: Vector2 = Vector2.DOWN
# Name of move_direction ("Left", "Right", "Up", "Down"), used to build
# animation names.
var sprite_direction: String:
  get:
    return DIRECTION_NAMES.get(move_direction, "Down")
var charging: bool = false
var hurtbox: Area2D
var is_defending: bool = false
var _pit_fall_frames: int = 0
var _pit_center: Vector2
# Under a cutscene's control (see core/cutscene.gd): the actor ignores its
# own input or AI and can't be hurt, and walk_to() and face() move it.
var scripted: bool = false
var _script_target: Vector2
var _script_speed: float
var _script_stuck_time: float = 0.0

@onready var health: float = hearts
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
  sprite.material = ShaderMaterial.new()
  (sprite.material as ShaderMaterial).shader = SHADER

  _make_hurtbox()

  set_collision_layer_value(1, false)
  set_collision_layer_value(BODY_LAYERS[actor_type], true)
  add_to_group("actor")


func _physics_process(delta: float) -> void:
  _state_process(delta)
  _update_invincibility(delta)


func is_invincible() -> bool:
  return _invincible_left > 0


# Counts down invincibility, flashing meanwhile. Runs after the state, so it
# also overrides state_hurt's steady flash.
func _update_invincibility(delta: float) -> void:
  if _invincible_left <= 0:
    return
  _invincible_left -= delta
  var frames_left: int = ceili(_invincible_left * 60)
  _set_hurt_flash(_invincible_left > 0 and frames_left & INVINCIBLE_FLASH_FRAMES != 0)


func state_default(_delta: float) -> void:
  pass


func state_hurt(_delta: float) -> void:
  _set_hurt_flash(true)
  move_and_slide()
  if _try_fall_into_pit():
    return

  if elapsed_state_time > knockback_time:
    if health <= 0:
      _die()
    else:
      _change_state(state_default)


# Knocked back without taking damage.
func state_bounce(_delta: float) -> void:
  move_and_slide()
  if _try_fall_into_pit():
    return

  if elapsed_state_time > knockback_time:
    _change_state(state_default)


func state_drown(_delta: float) -> void:
  Sound.play(DROWN_SFX)
  _oneshot_vfx(DROWN_VFX)
  defeated.emit()
  queue_free()


func drown() -> void:
  _change_state(state_drown)


func state_pit_fall(_delta: float) -> void:
  _pit_fall_frames += 1
  if _pit_fall_frames <= pit_fall_delay:
    return
  var shrink_frames: int = _pit_fall_frames - pit_fall_delay - 1
  var step: int = floori(float(shrink_frames) / PIT_FALL_STEP_FRAMES)
  if step >= PIT_FALL_SCALES.size():
    defeated.emit()
    queue_free()
    return
  sprite.stop()
  sprite.speed_scale = 1.0
  sprite.scale = Vector2.ONE * PIT_FALL_SCALES[step]
  global_position = global_position.move_toward(_pit_center, PIT_FALL_DRIFT[step])


# move_and_slide() for walking, except an enemy on the ground treats pits
# as walls. Returns whether a wall or pit stopped us.
func _move_on_ground() -> bool:
  var start: Vector2 = global_position
  move_and_slide()
  if actor_type == "Enemy" and velocity != Vector2.ZERO:
    var map: Map = Map.containing(self)
    var probe: Vector2 = global_position + velocity.normalized() * PIT_WALL_PROBE
    if map and map.is_pit(probe):
      global_position = start
      return true
  return _blocked_head_on()


# Whether this frame's move_and_slide() ran into something facing our
# velocity. is_on_wall() alone is also true while sliding along a wall
# we're flush against, which made walkers reverse every frame.
func _blocked_head_on() -> bool:
  var dir: Vector2 = velocity.normalized()
  for i: int in get_slide_collision_count():
    if get_slide_collision(i).get_normal().dot(dir) < -0.5:
      return true
  return false


# A knocked-back enemy whose center is over a pit falls in.
func _try_fall_into_pit() -> bool:
  if actor_type != "Enemy":
    return false
  var map: Map = Map.containing(self)
  if map == null or not map.is_pit(global_position):
    return false
  _pit_center = map.cell_center(global_position)
  _pit_fall_frames = 0
  velocity = Vector2.ZERO
  collision.set_deferred("disabled", true)
  if hurtbox:
    hurtbox.set_deferred("monitorable", false)
  _change_state(state_pit_fall)
  sprite.speed_scale = pit_fall_anim_speed
  sprite.play()
  return true


# Setup hit state and switch
func hit(amount: float, pos: Vector2) -> void:
  if scripted or current_state == state_pit_fall or is_invincible():
    return
  velocity = (position - pos).normalized() * knockback_speed
  if amount > 0:
    _invincible_left = invincible_time
  health -= amount
  Sound.play(hit_sfx)
  emit_signal("on_hit", health)
  _change_state(state_hurt if amount > 0 else state_bounce)


# -------------------
# Cutscene control. A cutscene awaits these:
#   await actor.walk_to(pos)
# Call walk_to() without await to start a walk and carry on, for example to
# move two actors at once.

# Takes the actor over, standing still, until release().
func hold() -> void:
  scripted = true
  velocity = Vector2.ZERO
  _change_state(state_scripted_idle)


# Hands the actor back to its own input or AI.
func release() -> void:
  if not scripted:
    return
  scripted = false
  _change_state(state_default)


# Walks in a straight line to target, a global position. Route around walls
# with several calls.
func walk_to(target: Vector2, walk_speed: float = speed) -> void:
  scripted = true
  _script_target = target
  _script_speed = walk_speed
  _script_stuck_time = 0.0
  _change_state(state_scripted_walk)
  # A frozen actor (one the room code hasn't woken) would never arrive and
  # hang the cutscene. Say so and put it there instead.
  if not is_physics_processing():
    push_warning("%s is frozen; placing it at %s" % [name, target])
    global_position = target
    _change_state(state_scripted_idle)
    return
  await script_step_done


# Turns to an orthogonal direction.
func face(dir: Vector2) -> void:
  move_direction = dir
  _show_idle()


# Turns to look at a global position, along the longer axis.
func face_toward(pos: Vector2) -> void:
  var to_pos: Vector2 = pos - global_position
  if absf(to_pos.x) > absf(to_pos.y):
    face(Vector2(signf(to_pos.x), 0))
  elif to_pos.y != 0:
    face(Vector2(0, signf(to_pos.y)))


func state_scripted_idle(_delta: float) -> void:
  _show_idle()


func state_scripted_walk(delta: float) -> void:
  var to_target: Vector2 = _script_target - global_position
  var step: float = _script_speed * delta
  if to_target.length() <= step:
    global_position = _script_target
    _finish_script_step()
    return
  velocity = to_target.normalized() * _script_speed
  _update_sprite_direction(velocity)
  var before: Vector2 = global_position
  move_and_slide()
  _play_animation(_walk_animation())
  if global_position.distance_to(before) < step * 0.25:
    _script_stuck_time += delta
    if _script_stuck_time >= SCRIPT_STUCK_TIME:
      push_warning("%s couldn't reach %s" % [name, _script_target])
      _finish_script_step()
  else:
    _script_stuck_time = 0.0


func _finish_script_step() -> void:
  velocity = Vector2.ZERO
  _change_state(state_scripted_idle)
  script_step_done.emit()


# The walk cycle for scripted walks.
func _walk_animation() -> String:
  return "Walk"


# Standing still: the Stand animation if there is one, else the first frame
# of the walk.
func _show_idle() -> void:
  var suffix: String = "Side" if move_direction.x != 0 else sprite_direction
  if sprite.sprite_frames.has_animation("Stand" + suffix):
    _play_animation("Stand")
  else:
    _play_animation(_walk_animation())
  sprite.stop()


# -------------------
# State machine stuff
func _state_process(delta: float) -> void:
  current_state.call(delta)
  last_state = current_state
  elapsed_state_time += delta


func _change_state(new_state: Callable) -> void:
  if current_action_node is Action:
    current_action_node.deactivate(self)
    current_action_node = null
  # state_hurt turns the flash back on every frame, so clearing it here
  # guarantees it never outlives the hurt state
  _set_hurt_flash(false)
  elapsed_state_time = 0
  current_state = new_state


# -------------------
# Sets move_direction to the last orthogonal direction of vector.
func _update_sprite_direction(vector: Vector2) -> void:
  # If the direction we're already going is still valid then don't do anything
  if vector.dot(move_direction) > 0:
    return
  if vector.x != 0:
    move_direction = Vector2(signf(vector.x), 0)
  elif vector.y != 0:
    move_direction = Vector2(0, signf(vector.y))


# Plays an animation from a directioned set.
func _play_animation(animation: String) -> void:
  var suffix: String = "Side" if move_direction.x != 0 else sprite_direction
  sprite.play(animation + suffix)
  sprite.flip_h = move_direction == Vector2.LEFT


func _set_hurt_flash(on: bool) -> void:
  (sprite.material as ShaderMaterial).set_shader_parameter("is_hurt", on)


func _die() -> void:
  Sound.play(preload("res://data/sfx/LA_Enemy_Die.wav"))
  _oneshot_vfx(DEATH_FX)
  defeated.emit()
  queue_free()


# Instances item and passes self as its user.
func _use_item(item: PackedScene) -> Node:
  var instance: Action = item.instantiate()
  get_parent().add_child(instance)
  instance.activate(self)
  return instance


# Returns a random orthogonal direction.
func _get_random_direction() -> Vector2:
  return DIRECTION_NAMES.keys().pick_random()


func _check_collisions(push_timer: float = 0.0) -> void:
  _touch_overlapping_actors()
  _push_against_solids(push_timer)
  if velocity:
    _lean_collider(velocity.normalized())
  _run_tile_trigger()


# Calls the method named by the on_step property of the tile under us (such
# as "drown" on deep water), if we have one.
func _run_tile_trigger() -> void:
  var map: Map = Map.containing(self)
  if map == null:
    return
  var on_step: String = map.on_step(self)
  if on_step and has_method(on_step):
    call(on_step)


# Doors and blocks we walked into this frame, facing them, as LADX
# requires. Uses the last move_and_slide()'s contacts, so they're only ever
# things actually touching us, never something behind them.
func _push_against_solids(push_timer: float) -> void:
  if velocity == Vector2.ZERO:
    return
  var seen: Array[Object] = []
  for i: int in get_slide_collision_count():
    var hit_info: KinematicCollision2D = get_slide_collision(i)
    var other: Object = hit_info.get_collider()
    if other in seen or hit_info.get_normal().dot(move_direction) >= -0.5:
      continue
    seen.append(other)
    if other is LockedDoor:
      (other as LockedDoor).maybe_unlock(self)
    elif other is Block and push_timer >= 1:
      (other as Block).maybe_push(self)


# Shifts our collision shape 1 px toward direction, where there's room, so
# the body leads slightly the way we're going.
func _lean_collider(direction: Vector2) -> void:
  var collision_offset: int = 1
  if direction.x != 0 and collision.position.x != direction.x and not \
  test_move(transform, Vector2(direction.x, 0)):
    collision.position.x = direction.x * collision_offset
  if direction.y != 0 and collision.position.y != direction.y and not \
  test_move(transform, Vector2(0, direction.y)):
    collision.position.y = direction.y * collision_offset


func _make_hurtbox() -> void:
  if not HURTBOX_LAYERS.has(actor_type):
    return
  hurtbox = Area2D.new()
  hurtbox.name = "Hurtbox"
  hurtbox.collision_layer = 0
  hurtbox.collision_mask = 0
  hurtbox.set_collision_layer_value(HURTBOX_LAYERS[actor_type], true)
  for other_type: String in HURTBOX_LAYERS:
    if other_type != actor_type:
      hurtbox.set_collision_mask_value(HURTBOX_LAYERS[other_type], true)
  var shape_node: CollisionShape2D = CollisionShape2D.new()
  shape_node.shape = _grown_shape(collision.shape, HURTBOX_MARGIN)
  shape_node.position = collision.position
  shape_node.rotation = collision.rotation
  hurtbox.add_child(shape_node)
  add_child(hurtbox)


# A copy of shape grown by margin on every side.
static func _grown_shape(shape: Shape2D, margin: float) -> Shape2D:
  var grown: Shape2D = shape.duplicate()
  if grown is RectangleShape2D:
    (grown as RectangleShape2D).size += Vector2.ONE * margin * 2
  elif grown is CircleShape2D:
    (grown as CircleShape2D).radius += margin
  elif grown is CapsuleShape2D:
    (grown as CapsuleShape2D).radius += margin
    (grown as CapsuleShape2D).height += margin * 2
  else:
    push_warning("Hurtbox can't grow a %s; using it as is" % shape.get_class())
  return grown


# Touches every opposing actor whose hurtbox overlaps ours.
func _touch_overlapping_actors() -> void:
  if hurtbox == null:
    return
  var state: Callable = current_state
  for area: Area2D in hurtbox.get_overlapping_areas():
    var other: Actor = area.get_parent() as Actor
    if other:
      _touch_actor(other)
    # Hurt or bounced: one touch a frame.
    if current_state != state:
      return


func _touch_actor(actor: Actor) -> void:
  if actor.actor_type == actor_type or actor.damage <= 0:
    return
  if blocks(actor):
    actor.hit(0, position)
  else:
    hit(actor.damage, actor.position)


# Whether our shield stops other: we're defending and it's on the side
# we're facing.
func blocks(other: Node2D) -> bool:
  return (
    is_defending
    and (other.global_position - global_position).dot(move_direction) > 0
  )


func _oneshot_vfx(frames: SpriteFrames) -> void:
  var new_fx: AnimatedSprite2D = AnimatedSprite2D.new()
  new_fx.animation_finished.connect(new_fx.queue_free)
  new_fx.position = position
  new_fx.sprite_frames = frames
  new_fx.play()
  get_parent().add_child(new_fx)
