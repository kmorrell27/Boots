extends Action
## An Octorok's rock. Hitting a wall follows Link's Awakening
## (LADX-Disassembly: entities/03_arrow.asm "ArrowRenderAndMove" and
## "ArrowRockAfterHittingWall"): it pops up and back off the wall, then
## vanishes. Hitting someone does the same ("CheckLinkCollisionWithProjectile").

const FPS: float = 60.0
const TINK_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Sword_Tap.wav")
## Off a wall, both X and Y speeds are negated and divided by 8.
const WALL_REBOUND: float = -1.0 / 8.0
## Upward speed off a wall: $10 = 1 px/frame.
const WALL_POP_SPEED: float = 1.0 * FPS
## The rock is removed 23 frames after hitting a wall (countdown $18,
## unloaded at 1).
const WALL_POP_TIME: float = 23.0 / FPS

@export var speed: int = 120

var velocity: Vector2 = Vector2.ZERO
var bounced: bool = false
# Height off the ground while popping off a wall, and its vertical speed.
var z: float = 0.0
var z_velocity: float = 0.0
# Counts down once the rock has hit a wall; it's removed at 0.
var pop_time_left: float = -1.0

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
  body_entered.connect(_on_body_entered)
  # A rock that misses everything is removed once it leaves the screen.
  var notifier: VisibleOnScreenNotifier2D = VisibleOnScreenNotifier2D.new()
  notifier.screen_exited.connect(queue_free)
  add_child(notifier)


func _physics_process(delta: float) -> void:
  position += velocity * delta
  if pop_time_left < 0:
    return
  # LADX doesn't stop the fall at the ground, so it drops a little below
  # where it hit before vanishing.
  z += z_velocity * delta
  z_velocity -= Liftable.GRAVITY * delta
  sprite.position.y = -z
  pop_time_left -= delta
  if pop_time_left <= 0:
    queue_free()


func activate(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  _aim_at_other_side()

  position = user.position
  velocity = user.move_direction * speed


func cleanup() -> void:
  queue_free()


func bounce() -> void:
  if (!bounced):
    set_collision_layer_value(2, true)
    set_collision_layer_value(3, false)
    actor_type = "Player"
    _aim_at_other_side()
    velocity = velocity * -1
    bounced = true


# Watches for walls, and for bodies of the side opposite actor_type: the
# player's layer (2) when thrown by an enemy, enemies' (3) once a shield
# sends it back.
func _aim_at_other_side() -> void:
  var player_side: bool = actor_type == "Player"
  set_collision_mask_value(1, true)
  set_collision_mask_value(2, not player_side)
  set_collision_mask_value(3, player_side)


# Pops up and back off whatever it hit. It can't hit anything while it
# falls. LADX only makes the poke sound for walls.
func _pop_off(tink: bool) -> void:
  set_deferred("monitoring", false)
  velocity *= WALL_REBOUND
  z_velocity = WALL_POP_SPEED
  pop_time_left = WALL_POP_TIME
  if tink:
    Sound.play(TINK_SFX)


func _on_body_entered(body: Object) -> void:
  if pop_time_left >= 0:
    return
  if Map.of(body) != null or body is SwitchBlock:
    _pop_off(true)
    return
  if not body is Actor:
    return
  match strike(body as Actor):
    Contact.HIT:
      _pop_off(false)
    Contact.BLOCKED:
      # Layers can't change mid physics callback.
      call_deferred("bounce")
