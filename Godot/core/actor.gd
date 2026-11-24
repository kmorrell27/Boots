@icon("res://editor/svg/Actor.svg")
class_name Actor
extends CharacterBody2D

signal on_hit
# Emitted when the actor is killed or otherwise lost (drowned, fallen), but
# not when it's simply removed, such as a room resetting its enemies.
signal defeated

static var SHADER: Shader = preload("res://data/vfx/actor.gdshader")
static var DEATH_FX: SpriteFrames = preload("res://data/vfx/enemy_death.tres")
static var DROWN_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Wade1.wav")
static var DROWN_VFX: SpriteFrames = preload("res://data/vfx/drown.tres")
static var LAND_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Land.wav")
static var KB_TIME: float = 0.2
static var KB_AMT: int = 100

const DIRECTION_NAMES: Dictionary = {
  Vector2.LEFT: "Left",
  Vector2.RIGHT: "Right",
  Vector2.UP: "Up",
  Vector2.DOWN: "Down",
}

@export_enum("Enemy", "Player") var actor_type: String
@export var speed: float = 70.0
@export var hearts: float = 1.0
@export var damage: float = 0.5
@export var hit_sfx: AudioStreamWAV = preload("res://data/sfx/LA_Enemy_Hit.wav")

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
var ray: RayCast2D
var is_defending: bool = false

@onready var health: float = hearts
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
  sprite.material = ShaderMaterial.new()
  (sprite.material as ShaderMaterial).shader = SHADER

  ray = RayCast2D.new()
  ray.target_position = Vector2.ZERO
  ray.hit_from_inside = true
  ray.collide_with_areas = true
  ray.set_collision_mask_value(3 if actor_type == "Player" else 2, true) # collides with entities
  add_child(ray)

  set_collision_layer_value(1, false)
  set_collision_layer_value(2 if actor_type == "Player" else 3, true)
  add_to_group("actor")


func _physics_process(delta: float) -> void:
  _state_process(delta)


func state_default(_delta: float) -> void:
  pass


func state_hurt(_delta: float) -> void:
  _set_hurt_flash(true)
  move_and_slide()

  if elapsed_state_time > KB_TIME:
    if health <= 0:
      _die()
    else:
      _change_state(state_default)


# Knocked back without taking damage.
func state_bounce(_delta: float) -> void:
  move_and_slide()

  if elapsed_state_time > KB_TIME:
    _change_state(state_default)


func state_drown(_delta: float) -> void:
  Sound.play(DROWN_SFX)
  _oneshot_vfx(DROWN_VFX)
  defeated.emit()
  queue_free()


func drown() -> void:
  _change_state(state_drown)


# Setup hit state and switch
func hit(amount: float, pos: Vector2) -> void:
  velocity = (position - pos).normalized() * KB_AMT
  health -= amount
  Sound.play(hit_sfx)
  emit_signal("on_hit", health)
  _change_state(state_hurt if amount > 0 else state_bounce)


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
  if velocity:
    _aim_collision_probes(velocity.normalized())

  if not ray.is_colliding():
    return
  var other: Object = ray.get_collider()
  var map: Map = Map.of(other)
  if map:
    var on_step: String = map.on_step(self)
    if on_step and has_method(on_step):
      call(on_step)
  elif other is Actor:
    _touch_actor(other as Actor)
  elif other is Action:
    _touch_action(other as Action)
  elif other is LockedDoor:
    (other as LockedDoor).maybe_unlock(self)
  elif other is Block:
    if push_timer >= 1:
      (other as Block).maybe_push(self)


# Points the ray ahead of us and nudges the collider toward direction.
func _aim_collision_probes(direction: Vector2) -> void:
  var ray_offset: int = 2
  var ray_length: int = 12
  var collision_offset: int = 1

  ray.position = direction * -ray_offset
  ray.target_position = direction * ray_length

  if direction.x != 0 and collision.position.x != direction.x and not \
  test_move(transform, Vector2(direction.x, 0)):
    collision.position.x = direction.x * collision_offset
  if direction.y != 0 and collision.position.y != direction.y and not \
  test_move(transform, Vector2(0, direction.y)):
    collision.position.y = direction.y * collision_offset


func _touch_actor(actor: Actor) -> void:
  if actor.actor_type == actor_type or actor.damage <= 0:
    return
  if _blocks(actor):
    actor.hit(0, position)
  else:
    hit(actor.damage, actor.position)


func _touch_action(action: Action) -> void:
  if action.actor_type == actor_type or action.damage <= 0:
    return
  if _blocks(action):
    _bounce_or_cleanup(action)
    return
  hit(action.damage, action.position)
  # TODO - Make this a subclass I can check against
  if action.has_method("cleanup"):
    action.call("cleanup")


# Whether our shield stops other: we're defending and it's on the side
# we're facing.
func _blocks(other: Node2D) -> bool:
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


func _bounce_or_cleanup(action: Action) -> void:
  if action.has_method("bounce"):
    action.call("bounce")
  elif action.has_method("cleanup"):
    action.call("cleanup")
