class_name Cutscene
extends Node

# A scripted scene. Extend this and write _run() as a coroutine that awaits
# each step, for example:
#
#   func _run() -> void:
#     await npc.walk_to($"../Marks/Door".global_position)
#     var choice: int = await dialog.ask("Coming?", ["Yes", "No"])
#     if choice == 0:
#       await player.walk_to($"../Marks/Door".global_position)
#     await camera.pan_to($"../Marks/Gate".global_position)
#     await dialog.say("The gate is open!")
#     await camera.return_to_target()
#
# While it runs, the player is held (no input, no damage), enemies are
# frozen, and every actor the script moved is handed back to its own input
# or AI at the end. A camera still panned away (see GridCamera.pan_to()) is
# brought back to the player too. Start one with play(), from an NPC's
# `cutscene` or anything else.

signal finished

# Whether any cutscene is running. Only one runs at a time.
static var running: bool = false

# Plays only the first time.
@export var once: bool = false

var _played: bool = false

var player: Player:
  get:
    return get_tree().get_first_node_in_group("player") as Player
var dialog: DialogBox:
  get:
    return get_tree().get_first_node_in_group("dialog_box") as DialogBox
var camera: GridCamera:
  get:
    return get_viewport().get_camera_2d() as GridCamera


func play() -> void:
  if running or (once and _played):
    return
  _played = true
  await Cutscene.perform(self, _run)
  finished.emit()


# The scene itself. Override it.
func _run() -> void:
  pass


# Runs steps, a coroutine, as a cutscene: holds the player and freezes
# enemies around it. context is any node in the scene tree. Use it for
# one-off scenes that don't need their own Cutscene node, like an NPC's
# lines.
static func perform(context: Node, steps: Callable) -> void:
  if running:
    return
  running = true
  var tree: SceneTree = context.get_tree()

  # Freeze only the enemies that are running now, so the ones in other rooms
  # (frozen by the camera) stay frozen afterwards.
  var frozen: Array = []
  for node: Node in tree.get_nodes_in_group("actor"):
    var actor: Actor = node as Actor
    if actor.actor_type == "Enemy" and actor.is_physics_processing():
      actor.set_physics_process(false)
      actor.sprite.pause()
      frozen.append(actor)
  var hero: Player = tree.get_first_node_in_group("player") as Player
  if hero:
    hero.hold()

  await steps.call()
  var camera: GridCamera = context.get_viewport().get_camera_2d() as GridCamera
  if camera and camera.panning:
    await camera.return_to_target()
  # Let the A press that closed the last line go by, so the player doesn't
  # also act on it (talk again, drop a bomb) the moment we let go.
  await tree.physics_frame
  await tree.physics_frame

  # A frozen enemy can be freed meanwhile, for example by a room reset;
  # check before typing it as an Actor.
  for item: Variant in frozen:
    if is_instance_valid(item):
      var actor: Actor = item as Actor
      actor.set_physics_process(true)
      actor.sprite.play()
  for node: Node in tree.get_nodes_in_group("actor"):
    var actor: Actor = node as Actor
    if actor.scripted:
      actor.release()
  running = false
