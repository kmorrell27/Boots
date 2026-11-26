class_name LockedDoor
extends Door

# Opened with a key, and stays open for good: the unlock is remembered in
# Global.unlocked_doors, by map and cell, so reloading the map doesn't
# bring the door back after the key is spent.


func maybe_unlock(body: Node2D) -> void:
  if body is Player and Global.keys > 0 and not is_open:
    Global.keys -= 1
    Global.unlocked_doors[_save_key()] = true
    open()


# Only a key opens this one, even under a RoomClear.
func on_room_cleared() -> void:
  pass


func _starts_open() -> bool:
  return Global.unlocked_doors.has(_save_key())


# "<map scene>:<x>,<y>" for the cell we're on.
func _save_key() -> String:
  var map: Map = Map.containing(self)
  if map == null:
    return str(get_path())
  var cell: Vector2i = map.local_to_map(map.to_local(global_position))
  var map_id: String = map.source_path if map.source_path else str(map.name)
  return "%s:%d,%d" % [map_id, cell.x, cell.y]
