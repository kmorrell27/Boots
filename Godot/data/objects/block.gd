class_name Block
extends CharacterBody2D

enum State { MOVING, STATIC, FALLING }

# Pushed into a pit, as in LADX (see docs/ladx_reference.md). In frames.
# The block sits still for a moment, then shrinks away in 16-frame steps.
const FALL_DELAY_FRAMES: int = 8
const FALL_STEP_FRAMES: int = 16
const FALL_SCALES: Array[float] = [1.0, 0.75, 0.5, 0.5]

@export var push_count: int = -1

var state: State = State.STATIC
var old_position: Vector2
var new_position: Vector2
var move_timer: float = 0.0
var original_position: Vector2
var original_push_count: int
var fall_frames: int = 0

@onready var ray: RayCast2D = $RayCast2D
@onready var sprite: Sprite2D = $Sprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D


func _enter_tree() -> void:
  original_position = position
  original_push_count = push_count


func _ready() -> void:
  add_to_group("resettable")
  old_position = position


func _process(delta: float) -> void:
  if state == State.MOVING:
    move_timer += delta * 2
    if move_timer > 1:
      move_timer = 1.0
    position = old_position.lerp(new_position, move_timer)
    if position == new_position:
      finish()


func _physics_process(_delta: float) -> void:
  if state != State.FALLING:
    return
  fall_frames += 1
  var step: int = floori(float(fall_frames - FALL_DELAY_FRAMES) / FALL_STEP_FRAMES)
  if step < 0:
    return
  if step >= FALL_SCALES.size():
    hide()
    return
  sprite.scale = Vector2.ONE * FALL_SCALES[step]


func maybe_push(body: Node2D) -> void:
  if (body is Player and push_count != 0 and state == State.STATIC):
    new_position = \
    (body.position - position).snapped(Vector2(16, 16)) * -1
    ray.target_position = new_position
    ray.force_raycast_update()
    if not ray.is_colliding():
      new_position = new_position + position
      state = State.MOVING
      (body as Player).push_timer = 0
  if (push_count > 0):
    push_count -= 1


func finish() -> void:
  old_position = position
  new_position = Vector2.ZERO
  state = State.STATIC
  move_timer = 0
  var map: Map = Map.containing(self)
  if map and map.is_pit(global_position):
    _fall()


func _fall() -> void:
  state = State.FALLING
  fall_frames = 0
  collision.set_deferred("disabled", true)


func _reset() -> void:
  position = original_position
  push_count = original_push_count
  old_position = position
  new_position = Vector2.ZERO
  state = State.STATIC
  move_timer = 0
  fall_frames = 0
  sprite.scale = Vector2.ONE
  collision.set_deferred("disabled", false)
  show()
