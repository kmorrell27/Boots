class_name NPC
extends Actor

# Someone the player can talk to: walk up to them and press A. A plain NPC
# turns to face the player and says its lines. One with a cutscene plays
# that instead. NPCs can't be hurt, and cutscenes move them with walk_to()
# and face() like any actor.
#
# Sprites need WalkDown, WalkUp and WalkSide animations, and optionally
# StandDown, StandUp and StandSide.

# Up and down walks flip the sprite every this many frames to step, as LADX
# NPCs do. Must be a power of two.
const STEP_FLIP_FRAMES: int = 8

@export_multiline var lines: Array[String] = []
# Played instead of the lines.
@export var cutscene: Cutscene
@export var turn_to_talk: bool = true
# Whether the WalkSide/StandSide frames face left. Actor assumes right.
@export var side_art_faces_left: bool = false


func _init() -> void:
  actor_type = "NPC"
  damage = 0.0


func state_default(_delta: float) -> void:
  velocity = Vector2.ZERO
  _show_idle()


func hit(_amount: float, _pos: Vector2) -> void:
  pass


func can_talk() -> bool:
  return (
    not scripted
    and not Cutscene.running
    and (cutscene != null or not lines.is_empty())
  )


func interact(player: Player) -> void:
  if cutscene:
    cutscene.play()
    return
  await Cutscene.perform(self, func() -> void:
    if turn_to_talk:
      face_toward(player.global_position)
    var dialog: DialogBox = (
      get_tree().get_first_node_in_group("dialog_box") as DialogBox
    )
    for line: String in lines:
      await dialog.say(line)
  )


func _play_animation(animation: String) -> void:
  super._play_animation(animation)
  if move_direction.x != 0:
    sprite.flip_h = (move_direction == Vector2.RIGHT) == side_art_faces_left
  elif velocity != Vector2.ZERO:
    sprite.flip_h = Engine.get_physics_frames() & STEP_FLIP_FRAMES != 0
  else:
    sprite.flip_h = false
