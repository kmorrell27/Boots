extends Action

## Time in the "Bomb" animation when the explosion starts.
const EXPLODE_AT: float = 4.0
## LADX sets the fuse countdown to $A0 frames when a bomb is placed or thrown
## and explodes at $18, so the fuse lasts 136 frames (~2.27s).
const FUSE: float = (0xA0 - 0x18) / 60.0
## Where the animation starts so the explosion lands FUSE seconds later.
const FUSE_START: float = EXPLODE_AT - FUSE

## Where a placed bomb goes relative to the player, by facing. LADX
## (bank20 "ConvertToBombArrowIfNeeded", Data_020_4B79/4B7D) puts it 8 px to
## the side, 3 px up or 4 px down, so it overlaps Link when placed up or down.
const PLACE_OFFSETS: Dictionary = {
  Vector2.RIGHT: Vector2(8, 0),
  Vector2.LEFT: Vector2(-8, 0),
  Vector2.UP: Vector2(0, -3),
  Vector2.DOWN: Vector2(0, 4),
}

var target_cell_position: Vector2i:
  get:
    return user.position + PLACE_OFFSETS.get(user.move_direction, Vector2.ZERO)

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var liftable: Liftable = $Liftable


func _init() -> void:
  blast = true


# The explosion shape is only enabled while exploding, so this does nothing
# until then.
func _physics_process(_delta: float) -> void:
  strike_overlapping()


func activate(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  # The explosion hits both the player's side and enemies.
  set_collision_mask_value(2, true)
  set_collision_mask_value(3, true)
  liftable.lifted.connect(_on_lifted)
  liftable.thrown.connect(_on_thrown)
  position = target_cell_position

  _reset_fuse()


# LADX doesn't run the bomb's own handler while it's carried, so the fuse
# stops and the flashing is cleared until it's thrown.
func _on_lifted() -> void:
  _reset_fuse()
  anim.pause()


# A throw (or a drop) restarts the full fuse.
func _on_thrown() -> void:
  _reset_fuse()


# Restarts the animation and seeks forward to the fuse start. Seeking
# backward over the discrete keys applies the explosion keys instead
# (Godot 4.7), so never rewind with a plain seek().
func _reset_fuse() -> void:
  anim.stop()
  anim.play("Bomb")
  anim.seek(FUSE_START, true)


func _on_explosion_started() -> void:
  $Liftable.queue_free()
  Sound.play(preload("res://data/sfx/LA_Bomb_Explode.wav"))
  var player: Player = user as Player
  if player != null:
    player._on_can_bomb_again.call()
    if player.carrying == liftable:
      player._clear_carrying_flag.call()


func _on_explosion_finished() -> void:
  queue_free()


func _on_body_entered(body: Object) -> void:
  # Actors are struck in _physics_process.
  var map: Map = Map.of(body)
  if map != null:
    map.slash(map.local_to_map(map.to_local(global_position)))


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
  var player: Player = user as Player
  player._on_can_bomb_again.call()
  queue_free()
