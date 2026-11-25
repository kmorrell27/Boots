extends Control

# The composition root. Owns the pieces that outlive any one map: the
# low-res game viewport, the player, the HUD and the dialog box. The world
# itself is an Instance, swapped out by change_map().

const START_MAP: String = "res://data/maps/Dungeon 1.tscn"

var instance: Instance
var player: Player
var ui: UI

@onready var game: SubViewport = $Screen/Game


func _ready() -> void:
  player = preload("res://data/actors/player/player.tscn").instantiate()
  ui = UI.new(player)
  change_map(START_MAP)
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
