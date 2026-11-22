class_name Liftable
extends Area2D
## Something the player can pick up, carry overhead and throw.
##
## Throw physics follow Link's Awakening (LADX-Disassembly:
## bank14 "Data_014_5313" throw speeds, bank3 "BouncingEntityPhysics",
## "EntityBounceOffWallX/Y"). The game measures speed in 1/16 px per frame
## at 60fps; the constants below convert that to px/s.

## Emitted when picked up (a bomb pauses its fuse).
signal lifted
## Emitted when thrown or dropped, so the owner can react (a bomb resets
## its fuse).
signal thrown
## Emitted each time the object bounces off the ground.
signal bounced
## Emitted just before a shattering object is freed.
signal shattered

const FPS: float = 60.0
const SOLID_LAYER: int = 1
## Each frame vertical speed drops by 2/16 px/frame.
const GRAVITY: float = 2.0 / 16.0 * FPS * FPS
## Height of the object over the carrier's head.
const CARRY_HEIGHT: float = 12.0
## LADX lifts in two 4-frame steps: in front of Link, then halfway up, then
## overhead.
const LIFT_STEP_TIME: float = 4.0 / FPS
## A landing bounces only if half the falling speed is at least 7/16 px/frame.
## Slower than that and the object stops dead.
const MIN_BOUNCE_SPEED: float = 7.0 / 16.0 * FPS
## Horizontal speeds below 1/16 px/frame round down to zero.
const MIN_SPEED: float = 1.0 / 16.0 * FPS
## Hitting a wall negates the speed on that axis and divides it by 8, so a
## thrown object drops at the wall with a small rebound.
const WALL_REBOUND: float = -1.0 / 8.0

@export var bouncy: bool = false
## Breaks the first time it lands or hits a wall, like LADX pots and rocks
## ("LiftableRockEntityHandler").
@export var shatters: bool = false
@export var shatter_sfx: AudioStream
@export var shatter_vfx: SpriteFrames
@export var sprite: Node2D
@export var collision: CollisionShape2D
## Horizontal speed of a throw in px/s. LADX: 1.5 px/frame for bombs,
## 3 px/frame for pots and rocks.
@export var throw_speed: float = 3.0 * FPS
## Upward speed at the start of a throw in px/s. LADX: 1 px/frame for bombs,
## 0.25 px/frame for pots and rocks.
@export var throw_lift: float = 0.25 * FPS
@export var bounce_sfx: AudioStream

var current_state: Callable = state_default
var elapsed_state_time: float = 0.0
var carrier: Actor
var carrier_sprite: Node2D
var velocity: Vector2 = Vector2.ZERO
var z: float = 0.0
var z_velocity: float = 0.0
var _lift_start: Vector2
var _body_layer: int = 0

## The node that actually moves. A Liftable is usually a child of the
## object it lifts (e.g. the bomb).
@onready var body: Node2D = get_parent() as Node2D


func _ready() -> void:
  set_collision_layer_value(1, false)
  set_collision_layer_value(4, true) # "Liftable", seen by the player's ray


func _physics_process(delta: float) -> void:
  current_state.call(delta)
  elapsed_state_time += delta
  if sprite:
    sprite.position.y = -z


func state_default(_delta: float) -> void:
  pass


func state_pick_up(_delta: float) -> void:
  if not _carrier_valid():
    drop()
    return
  var facing: Vector2 = carrier.move_direction
  if elapsed_state_time < LIFT_STEP_TIME:
    body.global_position = _lift_start
    z = 0
  elif elapsed_state_time < LIFT_STEP_TIME * 2:
    body.global_position = carrier.global_position + facing * 6
    z = CARRY_HEIGHT / 2
  else:
    _change_state(state_carried)
    state_carried(_delta)


func state_carried(_delta: float) -> void:
  if not _carrier_valid():
    drop()
    return
  body.global_position = carrier.global_position
  # Follow the carrier's sprite up when they jump
  z = CARRY_HEIGHT - carrier_sprite.position.y


