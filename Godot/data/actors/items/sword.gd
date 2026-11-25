extends Action

const SOUNDS: Array[AudioStreamWAV] = [
  preload("res://data/sfx/LA_Sword_Slash1.wav"),
  preload("res://data/sfx/LA_Sword_Slash2.wav"),
  preload("res://data/sfx/LA_Sword_Slash3.wav"),
  preload("res://data/sfx/LA_Sword_Slash4.wav"),
]
const CHARGE_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Sword_Charge.wav")
const SPIN_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Sword_Spin.wav")
const POKE_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Sword_Tap.wav")
# Poking (see docs/ladx_reference.md): when the held sword hits an enemy or
# a wall, it thrusts forward for 12 frames and the spin charge starts over.
const POKE_FRAMES: int = 12
# While poking, the player shows the last swing frame (arm out), so the
# sword takes the last pose of the swing animations, which fits that hand.
# Same layout as HOLD_POSES.
const POKE_POSES: Dictionary = {
  "Right": [Vector2(14, 4), PI / 2, Vector2(13, 4), Vector2(1, 0.5)],
  "Left": [Vector2(-14, 4), PI * 1.5, Vector2(-13, 4), Vector2(1, 0.5)],
  "Up": [Vector2(-4, -15), 0.0, Vector2(-4, -14), Vector2(0.5, 1)],
  "Down": [Vector2(4, 16), PI, Vector2(4, 14), Vector2(0.5, 1)],
}
# Spin attack (see docs/ladx_reference.md). Holding the sword out after a
# swing charges it by 1 a frame; at MAX_CHARGE (40 frames) it's ready.
const MAX_CHARGE: int = 40
# The spin counts down from SPIN_LENGTH by 1 a frame, plus 1 more every 4th
# frame (about 26 frames), stepping the sword round 8 positions.
const SPIN_LENGTH: int = 32
# LADX hits anything within 24 px of Link during the spin: a 48 px box, or
# 3 times the 16 px hitbox shape.
const SPIN_HITBOX_SCALE: Vector2 = Vector2(3, 3)
const SPIN_DAMAGE_SCALE: float = 2.0
# Where the sword points at each step of the spin, by the way the user
# faced when it started. Each starts 45 degrees past the facing direction
# and ends on it: clockwise facing right, anticlockwise otherwise.
const SPIN_ORDER: Dictionary = {
  "Right": [
    Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0),
    Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0),
  ],
  "Left": [
    Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0),
    Vector2(1, -1), Vector2(0, -1), Vector2(-1, -1), Vector2(-1, 0),
  ],
  "Up": [
    Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(0, 1),
    Vector2(1, 1), Vector2(1, 0), Vector2(1, -1), Vector2(0, -1),
  ],
  "Down": [
    Vector2(1, 1), Vector2(1, 0), Vector2(1, -1), Vector2(0, -1),
    Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(0, 1),
  ],
}
# The sword sprite for each spin direction, taken from the swing poses.
# Frame 0 is the straight blade (pointing up unrotated), frame 1 the
# diagonal one (pointing up and right).
# [sprite position, sprite rotation, sprite frame]
const SPIN_POSES: Dictionary = {
  Vector2(1, 0): [Vector2(14, 4), PI / 2, 0],
  Vector2(1, 1): [Vector2(11, 11), PI / 2, 1],
  Vector2(0, 1): [Vector2(4, 15), PI, 0],
  Vector2(-1, 1): [Vector2(-11, 11), PI, 1],
  Vector2(-1, 0): [Vector2(-14, 4), PI * 1.5, 0],
  Vector2(-1, -1): [Vector2(-13, -13), PI * 1.5, 1],
  Vector2(0, -1): [Vector2(-4, -15), 0.0, 0],
  Vector2(1, -1): [Vector2(13, -13), 0.0, 1],
}
# Pegasus Boots: the sword held straight out in front, like the last frame of
# each swing but pulled in so the hilt meets the narrower walk sprite.
# [sprite position, sprite rotation, hitbox position, hitbox scale]
const HOLD_POSES: Dictionary = {
  "Right": [Vector2(11, 4), PI / 2, Vector2(10, 4), Vector2(1, 0.5)],
  "Left": [Vector2(-11, 4), PI * 1.5, Vector2(-10, 4), Vector2(1, 0.5)],
  "Up": [Vector2(-4, -14), 0.0, Vector2(-4, -13), Vector2(0.5, 1)],
  "Down": [Vector2(4, 15), PI, Vector2(4, 14), Vector2(0.5, 1)],
}

enum Mode { SWING, HOLD, SPIN }

# HOLD: held out in front, during a Pegasus Boots charge or while charging a
# spin attack.
var mode: Mode = Mode.SWING
# Frames spent charging a spin attack, or -1 when held out by the boots,
# which never charge it.
var charge: int = -1
var charged: bool:
  get:
    return charge >= MAX_CHARGE
# Frames left in a poke.
var _poke_frames: int = 0
var poking: bool:
  get:
    return _poke_frames > 0
