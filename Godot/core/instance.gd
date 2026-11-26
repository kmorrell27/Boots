class_name Instance
extends Node2D

# One loaded map with its camera, plus the player while they're in it. The
# client owns the viewport this draws into and swaps Instances to change
# maps.

var map: Map
var player: Player
var camera: GridCamera


func _init(map_path: String, p_player: Player, spawn_name: String = "Spawn") -> void:
  map = Map.from_scene((load(map_path) as PackedScene).instantiate())
  map.source_path = map_path
  map.record_enemy_spawns()
  var spawn: Node2D = map.get_node_or_null(spawn_name)
  player = p_player
  if spawn:
    player.position = spawn.position
  else:
    # Lets maps without a spawn point still be loaded for testing.
    push_warning("Map '%s' has no '%s' node; starting in the first room with tiles" % [map_path, spawn_name])
    player.position = _first_room_center(map)
  camera = GridCamera.new()
  camera.target = player
  camera.scroll_started.connect(_on_camera_scroll_started)
  camera.scroll_completed.connect(_on_camera_scroll_completed)
  add_child(map)
  add_child(camera)
  map.add_child(player)


func _ready() -> void:
  camera.make_current()
  # Freeze everything now. The camera emits scroll_completed itself once the
  # map's objects have settled, which wakes up the starting room.
  _on_camera_scroll_started()


# The middle of the room holding the top-left corner of the map's tiles, in
# map coordinates. Falls back to the room at the origin for an empty map.
static func _first_room_center(p_map: Map) -> Vector2:
  var corner: Vector2 = Vector2.ZERO
  for child: Node in p_map.get_children():
    var layer: TileMapLayer = child as TileMapLayer
    if layer and layer.get_used_rect().has_area():
      corner = layer.transform * layer.map_to_local(layer.get_used_rect().position)
      break
  return GridCamera.world_to_grid(corner) * GridCamera.CELL_SIZE + GridCamera.CELL_SIZE / 2


# Takes the player out of this instance so it survives this one being freed.
func release_player() -> void:
  var parent: Node = player.get_parent()
  if parent:
    parent.remove_child(player)


# Actors in this instance only, so a second instance kept alive elsewhere
# isn't frozen or woken by this one's camera.
func _actors() -> Array[Actor]:
  var actors: Array[Actor] = []
  for node: Node in get_tree().get_nodes_in_group("actor"):
    if is_ancestor_of(node):
      actors.append(node as Actor)
  return actors


func _on_camera_scroll_started() -> void:
  # The player has already crossed into the new room, so put its enemies back
  # now, before it scrolls into view. Uses the player's room, not the
  # camera's: at startup the camera hasn't moved to the player yet.
  map.respawn_enemies(GridCamera.world_to_grid(player.position))
  # Freeze everyone, the fresh enemies included, until the scroll is done.
  for actor: Actor in _actors():
    actor.set_physics_process(false)
    actor.sprite.stop()


func _on_camera_scroll_completed() -> void:
  player.remember_safe_position()
  for actor: Actor in _actors():
    # Global: actors can sit inside other scenes, like an NPC in a cutscene.
    if GridCamera.world_to_grid(actor.global_position) == camera.grid_position:
      actor.set_physics_process(true)
  for node: Node in get_tree().get_nodes_in_group("resettable"):
    if is_ancestor_of(node):
      node.call("reset")
