class_name Door
extends StaticBody2D

# A door that opens when told to. On its own it opens when the RoomClear
# it's placed under is cleared (see room_clear_door.tscn); LockedDoor opens
# it with a key instead. An open door stays in the scene, hidden and not
# solid, so it can be closed again.

var is_open: bool = false

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var collision: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
  var map: Map = Map.containing(self)
  if map:
    global_position = map.cell_center(global_position)
  anim.animation_finished.connect(_on_animation_finished)
  if _starts_open():
    _show_open()


func open() -> void:
  if is_open:
    return
  is_open = true
  sprite.show()
  anim.play("Open")


# Shuts at once: solid straight away, the animation running backwards.
func close() -> void:
  if not is_open:
    return
  is_open = false
  collision.set_deferred("disabled", false)
  sprite.show()
  anim.play_backwards("Open")


# Called by a parent RoomClear once its room's enemies are all defeated.
func on_room_cleared() -> void:
  open()


# Whether to begin already open, for a door that remembers being opened.
func _starts_open() -> bool:
  return false


# Open with no animation.
func _show_open() -> void:
  is_open = true
  sprite.hide()
  collision.set_deferred("disabled", true)


# The doorway stays solid until the opening animation has finished.
func _on_animation_finished(anim_name: StringName) -> void:
  if anim_name == &"Open" and is_open:
    _show_open()
