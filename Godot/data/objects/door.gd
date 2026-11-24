class_name Door
extends StaticBody2D

# A door that opens when told to. On its own it opens when the RoomClear
# it's placed under is cleared (see room_clear_door.tscn); LockedDoor opens
# it with a key instead.

@onready var anim: AnimationPlayer = $AnimationPlayer


func _ready() -> void:
  var node: Node = get_parent()
  while node and not node is Map:
    node = node.get_parent()
  if node:
    global_position = (node as Map).cell_center(global_position)


func open() -> void:
  if not anim.is_playing():
    anim.play("Open")


# Called by a parent RoomClear once its room's enemies are all defeated.
func on_room_cleared() -> void:
  open()


# Called from the end of the Open animation.
func _on_animation_finish() -> void:
  queue_free()
