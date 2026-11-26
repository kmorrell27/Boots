@icon("res://editor/svg/Map.svg")
class_name Map
extends Node2D

# A map is a Node2D whose tile layers are TileMapLayer children, in order
# (STATIC first, then DYNAMIC), with the map's objects and actors beside
# them. Scenes still built around a TileMap node are converted on load by
# from_scene().

enum Layer { STATIC, DYNAMIC }

# Killed enemies stay dead until this many other rooms have been entered
# (LADX's wRecentRooms; see docs/ladx_reference.md).
const RECENT_ROOMS_SIZE: int = 6
# Values of the `ledge` tile property: the way you jump off.
const LEDGE_DIRECTIONS: Dictionary[String, Vector2] = {
  "right": Vector2.RIGHT,
  "left": Vector2.LEFT,
  "up": Vector2.UP,
  "down": Vector2.DOWN,
}


# One enemy as placed in the map.
class EnemySpawn:
  # An untouched copy to respawn from. Never enters the tree.
  var template: Actor
  # The enemy currently standing in for it, or null. Can be freed out from
  # under us, so check is_instance_valid() before using it.
  var live: Actor
  # Defeated since its room last left the recent list.
  var cleared: bool = false


  func _init(p_template: Actor, p_live: Actor) -> void:
    template = p_template
    live = p_live


# The scene this map was loaded from, set by Instance. Things that remember
# their state between visits (like LockedDoor) key it by this.
var source_path: String = ""
var _enemy_spawns: Array[EnemySpawn] = []
# Rooms in the order they were first entered. Re-entering a room already
# listed doesn't move it, and the oldest drops off when a new one is added.
var _recent_rooms: Array[Vector2] = []
# The TileMapLayer children, found on first use. They don't change after
# from_scene(), and tile queries run every physics frame per actor.
var _layer_cache: Array[TileMapLayer] = []
var _layers_found: bool = false


func _notification(what: int) -> void:
  # The copies never enter the tree, so they have to be freed by hand.
  if what == NOTIFICATION_PREDELETE:
    for spawn: EnemySpawn in _enemy_spawns:
      spawn.template.free()


# Remembers every enemy as placed, so rooms can bring them back. Call once,
# before the map enters the tree.
func record_enemy_spawns() -> void:
  for child: Node in get_children():
    var actor: Actor = child as Actor
    if actor and actor.actor_type == "Enemy":
      var spawn: EnemySpawn = EnemySpawn.new(actor.duplicate() as Actor, actor)
      _enemy_spawns.append(spawn)
      actor.defeated.connect(_on_enemy_defeated.bind(spawn))


# Reloads room's enemies on entering it, as Link's Awakening does: every
# enemy that started there goes back to its starting spot, fresh, except the
# ones killed while the room has been on the recent list.
func respawn_enemies(room: Vector2) -> void:
  _visit_room(room)
  for spawn: EnemySpawn in _enemy_spawns:
    if _room_of_spawn(spawn) != room or spawn.cleared:
      continue
    var fresh: Actor = spawn.template.duplicate() as Actor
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
    for spawn: EnemySpawn in _enemy_spawns:
      if _room_of_spawn(spawn) == evicted:
        spawn.cleared = false


func _on_enemy_defeated(spawn: EnemySpawn) -> void:
  spawn.cleared = true
  # It frees itself right after this; don't keep a reference to it.
  spawn.live = null


func _room_of_spawn(spawn: EnemySpawn) -> Vector2:
  return GridCamera.world_to_grid(to_global(spawn.template.position))


# The Map a physics collider belongs to: tile collisions report the
# TileMapLayer that was hit, whose parent is the Map.
static func of(body: Object) -> Map:
  var layer: TileMapLayer = body as TileMapLayer
  return layer.get_parent() as Map if layer else null


# The Map that node is inside, or null.
static func containing(node: Node) -> Map:
  var parent: Node = node.get_parent()
  while parent and not parent is Map:
    parent = parent.get_parent()
  return parent as Map


# Turns a freshly instantiated map scene into a Map. A scene whose root is
# already a Map holding TileMapLayers is returned unchanged. Anything else,
# such as Tiled's Godot export (a plain Node2D root with a TileMap child and
# the objects beside it), is rebuilt: each TileMap's layers become
# TileMapLayer children of a new Map, everything else is moved across in
# the same order and place, and the old root is freed.
static func from_scene(root: Node) -> Map:
  if root is Map and not root is TileMap:
    return root as Map

  var map: Map = Map.new()
  map.name = root.name
  var root_2d: Node2D = root as Node2D
  if root_2d:
    map.transform = root_2d.transform
  if root is TileMap:
    _extract_layers(map, root as TileMap, Transform2D.IDENTITY)
  _adopt_children(map, root, Transform2D.IDENTITY)
  root.free()
  if map._layers().is_empty():
    push_error("Map scene '%s' has no tile layers" % map.name)
  return map


# Moves node's children into map, flattening any TileMap among them into
# TileMapLayers. xform takes node's local space into map's.
static func _adopt_children(map: Map, node: Node, xform: Transform2D) -> void:
  for child: Node in node.get_children():
    node.remove_child(child)
    child.owner = null
    var tile_map: TileMap = child as TileMap
    var child_2d: Node2D = child as Node2D
    if tile_map:
      var to_map: Transform2D = xform * tile_map.transform
      _extract_layers(map, tile_map, to_map)
      _adopt_children(map, tile_map, to_map)
      tile_map.free()
      continue
    if child_2d:
      child_2d.transform = xform * child_2d.transform
    map.add_child(child)