func state_airborne(delta: float) -> void:
  var hit_x: bool = _move_axis(Vector2(velocity.x * delta, 0))
  var hit_y: bool = _move_axis(Vector2(0, velocity.y * delta))
  if shatters and (hit_x or hit_y):
    _shatter()
    return

  z += z_velocity * delta
  z_velocity -= GRAVITY * delta
  if z > 0:
    return

  # Landed
  z = 0
  if shatters:
    _shatter()
    return
  var bounce_speed: float = -z_velocity / 2
  if bouncy and bounce_speed >= MIN_BOUNCE_SPEED:
    z_velocity = bounce_speed
    velocity *= 0.5
    if velocity.length() < MIN_SPEED:
      velocity = Vector2.ZERO
    if bounce_sfx:
      Sound.play(bounce_sfx)
    bounced.emit()
    return

  velocity = Vector2.ZERO
  z_velocity = 0
  _set_body_solid(true)
  _change_state(state_default)


func state_shattered(_delta: float) -> void:
  pass


func can_be_lifted() -> bool:
  return current_state == state_default


func lift(new_carrier: Actor) -> void:
  carrier = new_carrier
  carrier_sprite = new_carrier.sprite
  # Don't block the carrier's own ray while it's overhead
  carrier.ray.add_exception(self)
  _lift_start = body.global_position
  velocity = Vector2.ZERO
  # A solid object (like a pot) would trap its carrier
  _set_body_solid(false)
  _change_state(state_pick_up)
  lifted.emit()


## Throw in the carrier's facing direction.
func throw() -> void:
  if not _carrier_valid():
    drop()
    return
  _launch(carrier.move_direction * throw_speed, throw_lift)


## Let go without throwing (e.g. the carrier got hit). Falls straight down.
func drop() -> void:
  _launch(Vector2.ZERO, 0)


func _launch(new_velocity: Vector2, new_z_velocity: float) -> void:
  _release_carrier()
  velocity = new_velocity
  z_velocity = new_z_velocity
  _change_state(state_airborne)
  thrown.emit()


func _release_carrier() -> void:
  if _carrier_valid():
    carrier.ray.remove_exception(self)
  carrier = null
  carrier_sprite = null


func _carrier_valid() -> bool:
  return is_instance_valid(carrier) and is_instance_valid(carrier_sprite)


# Turns the parent's collision off while lifted and back on when it lands.
# Only applies if the parent is a physics body, like a pot.
func _set_body_solid(solid: bool) -> void:
  var physics_body: PhysicsBody2D = body as PhysicsBody2D
  if physics_body == null:
    return
  if solid:
    physics_body.collision_layer = _body_layer
  elif physics_body.collision_layer != 0:
    _body_layer = physics_body.collision_layer
    physics_body.collision_layer = 0


func _shatter() -> void:
  _change_state(state_shattered)
  if shatter_sfx:
    Sound.play(shatter_sfx)
  if shatter_vfx:
    var fx: AnimatedSprite2D = AnimatedSprite2D.new()
    fx.sprite_frames = shatter_vfx
    fx.animation_finished.connect(fx.queue_free)
    fx.position = body.position
    body.get_parent().add_child(fx)
    fx.play()
  shattered.emit()
  body.queue_free()


# Moves the body along one axis, stopping at solid walls. Walls are tested at
# ground level regardless of height, like LADX. Returns whether it hit a wall.
func _move_axis(motion: Vector2) -> bool:
  if motion == Vector2.ZERO:
    return false
  var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
  query.shape = collision.shape
  query.transform = collision.global_transform
  query.motion = motion
  query.collision_mask = 1 << (SOLID_LAYER - 1)
  var result: PackedFloat32Array = (
    get_world_2d().direct_space_state.cast_motion(query)
  )
  var safe: float = result[0]
  body.global_position += motion * safe
  if safe >= 1.0:
    return false
  if motion.x != 0:
    velocity.x *= WALL_REBOUND
  else:
    velocity.y *= WALL_REBOUND
  return true


func _change_state(new_state: Callable) -> void:
  elapsed_state_time = 0
  current_state = new_state
