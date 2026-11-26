extends Cutscene

# Example cutscene: the old man walks over, asks a question, and on a yes
# leads the player a short way and walks back. Marker positions are relative
# to the scene, so placing it anywhere in a map moves the whole thing.

@onready var old_man: NPC = $"../OldMan"
@onready var home: Marker2D = $"../Marks/Home"
@onready var spot: Marker2D = $"../Marks/Spot"
@onready var player_spot: Marker2D = $"../Marks/PlayerSpot"


func _run() -> void:
  old_man.face_toward(player.global_position)
  await dialog.say("Oh! A visitor.")

  var choice: int = await dialog.ask(
    "Shall I show you something?", ["Sure", "No thanks"]
  )
  if choice == 1:
    await dialog.say("Suit yourself.")
    return

  await dialog.say("Follow me.")
  # Start both walks, then wait for whichever takes longer.
  old_man.walk_to(spot.global_position)
  await player.walk_to(player_spot.global_position)
  if old_man.current_state == old_man.state_scripted_walk:
    await old_man.script_step_done
  player.face_toward(old_man.global_position)
  old_man.face_toward(player.global_position)
  await dialog.say("This is where it gets interesting.")
  await dialog.say("...Well. Back to my spot.")
  await old_man.walk_to(home.global_position)
  old_man.face(Vector2.DOWN)
