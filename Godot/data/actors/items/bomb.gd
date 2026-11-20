extends Action

## Time in the "Bomb" animation when the explosion starts.
const EXPLODE_AT: float = 4.0
## LADX resets the fuse to $A0 frames on a throw and explodes at $18, so a
## thrown bomb gets at least 136 frames (~2.27s) before it goes off.
const THROWN_FUSE: float = (0xA0 - 0x18) / 60.0

var target_cell_position: Vector2i:
  get:
    return user.position + user.move_direction * 12

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var liftable: Liftable = $Liftable


func activate(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  liftable.thrown.connect(_on_thrown)
  position = target_cell_position

  anim.play("Bomb")


func _on_thrown() -> void:
  # Top the fuse up to THROWN_FUSE, but never shorten it. Your placed fuse
  # is longer than LADX's, so a quick throw shouldn't make it explode sooner.
  var reset_to: float = EXPLODE_AT - THROWN_FUSE
  if anim.current_animation_position > reset_to:
    anim.seek(reset_to, true)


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
  var map: Map = body as Map
  if map != null:
    map.slash(map.local_to_map(map.to_local(global_position)))


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
  var player: Player = user as Player
  player._on_can_bomb_again.call()
  queue_free()
