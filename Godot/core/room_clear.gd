class_name RoomClear
extends Node2D

# Waits until every enemy in its room has been defeated, then acts on its
# children. The room is the screen this node sits on. Enemies count as
# defeated when they emit Actor.defeated (killed or drowned). Once cleared it
# stays cleared, even though the room's enemies come back when you re-enter.
#
# What happens to the children is set by `reveal`:
#   DROP   - hidden until clear, then they fall in (LADX's key).
#   APPEAR - hidden until clear, then they pop into place (chest, stairs).
#   NONE   - always there; they only get the call below (doors).
# In every mode, each child with an on_room_cleared() method has it called,
# and the cleared signal fires, for anything else that wants to react.
#
# In Tiled, place a point object with resPath set to a scene built on this
# one, such as res://data/objects/room_clear_key.tscn, in the room you want.
# For a new reward, make a scene with this script on a Node2D root, pick a
# reveal style, and put the reward under it.

signal cleared

enum Reveal { DROP, APPEAR, NONE }

# Dropped children fall from this far above, like LADX's falling key.
const DROP_HEIGHT: float = 32.0
const DROP_TIME: float = 0.4

@export var reveal: Reveal = Reveal.DROP

# The enemies still standing in this room.
var _watched: Array[Actor] = []
# Every enemy whose defeated signal we've connected, so we never do it twice.
var _listening: Dictionary[Actor, bool] = {}
var _cleared: bool = false


func _ready() -> void:
  _set_revealed(false)
  add_to_group("resettable")
  # Wait a frame so every enemy in the map has run _ready and joined the
  # "actor" group.
  _watch_enemies.call_deferred()


# Called after every room change. Re-entering this room respawns its
# enemies, so leaving halfway through a fight means starting the count over.
func _reset() -> void:
  if not _cleared:
    _watch_enemies.call_deferred()


func _watch_enemies() -> void:
  if _cleared:
    return
  _watched.clear()
  var room: Vector2 = GridCamera.world_to_grid(global_position)
  for node: Node in get_tree().get_nodes_in_group("actor"):
    var actor: Actor = node as Actor
    if (
      actor
      and actor.actor_type == "Enemy"
      and not actor.is_queued_for_deletion()
      and GridCamera.world_to_grid(actor.global_position) == room
    ):
      _watched.append(actor)
      # The same enemy can be counted again after a room change.
      if not _listening.has(actor):
        _listening[actor] = true
        actor.defeated.connect(_on_enemy_defeated.bind(actor))
  if _watched.is_empty():
    push_warning("RoomClear '%s' has no enemies in its room" % name)
    _clear()


func _on_enemy_defeated(actor: Actor) -> void:
  _listening.erase(actor)
  if _cleared or actor not in _watched:
    return
  _watched.erase(actor)
  if _watched.is_empty():
    _clear()


func _clear() -> void:
  if _cleared:
    return
  _cleared = true
  _set_revealed(true)
  if reveal == Reveal.DROP:
    _drop_children()
  for child: Node in get_children():
    if child.has_method("on_room_cleared"):
      child.call("on_room_cleared")
  cleared.emit()


func _drop_children() -> void:
  for child: Node in get_children():
    var child_2d: Node2D = child as Node2D
    if child_2d:
      var landing: Vector2 = child_2d.position
      child_2d.position.y -= DROP_HEIGHT
      var tween: Tween = create_tween()
      tween.tween_property(child_2d, "position", landing, DROP_TIME) \
        .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


# Hidden children are also taken out of physics, so they can't be touched.
# In NONE mode nothing is ever hidden.
func _set_revealed(revealed: bool) -> void:
  if reveal == Reveal.NONE:
    return
  visible = revealed
  for child: Node in get_children():
    child.process_mode = (
      Node.PROCESS_MODE_INHERIT if revealed else Node.PROCESS_MODE_DISABLED
    )

