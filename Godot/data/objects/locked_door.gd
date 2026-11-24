class_name LockedDoor
extends Door


func maybe_unlock(body: Node2D) -> void:
  if body is Player and Global.keys > 0 and not anim.is_playing():
    Global.keys -= 1
    open()


# Only a key opens this one, even under a RoomClear.
func on_room_cleared() -> void:
  pass