# Adds a TileMapLayer to map for each layer kept inside tile_map, copying
# its cells and display settings. xform places tile_map in map's space.
static func _extract_layers(map: Map, tile_map: TileMap, xform: Transform2D) -> void:
  for i: int in tile_map.get_layers_count():
    var layer: TileMapLayer = TileMapLayer.new()
    var layer_name: String = tile_map.get_layer_name(i)
    layer.name = layer_name if layer_name else "Layer%d" % i
    layer.tile_set = tile_map.tile_set
    layer.transform = xform
    layer.enabled = tile_map.is_layer_enabled(i)
    layer.modulate = tile_map.modulate * tile_map.get_layer_modulate(i)
    layer.z_index = tile_map.z_index + tile_map.get_layer_z_index(i)
    layer.y_sort_enabled = tile_map.is_layer_y_sort_enabled(i)
    layer.y_sort_origin = tile_map.get_layer_y_sort_origin(i)
    layer.material = tile_map.material
    layer.use_parent_material = tile_map.use_parent_material
    layer.texture_filter = tile_map.texture_filter
    layer.rendering_quadrant_size = tile_map.rendering_quadrant_size
    for cell: Vector2i in tile_map.get_used_cells(i):
      layer.set_cell(
        cell,
        tile_map.get_cell_source_id(i, cell),
        tile_map.get_cell_atlas_coords(i, cell),
        tile_map.get_cell_alternative_tile(i, cell),
      )
    map.add_child(layer)


func on_step(actor: Actor) -> String:
  # Global: the actor may sit inside another node, like a cutscene.
  var data: TileData = _layer_cell_data(
    Layer.STATIC, local_to_map(to_local(actor.global_position))
  )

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


# The cell containing local_pos (in the map's own space), on the grid the
# layers share. A map with no layers has no grid, so this returns (0, 0).
func local_to_map(local_pos: Vector2) -> Vector2i:
  var layer: TileMapLayer = _layer(Layer.STATIC)
  if layer == null:
    return Vector2i.ZERO
  return layer.local_to_map(layer.transform.affine_inverse() * local_pos)


# The center of cell, in the map's own space. A map with no layers has no
# grid, so this returns cell unchanged.
func map_to_local(cell: Vector2i) -> Vector2:
  var layer: TileMapLayer = _layer(Layer.STATIC)
  if layer == null:
    return Vector2(cell)
  return layer.transform * layer.map_to_local(cell)


# The rooms the map's tiles cover, as one global rectangle on the camera's
# grid. A map with no tiles gives an empty Rect2.
func bounds() -> Rect2:
  var area: Rect2 = Rect2()
  var found: bool = false
  for layer: TileMapLayer in _layers():
    var used: Rect2i = layer.get_used_rect()
    if used.size == Vector2i.ZERO:
      continue
    var tile_size: Vector2 = Vector2(layer.tile_set.tile_size)
    var local: Rect2 = Rect2(Vector2(used.position) * tile_size, Vector2(used.size) * tile_size)
    var global: Rect2 = layer.global_transform * local
    area = area.merge(global) if found else global
    found = true
  if not found:
    return Rect2()
  # Out to whole rooms, so a pan never stops partway into a screen.
  var first: Vector2 = GridCamera.world_to_grid(area.position)
  var last: Vector2 = GridCamera.world_to_grid(area.end - Vector2.ONE)
  return Rect2(first * GridCamera.CELL_SIZE, (last - first + Vector2.ONE) * GridCamera.CELL_SIZE)


# Center of the tile containing global_pos, in global coordinates.
func cell_center(global_pos: Vector2) -> Vector2:
  return to_global(map_to_local(local_to_map(to_local(global_pos))))


# Cuts the grass or bush at cell, if there is one.
func slash(cell: Vector2i) -> void:
  var data: TileData = _layer_cell_data(Layer.DYNAMIC, cell)

  if data and _has_custom_data("is_cuttable") and data.get_custom_data("is_cuttable"):
    var cut_fx: Node2D = preload("res://core/vfx/grass_cut.tscn").instantiate()

    cut_fx.position = map_to_local(cell)
    add_child(cut_fx)
    _layer(Layer.DYNAMIC).erase_cell(cell)


# Tile data from every layer at global_pos.
func _tile_data_at(global_pos: Vector2) -> Array[TileData]:
  var found: Array[TileData] = []
  for layer: TileMapLayer in _layers():
    var data: TileData = layer.get_cell_tile_data(
      layer.local_to_map(layer.to_local(global_pos))
    )
    if data:
      found.append(data)
  return found


# Tile data at cell on one layer, or null if the map has no such layer.
func _layer_cell_data(layer: Layer, cell: Vector2i) -> TileData:
  var tile_layer: TileMapLayer = _layer(layer)
  return tile_layer.get_cell_tile_data(cell) if tile_layer else null


# The TileMapLayer children, in order.
func _layers() -> Array[TileMapLayer]:
  if not _layers_found:
    for child: Node in get_children():
      if child is TileMapLayer:
        _layer_cache.append(child as TileMapLayer)
    _layers_found = true
  return _layer_cache


# The TileMapLayer for layer, or null if the map has fewer layers.
func _layer(layer: Layer) -> TileMapLayer:
  var layers: Array[TileMapLayer] = _layers()
  return layers[layer] if layer < layers.size() else null


# Whether the tileset has a custom data layer called data_name. Reading one that
# doesn't exist is an error, and Tiled only exports properties in use.
func _has_custom_data(data_name: String) -> bool:
  var layer: TileMapLayer = _layer(Layer.STATIC)
  return (
    layer != null
    and layer.tile_set != null
    and layer.tile_set.get_custom_data_layer_by_name(data_name) >= 0
  )
