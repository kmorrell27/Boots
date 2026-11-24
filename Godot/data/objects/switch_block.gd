class_name SwitchBlock
extends StaticBody2D

# A block that rises and sinks whenever a CrystalSwitch is hit. Raised, it's
# a wall; lowered, it can be walked over.
#
# There are two kinds, told apart by color: orange ones start up and blue
# ones start down, and each hit swaps them. Set `starts_raised` to pick.
#
# A block that rises under the player lifts them on top, as in Link's
# Awakening: they can walk across raised blocks until they step off (see
# Player.stand_on_switch_blocks). A block won't rise into an enemy or a pot;
# it waits, still walkable, until they're gone, then pops up.

const ORANGE: Color = Color("e07a2a")
const BLUE: Color = Color("3a6fd8")

@export var starts_raised: bool = true

var raised: bool = false

@onready var shape: CollisionShape2D = $CollisionShape2D


# The color of the blocks that are up for a given shared state.
static func raised_color(toggled: bool) -> Color:
  return BLUE if toggled else ORANGE


func _ready() -> void:
  add_to_group("switch_block")
  # Like floor tiles, draw under everything standing on us.
  _move_under_actors.call_deferred()
  # Start in place without waiting, whatever is standing here.
  raised = _wants_raised()
  shape.disabled = not raised
  set_physics_process(false)
  queue_redraw()


func _wants_raised() -> bool:
  return starts_raised != Global.switch_blocks_toggled


# Called by CrystalSwitch after every toggle.
func refresh() -> void:
  if _wants_raised():
    # Rising may have to wait; _physics_process keeps trying.
    set_physics_process(true)
  else:
    set_physics_process(false)
    _set_raised(false)


func _physics_process(_delta: float) -> void:
  if not _wants_raised():
    set_physics_process(false)
  elif not _is_occupied():
    _set_raised(true)
    _lift_players()
    set_physics_process(false)


func _set_raised(value: bool) -> void:
  if raised == value:
    return
  raised = value
  shape.set_deferred("disabled", not value)
  queue_redraw()


# Moves us to just after the map's tile layers, so we draw over the floor
# but under every object and actor placed after them.
func _move_under_actors() -> void:
  var parent: Node = get_parent()
  var index: int = 0
  for child: Node in parent.get_children():
    if child is TileMapLayer:
      index = child.get_index() + 1
  parent.move_child(self, index)


# Whether an enemy or liftable is in the way. Checks a slightly smaller
# square so something just brushing the edge doesn't count. The player
# doesn't count: they get lifted on top instead.
func _is_occupied() -> bool:
  # Layers 3-4: Enemy, Liftable.
  return not _overlapping(Vector2(14, 14), 0b1100).is_empty()


# Puts any player overlapping us on top of the blocks.
func _lift_players() -> void:
  # Layer 2: Player.
  for hit: Dictionary in _overlapping(Vector2(16, 16), 0b10):
    var player: Player = hit["collider"] as Player
    if player:
      player.stand_on_switch_blocks()


func _overlapping(size: Vector2, mask: int) -> Array[Dictionary]:
  var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
  var square: RectangleShape2D = RectangleShape2D.new()
  square.size = size
  query.shape = square
  query.transform = global_transform
  query.collision_mask = mask
  query.exclude = [get_rid()]
  return get_world_2d().direct_space_state.intersect_shape(query, 8)


# Placeholder art. Raised: a bevelled block. Lowered: a flat tile with just
# its outline showing.
func _draw() -> void:
  var color: Color = ORANGE if starts_raised else BLUE
  var rect: Rect2 = Rect2(-8, -8, 16, 16)
  if raised:
    draw_rect(rect, color)
    draw_rect(Rect2(-8, -8, 16, 2), color.lightened(0.4))
    draw_rect(Rect2(-8, -8, 2, 16), color.lightened(0.4))
    draw_rect(Rect2(-8, 6, 16, 2), color.darkened(0.4))
    draw_rect(Rect2(6, -8, 2, 16), color.darkened(0.4))
    draw_rect(rect.grow(-4), color.darkened(0.15))
  else:
    draw_rect(rect, color.darkened(0.6))
    draw_rect(rect.grow(-0.5), color.darkened(0.2), false, 1.0)
