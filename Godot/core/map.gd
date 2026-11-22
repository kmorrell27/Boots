@tool
@icon("res://editor/svg/Map.svg")
class_name Map
extends TileMap

enum Layer { STATIC, DYNAMIC }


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
  tile_map.set_script(load("res://core/map.gd"))
  var map: Map = tile_map as Map
  var root_2d: Node2D = root as Node2D
  var to_map: Transform2D = map.transform.affine_inverse()
  for child: Node in root.get_children():
    root.remove_child(child)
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
