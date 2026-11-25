class_name UI
extends CanvasLayer

# Drawn inside the game viewport, so everything here is in game pixels.

var target: Player
var hud: HUD
var hearts: Hearts


func _init(p_target: Player) -> void:
  process_mode = Node.PROCESS_MODE_ALWAYS
  target = p_target
  layer = 1
  hud = HUD.new()
  hearts = Hearts.new()
  # The player's health is only set once it's ready; it starts full.
  hearts.hearts = p_target.hearts
  hearts.health = p_target.hearts
  hearts.position = Vector2(4, 4)
  add_child(hud)
  hud.add_child(hearts)
  p_target.on_hit.connect(hearts.set_health)


func _process(_delta: float) -> void:
  if Input.is_action_just_pressed("pause"):
    # Pause logic here
    pass
