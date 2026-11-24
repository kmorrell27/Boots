@tool
@icon("res://editor/svg/Map.svg")
class_name Map
extends TileMap

enum Layer { STATIC, DYNAMIC }

# Killed enemies stay dead until this many other rooms have been entered
# (LADX's wRecentRooms; see docs/ladx_reference.md).
const RECENT_ROOMS_SIZE: int = 6
# Values of the `ledge` tile property: the way you jump off.
const LEDGE_DIRECTIONS: Dictionary = {
  "right": Vector2.RIGHT,
  "left": Vector2.LEFT,
  "up": Vector2.UP,
  "down": Vector2.DOWN,
}

# One entry per enemy placed in the map: an untouched copy to respawn from
# ("template"), the enemy currently standing in for it ("live"), and whether
# it's been defeated since its room last left the recent list ("cleared").
var _enemy_spawns: Array[Dictionary] = []
# Rooms in the order they were first entered. Re-entering a room already
# listed doesn't move it, and the oldest drops off when a new one is added.
var _recent_rooms: Array[Vector2] = []


func _notification(what: int) -> void:
  # The copies never enter the tree, so they have to be freed by hand.
  if what == NOTIFICATION_PREDELETE:
    for spawn: Dictionary in _enemy_spawns:
      (spawn.template as Node).free()


# Remembers every enemy as placed, so rooms can bring them back. Call once,
# before the map enters the tree.
func record_enemy_spawns() -> void:
  for child: Node in get_children():
    var actor: Actor = child as Actor
    if actor and actor.actor_type == "Enemy":
      var spawn: Dictionary = {
        "template": actor.duplicate(),
        "live": actor,
        "cleared": false,
      }
      _enemy_spawns.append(spawn)
      actor.defeated.connect(_on_enemy_defeated.bind(spawn))


# Reloads room's enemies on entering it, as Link's Awakening does: every
# enemy that started there goes back to its starting spot, fresh, except the
# ones killed while the room has been on the recent list.
func respawn_enemies(room: Vector2) -> void:
  _visit_room(room)
  for spawn: Dictionary in _enemy_spawns:
    var template: Actor = spawn.template
    if _room_of_spawn(spawn) != room or spawn.cleared:
      continue
    var fresh: Actor = template.duplicate()
    fresh.defeated.connect(_on_enemy_defeated.bind(spawn))
    # Check before typing it: putting a freed node into an Actor variable is
    # an error in itself.
    var live: Actor = spawn.live if is_instance_valid(spawn.live) else null
    if live and not live.is_queued_for_deletion():
      # Take its place in the draw order, then remove it without it
      # counting as defeated.
      live.add_sibling(fresh)
      live.queue_free()
    else:
      add_child(fresh)
    spawn.live = fresh


# LADX's UpdateRecentRoomsList: add room if it's new, and let the room that
# drops off the end have its enemies back.
func _visit_room(room: Vector2) -> void:
  if room in _recent_rooms:
    return
  _recent_rooms.append(room)
  if _recent_rooms.size() > RECENT_ROOMS_SIZE:
    var evicted: Vector2 = _recent_rooms.pop_front()
    for spawn: Dictionary in _enemy_spawns:
      if _room_of_spawn(spawn) == evicted:
        spawn.cleared = false


func _on_enemy_defeated(spawn: Dictionary) -> void:
  spawn.cleared = true
  # It frees itself right after this; don't keep a reference to it.
  spawn.live = null


func _room_of_spawn(spawn: Dictionary) -> Vector2:
  return GridCamera.world_to_grid(to_global((spawn.template as Actor).position))


# The Map a physics collider belongs to. On maps exported from Tiled the
# collider is one of the child TileMapLayer nodes, not the Map itself.
static func of(body: Object) -> Map:
  if body is Map:
    return body as Map
  if body is TileMapLayer:
    return (body as Node).get_parent() as Map
  return null


