extends Action

signal on_hit

static var TINK_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Sword_Tap.wav")

# Link's arrow flies at $30, 180 px/s (see docs/ladx_reference.md,
# "Movement speeds"). enemy_arrow.tscn sets its own.
@export var speed: int = 180
@export var fall_speed: int = 20

var velocity: Vector2 = Vector2.ZERO
var _done: bool = false

@onready var anim: AnimationPlayer = $AnimationPlayer


func _physics_process(delta: float) -> void:
  position += velocity * delta


func activate(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  # Walls, and the other side's bodies: enemies for the player's arrows,
  # the player for an enemy's.
  collision_mask = 0
  set_collision_mask_value(1, true)
  var target: String = "Enemy" if actor_type == "Player" else "Player"
  set_collision_mask_value(Actor.BODY_LAYERS[target], true)

  position = user.position
  match user.move_direction:
    Vector2.LEFT:
      rotate(deg_to_rad(90))
    Vector2.UP:
      rotate(deg_to_rad(180))
    Vector2.RIGHT:
      rotate(deg_to_rad(270))
    Vector2.DOWN:
      pass
  velocity = user.move_direction * speed


func cleanup() -> void:
  _let_user_shoot_again()
  queue_free()


# Tells the player this arrow no longer counts toward their limit in the
# air. Only once, though a landed arrow can also leave the screen as it
# falls. Enemies don't limit their arrows, and a user may be gone by the
# time it lands.
func _let_user_shoot_again() -> void:
  if _done:
    return
  _done = true
  if is_instance_valid(user) and user is Player:
    (user as Player)._on_arrow_done()


func _on_body_entered(body: Object) -> void:
  if body is Actor:
    # Stops on whatever it touches, hurt or not; a shield just stops it.
    if strike(body as Actor) != Contact.NONE:
      set_deferred("monitoring", false)
      cleanup()
    return
  set_deferred("monitoring", false)
  _let_user_shoot_again()
  emit_signal("on_hit")
  if Map.of(body) != null or body is SwitchBlock:
    _hit_wall()


func _hit_wall() -> void:
  velocity = Vector2.DOWN * fall_speed
  Sound.play(TINK_SFX)
  anim.play("wall_hit")


func _on_visible_on_screen_notifier_2d_screen_exited() -> void:
  _let_user_shoot_again()
  queue_free()
