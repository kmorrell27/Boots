class_name GridCamera
extends Camera2D

signal scroll_started
signal scroll_completed

const DEFAULT_LIMIT_RECT: Rect2 = Rect2(-10000000, -10000000, 10000000, 10000000)
const CELL_SIZE: Vector2 = Vector2(256, 144)
const VIEWPORT_SIZE: Vector2 = Vector2(256, 144)
const SCROLL_DURATION: float = 0.5
# Link's Awakening's shake: one step per frame, 2 px each way along one axis.
const SHAKE_PATTERN: Array[float] = [0, 2, 0, -2]
# Default speed of a cutscene pan, in px/s.
const PAN_SPEED: float = 64.0

@export var target: Node2D

var grid_position: Vector2:
  get:
    return world_to_grid(position)
var limit_rect: Rect2 = DEFAULT_LIMIT_RECT:
  set = _set_limit_rectangle
var _shake_frames: int = 0
var _shake_axis: Vector2 = Vector2.ZERO
# Set while a cutscene holds the camera with pan_to(): it stops following
# target and changing rooms until return_to_target().
var panning: bool = false
var _pan_tween: Tween

@onready var last_grid_position: Vector2 = world_to_grid(target.position)


func _init() -> void:
  process_mode = Node.PROCESS_MODE_ALWAYS


# Initialize the camera and set its initial limit_rect
func _ready() -> void:
  var origin: Vector2 = last_grid_position * CELL_SIZE
  limit_rect = Rect2(origin, origin + CELL_SIZE)

  await get_tree().physics_frame # takes 2 frames for tilemap entities to initialize
  await get_tree().physics_frame # make a signal for tilemap ready to await here

  emit_signal("scroll_completed")


# Update the camera's position and scroll if necessary
func _physics_process(_delta: float) -> void:
  # offset isn't clamped by the camera limits, so the shake shows at room edges
  if _shake_frames > 0:
    _shake_frames -= 1
    offset = _shake_axis * SHAKE_PATTERN[_shake_frames % SHAKE_PATTERN.size()]

  if panning:
    return

  var target_grid_position: Vector2 = world_to_grid(target.position)
  position = target.position

  if target_grid_position != last_grid_position:
    scroll_screen()
    last_grid_position = target_grid_position


# Shakes the screen back and forth along direction's axis.
func shake(direction: Vector2, frames: int) -> void:
  _shake_axis = direction.abs()
  _shake_frames = frames


# Scroll the camera smoothly to the new position
func scroll_screen() -> void:
  emit_signal("scroll_started")
  get_tree().paused = true
  set_physics_process(false)

  var target_origin: Vector2 = world_to_grid(target.position) * CELL_SIZE
  var scroll_from: Vector2 = get_screen_center_position()

  limit_rect = DEFAULT_LIMIT_RECT

  var scroll_to: Vector2 = target.position
  var scroll_to_min: Vector2 = target_origin + VIEWPORT_SIZE / 2
  var scroll_to_max: Vector2 = target_origin + CELL_SIZE - VIEWPORT_SIZE / 2

  position = scroll_from
  scroll_to.x = clamp(scroll_to.x, scroll_to_min.x, scroll_to_max.x)
  scroll_to.y = clamp(scroll_to.y, scroll_to_min.y, scroll_to_max.y)

  var tween: Tween = create_tween()
  tween.tween_property(self, "position", scroll_to, SCROLL_DURATION)
  await tween.finished

  limit_rect = Rect2(target_origin, target_origin + CELL_SIZE)

  emit_signal("scroll_completed")
  get_tree().paused = false
  set_physics_process(true)


# Cutscene camera. Lets go of the room grid and glides the view until its
# center is on point (global), at speed px/s, or cuts there at once if speed
# is 0. The view stays inside the map's rooms. Await it to wait for the
# pan, and call return_to_target() to hand the camera back; Cutscene does
# that itself at the end if the script didn't.
func pan_to(point: Vector2, speed: float = PAN_SPEED) -> void:
  if not panning:
    panning = true
    # Start from what's on screen: position can sit past the room limits.
    position = get_screen_center_position()
    limit_rect = DEFAULT_LIMIT_RECT
  await _glide_to(_view_center_in(point, _pan_bounds()), speed)


# Pans back to target, in whatever room it's in now, and goes back to
# following it on the grid.
func return_to_target(speed: float = PAN_SPEED) -> void:
  if not panning:
    return
  var room: Vector2 = world_to_grid(target.position)
  var origin: Vector2 = room * CELL_SIZE
  var changed_room: bool = room != last_grid_position
  # Same as a room scroll, so the new room's enemies are put back in time.
  if changed_room:
    scroll_started.emit()
  await _glide_to(_view_center_in(target.position, Rect2(origin, CELL_SIZE)), speed)
  limit_rect = Rect2(origin, origin + CELL_SIZE)
  panning = false
  if changed_room:
    last_grid_position = room
    scroll_completed.emit()


func _glide_to(to: Vector2, speed: float) -> void:
  if _pan_tween and _pan_tween.is_valid():
    _pan_tween.kill()
  var distance: float = position.distance_to(to)
  if speed <= 0.0 or distance < 1.0:
    position = to.round()
    return
  _pan_tween = create_tween()
  _pan_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
  # Whole pixels only, so slow pans don't shimmer on the low-res screen.
  _pan_tween.tween_method(
    func(p: Vector2) -> void: position = p.round(), position, to, distance / speed
  )
  await _pan_tween.finished


# Every room of target's map, or an empty Rect2 without one.
func _pan_bounds() -> Rect2:
  var map: Map = Map.containing(target)
  return map.bounds() if map else Rect2()


# The view center nearest point that keeps the whole view inside area (no
# limit if area is empty). An axis too short for the view is centered on.
static func _view_center_in(point: Vector2, area: Rect2) -> Vector2:
  if not area.has_area():
    return point
  var lo: Vector2 = area.position + VIEWPORT_SIZE / 2
  var hi: Vector2 = area.end - VIEWPORT_SIZE / 2
  var center: Vector2 = point
  for axis: int in 2:
    if lo[axis] > hi[axis]:
      center[axis] = area.get_center()[axis]
    else:
      center[axis] = clampf(point[axis], lo[axis], hi[axis])
  return center


# The room (screen) containing pos.
static func world_to_grid(pos: Vector2) -> Vector2:
  return Vector2(floorf(pos.x / CELL_SIZE.x), floorf(pos.y / CELL_SIZE.y))


func _set_limit_rectangle(rect: Rect2) -> Rect2:
  limit_rect = rect

  limit_left = limit_rect.position.x
  limit_right = limit_rect.size.x
  limit_top = limit_rect.position.y
  limit_bottom = limit_rect.size.y

  return limit_rect