# Turns a freshly instantiated map scene into a Map. Tiled's Godot export
# gives a plain Node2D root with a TileMap child and the objects beside it,
# and can't attach a script. This makes the TileMap the Map, moves the
# objects into it, and frees the old root, so the rest of the game sees the
# same layout as a map built in Godot. A scene whose root is already a Map
# is returned unchanged.
static func from_scene(root: Node) -> Map:
  if root is Map:
    return root as Map
  var tile_map: TileMap = null
  for child: Node in root.get_children():
    if child is TileMap:
      tile_map = child as TileMap
      break
  if tile_map == null:
    push_error("Map scene '%s' has no TileMap" % root.name)
    return null

  root.remove_child(tile_map)
  # The old root is about to be freed, so nothing should list it as owner.
  tile_map.owner = null
  tile_map.set_script(load("res://core/map.gd"))
  var map: Map = tile_map as Map
  var root_2d: Node2D = root as Node2D
  var to_map: Transform2D = map.transform.affine_inverse()
  for child: Node in root.get_children():
    root.remove_child(child)
    child.owner = null
    var child_2d: Node2D = child as Node2D
    if child_2d:
      child_2d.transform = to_map * child_2d.transform
    map.add_child(child)
  if root_2d:
    map.transform = root_2d.transform * map.transform
  map.name = root.name
  root.free()
  return map


func on_step(actor: Actor) -> String:
  var data: TileData = _layer_cell_data(Layer.STATIC, local_to_map(actor.position))

  if data and _has_custom_data("on_step"):
    return data.get_custom_data("on_step")

  return ""


# Whether any tile at global_pos has the `is_pit` property ticked in Tiled.
func is_pit(global_pos: Vector2) -> bool:
  if not _has_custom_data("is_pit"):
    return false
  for data: TileData in _tile_data_at(global_pos):
    if data.get_custom_data("is_pit"):
      return true
  return false


# The direction you can jump off the ledge tile at global_pos ("up", "down",
# "left" or "right" in its `ledge` property in Tiled), or Vector2.ZERO if
# no tile there is a ledge.
func ledge_direction(global_pos: Vector2) -> Vector2:
  if not _has_custom_data("ledge"):
    return Vector2.ZERO
  for data: TileData in _tile_data_at(global_pos):
    var dir: Vector2 = LEDGE_DIRECTIONS.get(data.get_custom_data("ledge"), Vector2.ZERO)
    if dir != Vector2.ZERO:
      return dir
  return Vector2.ZERO


# Center of the tile containing global_pos, in global coordinates.
func cell_center(global_pos: Vector2) -> Vector2:
  return to_global(map_to_local(local_to_map(to_local(global_pos))))


# Tile data from every layer at global_pos. Maps exported from Tiled keep
# their layers as child TileMapLayer nodes; maps made in Godot keep them
# inside the TileMap. Both are checked.
func _tile_data_at(global_pos: Vector2) -> Array[TileData]:
  var found: Array[TileData] = []
  var cell: Vector2i = local_to_map(to_local(global_pos))
  for i: int in get_layers_count():
    var data: TileData = get_cell_tile_data(i, cell)
    if data:
      found.append(data)
  for child: Node in get_children():
    var layer: TileMapLayer = child as TileMapLayer
    if layer:
      var data: TileData = layer.get_cell_tile_data(
        layer.local_to_map(layer.to_local(global_pos))
      )
      if data:
        found.append(data)
  return found


# Cuts the grass or bush at cell, if there is one.
func slash(cell: Vector2i) -> void:
  var data: TileData = _layer_cell_data(Layer.DYNAMIC, cell)

  if data and _has_custom_data("is_cuttable") and data.get_custom_data("is_cuttable"):
    var cut_fx: Node2D = preload("res://core/vfx/grass_cut.tscn").instantiate()

    cut_fx.position = map_to_local(cell)
    add_child(cut_fx)
    var child_layer: TileMapLayer = _child_layer(Layer.DYNAMIC)
    if child_layer:
      child_layer.erase_cell(cell)
    else:
      erase_cell(Layer.DYNAMIC, cell)


# Tile data at cell on one layer, wherever the layers are kept.
func _layer_cell_data(layer: Layer, cell: Vector2i) -> TileData:
  var child_layer: TileMapLayer = _child_layer(layer)
  if child_layer:
    return child_layer.get_cell_tile_data(cell)
  if layer < get_layers_count():
    return get_cell_tile_data(layer, cell)
  return null


# The child TileMapLayer standing in for layer, in Tiled's layer order, or
# null when the layers are kept inside the TileMap.
func _child_layer(layer: Layer) -> TileMapLayer:
  var index: int = 0
  for child: Node in get_children():
    if child is TileMapLayer:
      if index == layer:
        return child as TileMapLayer
      index += 1
  return null


# Whether the tileset has a custom data layer called data_name. Reading one that
# doesn't exist is an error, and Tiled only exports properties in use.
func _has_custom_data(data_name: String) -> bool:
  return tile_set != null and tile_set.get_custom_data_layer_by_name(data_name) >= 0
