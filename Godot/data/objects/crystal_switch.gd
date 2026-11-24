class_name CrystalSwitch
extends StaticBody2D

# A crystal that flips every SwitchBlock when the player hits it with the
# sword, an arrow or a bomb blast. Like LADX's crystal switch, there's one
# shared up/down state (Global.switch_blocks_toggled), so every crystal and
# block in the game stays in step.
#
# Anything the player uses that does damage counts as a hit: the crystal's
# HitArea watches for player Actions (layers 1 and 2) with damage > 0, which
# leaves out the shield, boots and feather. Enemy shots don't count.

signal toggled(state: bool)

# Ignore hits this long after a toggle, so one swing (or a held Pegasus Boots
# sword sliding along it) can't flip it twice.
const COOLDOWN: float = 0.5

const SFX: AudioStreamWAV = preload("res://data/sfx/LA_Sword_Tap.wav")

var _cooldown: float = 0.0


func _ready() -> void:
  add_to_group("crystal_switch")
  ($HitArea as Area2D).area_entered.connect(_on_hit_area_entered)


func _process(delta: float) -> void:
  if _cooldown > 0.0:
    _cooldown -= delta
    queue_redraw()


func hit() -> void:
  if _cooldown > 0.0:
    return
  Global.switch_blocks_toggled = not Global.switch_blocks_toggled
  Sound.play(SFX)
  get_tree().call_group("switch_block", "refresh")
  get_tree().call_group("crystal_switch", "_on_toggled")


func _on_toggled() -> void:
  _cooldown = COOLDOWN
  queue_redraw()
  toggled.emit(Global.switch_blocks_toggled)


func _on_hit_area_entered(area: Area2D) -> void:
  var action: Action = area as Action
  if action == null or action.actor_type != "Player" or action.damage <= 0:
    return
  hit()
  # Arrows stop here, as they do on an enemy.
  if action.has_method("cleanup"):
    action.call_deferred("cleanup")


# Placeholder art: a diamond in the color of the blocks that are currently
# up, flashing white for a moment after a hit.
func _draw() -> void:
  var color: Color = SwitchBlock.raised_color(Global.switch_blocks_toggled)
  if _cooldown > COOLDOWN * 0.6:
    color = Color.WHITE
  var outline: PackedVector2Array = [
    Vector2(0, -8), Vector2(6, 0), Vector2(0, 8), Vector2(-6, 0),
  ]
  draw_colored_polygon(outline, color)
  # A lighter facet on the upper left for a bit of shine.
  draw_colored_polygon(
    PackedVector2Array([Vector2(0, -8), Vector2(0, 0), Vector2(-6, 0)]),
    color.lightened(0.4),
  )
  draw_polyline(outline + PackedVector2Array([outline[0]]), Color.BLACK, 1.0)
