extends Control

# The composition root. Owns the pieces that outlive any one map: the
# low-res game viewport, the player, the HUD and the dialog box. The world
# itself is an Instance, swapped out by change_map().
#
# Starts on a title screen that picks the first map to load. The pause
# button goes back to it, dropping the player and HUD.

# Where the title screen's cursor starts.
const START_MAP: String = "res://data/maps/Dungeon 1.tscn"

var instance: Instance
var player: Player
var ui: UI
var title: TitleScreen

@onready var game: SubViewport = $Screen/Game


func _ready() -> void:
  show_title(START_MAP)


func _process(_delta: float) -> void:
  # Not mid-cutscene: its coroutine would be left waiting on a freed map with
  # Cutscene.running stuck on. Screen scrolls pause the tree, which stops
  # this from running at all.
  if instance and not Cutscene.running and Input.is_action_just_pressed("pause"):
    return_to_title()


# Shows the map picker, with the cursor on selected_map.
func show_title(selected_map: String = "") -> void:
  title = TitleScreen.new(selected_map)
  title.map_chosen.connect(_on_title_map_chosen)
  game.add_child(title)


# Throws away the current map, the player and the HUD, and shows the title
# screen with the cursor on the map just left.
func return_to_title() -> void:
  var map_path: String = instance.map.source_path
  # The player is inside the map, so it goes with it.
  game.remove_child(instance)
  instance.queue_free()
  instance = null
  player = null
  ui.queue_free()
  ui = null
  show_title(map_path)


func _on_title_map_chosen(map_path: String) -> void:
  title.queue_free()
  title = null
  player = preload("res://data/actors/player/player.tscn").instantiate()
  ui = UI.new(player)
  change_map(map_path)
  game.add_child(ui)


# Replaces the current map with the one at map_path, putting the player at
# its spawn_name node. The player node carries over, health and all.
func change_map(map_path: String, spawn_name: String = "Spawn") -> void:
  if instance:
    instance.release_player()
    # Out of the tree now, so the new camera becomes current straight away.
    game.remove_child(instance)
    instance.queue_free()
  instance = Instance.new(map_path, player, spawn_name)
  instance.name = "World"
  game.add_child(instance)
  # Draw the world under the HUD and dialog layers.
  game.move_child(instance, 0)
