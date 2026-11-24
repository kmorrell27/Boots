extends Node

enum Doors {
  FOO,
  BAR,
}
enum Chests {
  FOO,
  BAR,
}
enum Keys {
  FOO,
  BAR,
}

var keys: int = 0
var unlocked_doors: Dictionary = { }
var bombed_walls: Dictionary = { }
var opened_chests: Dictionary = { }
# Flipped by every CrystalSwitch hit. SwitchBlocks are up when this differs
# from their starts_raised.
var switch_blocks_toggled: bool = false
