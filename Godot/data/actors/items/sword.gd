extends Action

const SOUNDS: Array[AudioStreamWAV] = [
  preload("res://data/sfx/LA_Sword_Slash1.wav"),
  preload("res://data/sfx/LA_Sword_Slash2.wav"),
  preload("res://data/sfx/LA_Sword_Slash3.wav"),
  preload("res://data/sfx/LA_Sword_Slash4.wav"),
]
# Pegasus Boots: the sword held straight out in front, like the last frame of
# each swing but pulled in so the hilt meets the narrower walk sprite.
# [sprite position, sprite rotation, hitbox position, hitbox scale]
const HOLD_POSES: Dictionary = {
  "Right": [Vector2(11, 4), PI / 2, Vector2(10, 4), Vector2(1, 0.5)],
  "Left": [Vector2(-11, 4), PI * 1.5, Vector2(-10, 4), Vector2(1, 0.5)],
  "Up": [Vector2(-4, -14), 0.0, Vector2(-4, -13), Vector2(0.5, 1)],
  "Down": [Vector2(4, 15), PI, Vector2(4, 14), Vector2(0.5, 1)],
}

# True while held out during a Pegasus Boots charge rather than swung.
var holding: bool = false

var target_cell_position: Vector2i:
  get:
    var user_cell: Vector2 = user.position.snapped(Vector2(8, 8))

    match user.sprite_direction:
      "Left":
        return user_cell + Vector2(-24, 0)
      "Right":
        return user_cell + Vector2(16, 0)
      "Up":
        return user_cell + Vector2(-8, -16)
      "Down":
        return user_cell + Vector2(0, 16)

    return user_cell

@onready var anim: AnimationPlayer = $AnimationPlayer
@onready var sword_sprite: Sprite2D = $Sprite2D
@onready var hitbox: CollisionShape2D = $CollisionShape2D


func _physics_process(_delta: float) -> void:
  if not holding:
    strike_overlapping()
    return
  if not is_instance_valid(user):
    queue_free()
    return
  # Follow the user, and their sprite's height when jumping.
  position = user.position
  var pose: Array = HOLD_POSES[user.sprite_direction]
  sword_sprite.frame = 0
  sword_sprite.position = pose[0] + Vector2(0, user.sprite.position.y)
  sword_sprite.rotation = pose[1]
  hitbox.position = pose[2]
  hitbox.scale = pose[3]
  # Held out, the blade keeps hitting whatever stays on it; strike() waits
  # out each hurt state between hits.
  for body: Node2D in get_overlapping_bodies():
    if body is Actor:
      strike(body as Actor)


# Holds the sword out in front of u until freed, hitting enemies it touches.
func hold(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  holding = true
  user.ray.add_exception(self)
  set_collision_mask_value(3 if actor_type == "Player" else 2, true)
  _physics_process(0)


func activate(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  var player: Player = user as Player
  if player != null:
    player._change_state(player.state_swing)
  # on_hit passes the user's health, which queue_free doesn't take
  user.on_hit.connect(queue_free.unbind(1))
  user.ray.add_exception(self)
  set_collision_mask_value(3 if actor_type == "Player" else 2, true)
  position = user.position
  if player != null:
    # Swing from up on top when standing on switch blocks.
    position.y -= player.stand_height

  anim.play(str("Swing", user.sprite_direction))
  Sound.play(SOUNDS[randi() % SOUNDS.size()])


func _on_swing_finished() -> void:
  # Only end the swing if something else (like getting hit) hasn't
  # already moved the user to a different state
  var player: Player = user as Player
  if player == null or player.current_state == player.state_swing:
    user._change_state(user.state_default)
  queue_free()


func _on_body_entered(body: Object) -> void:
  # Actors are struck by polling overlaps in _physics_process.
  if body is Actor:
    return
  var map: Map = Map.of(body)
  if map != null:
    var cell: Vector2 = map.local_to_map(target_cell_position)
    map.slash(cell)