var _spin_counter: int = 0
var _spin_step: int = -1
var _spin_facing: String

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
  if mode == Mode.SWING:
    strike_overlapping()
    return
  if not is_instance_valid(user):
    queue_free()
    return
  # Follow the user.
  position = user.position
  if mode == Mode.HOLD:
    _process_hold()
  else:
    _process_spin()


func _process_hold() -> void:
  # Held out, the blade keeps hitting whatever stays on it; strike() waits
  # out each hurt state between hits. Struck first, so a poke this starts
  # shows this frame.
  for body: Node2D in get_overlapping_bodies():
    var actor: Actor = body as Actor
    if actor != null:
      strike_held(actor)
  var pose: Array = HOLD_POSES[user.sprite_direction]
  if _poke_frames > 0:
    _poke_frames -= 1
    pose = POKE_POSES[user.sprite_direction]
  sword_sprite.frame = 0
  # Stay in the user's hand: follow their sprite's height when jumping, and
  # its lunge when poking.
  sword_sprite.position = pose[0] + user.sprite.position
  sword_sprite.rotation = pose[1]
  hitbox.position = pose[2] + Vector2(user.sprite.position.x, 0)
  hitbox.scale = pose[3]
  # The sword is only held (and charging) between pokes.
  if charge >= 0 and charge < MAX_CHARGE and _poke_frames == 0:
    charge += 1
    if charge == MAX_CHARGE:
      Sound.play(CHARGE_SFX)


# Strikes actor with the held-out sword. Hurting it, or hitting its shield,
# pokes, which also starts the spin charge over.
func strike_held(actor: Actor) -> void:
  var fresh: bool = actor.current_state != actor.state_hurt
  var contact: Contact = strike(actor)
  if (contact == Contact.HIT and fresh) or contact == Contact.BLOCKED:
    poke()


# Thrusts the held sword forward and starts the spin charge over. Only
# while charging a spin: the boots' sword never pokes.
func poke() -> void:
  if charge < 0 or poking:
    return
  charge = 0
  _poke_frames = POKE_FRAMES
  var player: Player = user as Player
  if player != null:
    player.show_poke()


# Pokes the wall in front, with LADX's poking sound.
func poke_wall() -> void:
  if charge < 0 or poking:
    return
  poke()
  Sound.play(POKE_SFX)


# LADX's UpdateSpinAttackAnimation.
func _process_spin() -> void:
  _spin_counter -= 1
  _show_spin_step(7 - (_spin_counter >> 2))
  strike_overlapping()
  if Engine.get_physics_frames() % 4 == 0:
    _spin_counter -= 1
  if _spin_counter <= 0:
    _end_spin()


func _show_spin_step(step: int) -> void:
  var dir: Vector2 = SPIN_ORDER[_spin_facing][step]
  var pose: Array = SPIN_POSES[dir]
  sword_sprite.position = pose[0] + Vector2(0, user.sprite.position.y)
  sword_sprite.rotation = pose[1]
  sword_sprite.frame = pose[2]
  if step == _spin_step:
    return
  _spin_step = step
  var player: Player = user as Player
  if player != null:
    player.face_spin(dir)
  # The blade cuts grass all the way round.
  var map: Map = Map.containing(user)
  if map != null:
    map.slash(map.local_to_map(map.to_local(user.global_position + dir * 16)))


func _end_spin() -> void:
  var player: Player = user as Player
  if player != null and player.current_state == player.state_spin:
    player._change_state(player.state_default)
  queue_free()


# Holds the sword out in front of u until freed, hitting enemies it touches.
func hold(u: Actor) -> void:
  user = u
  actor_type = user.actor_type
  mode = Mode.HOLD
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


# Lets go of a fully charged sword: spins it once round the user, hitting
# everything nearby.
func spin() -> void:
  mode = Mode.SPIN
  charge = -1
  damage *= SPIN_DAMAGE_SCALE
  _struck.clear()
  _spin_counter = SPIN_LENGTH
  _spin_step = -1
  _spin_facing = user.sprite_direction
  hitbox.position = Vector2.ZERO
  hitbox.scale = SPIN_HITBOX_SCALE
  Sound.play(SPIN_SFX)
  # Show the first step now; the countdown starts on our next frame.
  _show_spin_step(0)


func _on_swing_finished() -> void:
  var player: Player = user as Player
  # Still holding the button: keep the sword out and charge a spin attack.
  if player != null and player.hold_sword(self):
    mode = Mode.HOLD
    charge = 0
    _physics_process(0)
    return
  # Only end the swing if something else (like getting hit) hasn't
  # already moved the user to a different state
  if player == null or player.current_state == player.state_swing:
    user._change_state(user.state_default)
  queue_free()


func _on_body_entered(body: Object) -> void:
  # Actors are struck by polling overlaps in _physics_process. The spin
  # cuts grass as it goes round.
  if body is Actor or mode == Mode.SPIN:
    return
  var map: Map = Map.of(body)
  if map != null:
    var cell: Vector2i = map.local_to_map(target_cell_position)
    map.slash(cell)
