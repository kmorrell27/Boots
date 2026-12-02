class_name Player
extends Actor

const DOUBLE_TAP_WINDOW_MS: int = 200
const ROLL_TIME: float = 0.3
const JUMP_HEIGHT: float = 16.0
# Running into a wall with the Pegasus Boots (see docs/ladx_reference.md):
# a small hop backward plus a screen shake.
# Pegasus Boots run speed: 2 px/frame, as in Link's Awakening.
const RUN_SPEED: float = 120.0
const BONK_SPEED: float = RUN_SPEED / 4 # px/s backward
const BONK_HOP_SPEED: float = 90.0 # px/s upward
const BONK_GRAVITY: float = 450.0 # px/s²
const BONK_SHAKE_FRAMES: int = 32
const BONK_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Bounce.wav")
# Bottomless pits (see docs/ladx_reference.md). All timings are in frames.
# Standing over a pit tile drags you 1 px toward its center every 4 frames.
const PIT_PULL_INTERVAL: int = 4
# Your own movement only applies every other frame for the first 24 frames
# over a pit, then every 8th frame, so you can only escape if you're quick.
const PIT_MAX_SLIPPING: int = 24
# You fall once you're within this many px of the pit's center on both axes.
const PIT_FALL_RADIUS: float = 2.0
# Where under the player the pit is checked, relative to position.
const PIT_PROBE_OFFSET: Vector2 = Vector2.ZERO
# The fall: 3 shrinking steps of 16 frames (the last held twice), then
# hidden for 32 frames before respawning.
const FALL_STEP_FRAMES: int = 16
const FALL_SCALES: Array[float] = [1.0, 0.75, 0.5, 0.5, 0.0, 0.0]
const FALL_DAMAGE: float = 0.5
# Jumping off ledges (see docs/ladx_reference.md). Push against a ledge tile
# in its direction for this many frames (instantly with the boots)...
const LEDGE_PUSH_FRAMES: int = 12
# ...to hop off at 1 px/frame with Z speed $1C and the usual gravity: about
# 28 frames in the air, 28 px forward, peaking around 12 px up.
const LEDGE_JUMP_SPEED: float = 60.0
const LEDGE_JUMP_Z_SPEED: float = 105.0
const LEDGE_JUMP_GRAVITY: float = 450.0
const LEDGE_JUMP_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Jump.wav")
# Standing on raised switch blocks (see docs/ladx_reference.md): the sprite
# rides up 4 px over about 9 frames as the blocks rise.
const SWITCH_BLOCK_HEIGHT: float = 4.0
const SWITCH_BLOCK_RISE_SPEED: float = SWITCH_BLOCK_HEIGHT / (9.0 / 60.0)
# Pushing into a wall you face for this many frames with the sword held out
# pokes it (see docs/ladx_reference.md).
const SWORD_POKE_PUSH_FRAMES: int = 12
# While poking, the sprite lunges this far toward a poke to the left or
# right (LADX's wC13C). Up and down don't move.
const SWORD_POKE_LUNGE: float = 3.0
const ARROW_MAX_ACTIVE: int = 2
const STEP_DOWN_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Link_Land.wav")
const TAP_DIRECTIONS: Dictionary = {
  "left": Vector2.LEFT,
  "right": Vector2.RIGHT,
  "up": Vector2.UP,
  "down": Vector2.DOWN,
}
const SHIELD_OFFSETS: Dictionary = {
  Vector2.LEFT: Vector2(1, -9),
  Vector2.RIGHT: Vector2(18, -9),
  Vector2.UP: Vector2(-9, -17),
  Vector2.DOWN: Vector2(-9, -3),
}
# Pressing any of these drops the shield.
const ITEM_BUTTONS: Array[String] = ["a", "b", "x", "y", "l"]
# What A can reach to talk or lift: a box INTERACT_REACH px long ahead of
# our center, INTERACT_WIDTH px across, seeing Liftables (layer 4) and NPCs
# (layer 5).
const INTERACT_REACH: float = 10.0
const INTERACT_WIDTH: float = 6.0
const INTERACT_MASK: int = (1 << 3) | (1 << 4)

var boots: PackedScene = preload("res://data/actors/items/boots.tscn")
var bomb: PackedScene = preload("res://data/actors/items/bomb.tscn")
var arrow: PackedScene = preload("res://data/actors/items/arrow.tscn")
var feather: PackedScene = preload("res://data/actors/items/feather.tscn")
var shield: PackedScene = preload("res://data/actors/items/shield.tscn")
var sword: PackedScene = preload("res://data/actors/items/sword.tscn")
var input_direction: Vector2 = Vector2.ZERO:
  get:
    return Input.get_vector("left", "right", "up", "down")
var elevation: float = 0.0
var jump_peaked: bool = false
var last_safe_position: Vector2
# Arrows still flying. Up to ARROW_MAX_ACTIVE may be, as LADX's
# ARROW_MAX_ACTIVE_COUNT; each one calls _on_arrow_done once when it lands.
var arrows_in_flight: int = 0
var can_bomb_again: bool = true
var carrying: Liftable = null
var push_timer: float = 0.0
var show_shield: bool = false
var roll_dir: Vector2 = Vector2.ZERO
# The sword held out in front during a Pegasus Boots charge.
var run_sword: Action = null
# The sword held out after a swing to charge a spin attack, then spun.
var charge_sword: Action = null
var _wall_poke_frames: int = 0
var bonk_z_speed: float = 0.0
var _last_tap_ms: int = -DOUBLE_TAP_WINDOW_MS
var _pit_slip_frames: int = 0
var _fall_frames: int = 0
var _ledge_push_frames: int = 0
var ledge_z_speed: float = 0.0
# On top of raised SwitchBlocks, walking over them instead of into them.
var on_switch_blocks: bool = false
# How far the sprite is lifted for standing on blocks, on top of elevation.
var stand_height: float = 0.0

@onready var shadow: Sprite2D = $Shadow
@onready var shield_collider: CollisionShape2D = $ShieldCollider


# Getting hit, as LADX's Link (see docs/ladx_reference.md, "Getting hit"):
# knocked back at $14 (75 px/s) for 16 frames, 20 px, without control, and
# invincible for 80 frames ($50) from the hit.
func _init() -> void:
  knockback_speed = 75.0
  knockback_time = 16.0 / 60
  invincible_time = 80.0 / 60


func _ready() -> void:
  super._ready()
  add_to_group("player")
  # NPCs: we bump into them (and can talk to them, see _things_in_front).
  set_collision_mask_value(5, true)


func _physics_process(delta: float) -> void:
  var start: Vector2 = position
  super._physics_process(delta)
  _apply_pit(start)
  _update_switch_blocks(delta)
  _sync_run_sword()


# Called by a SwitchBlock that rises under us. Until we step off, every
# switch block stops colliding with us; walls still do.
func stand_on_switch_blocks() -> void:
  if on_switch_blocks:
    return
  on_switch_blocks = true
  for node: Node in get_tree().get_nodes_in_group("switch_block"):
    add_collision_exception_with(node as PhysicsBody2D)


# Steps down once we're clear of every raised block, and lifts the sprite
# while we're up. Like LADX, only checked on the ground, so jumping off the
# edge keeps us up until we land.
func _update_switch_blocks(delta: float) -> void:
  if on_switch_blocks and elevation == 0 and not _over_raised_switch_block():
    on_switch_blocks = false
    for node: Node in get_tree().get_nodes_in_group("switch_block"):
      remove_collision_exception_with(node as PhysicsBody2D)
    Sound.play(STEP_DOWN_SFX)
  if on_switch_blocks:
    stand_height = move_toward(
      stand_height, SWITCH_BLOCK_HEIGHT, SWITCH_BLOCK_RISE_SPEED * delta
    )
  else:
    stand_height = 0.0
  sprite.position.y = -(elevation + stand_height)
  shadow.position.y = -stand_height


# Whether any part of us overlaps a raised switch block. Using the whole
# body (not one point, as LADX does) means we never step down while still
# partly inside a block. Tests the shapes directly rather than asking the
# physics space, which doesn't see a block's collision until the frame after
# it rises.
func _over_raised_switch_block() -> bool:
  for node: Node in get_tree().get_nodes_in_group("switch_block"):
    var block: SwitchBlock = node as SwitchBlock
    if block.raised and collision.shape.collide(
      collision.global_transform, block.shape.shape, block.shape.global_transform
    ):
      return true
  return false


# Double-tapping the direction you're facing starts a roll.
func _unhandled_input(event: InputEvent) -> void:
  for action: String in TAP_DIRECTIONS:
    if event.is_action_pressed(action, false):
      var dir: Vector2 = TAP_DIRECTIONS[action]
      var now: int = Time.get_ticks_msec()
      if (
        current_state == state_default
        and dir == move_direction
        and now - _last_tap_ms < DOUBLE_TAP_WINDOW_MS
      ):
        roll_dir = dir
        _change_state(state_rolling)
      _last_tap_ms = now


func hit(amount: float, pos: Vector2) -> void:
  if scripted:
    return
  # Taking damage makes you drop whatever you're holding
  if amount > 0 and carrying:
    if is_instance_valid(carrying):
      carrying.drop()
    carrying = null
  super.hit(amount, pos)


func _change_state(new_state: Callable) -> void:
  # Rolling speeds up the sprite; make sure it's restored however we leave.
  sprite.speed_scale = 1
  # Undo a poke's lunge.
  sprite.position.x = 0
  # A charge only carries over between running and jumping.
  if new_state != state_run and new_state != state_jump:
    charging = false
  # The spin sword is put away once we're neither charging nor spinning it.
  if new_state != state_sword_charge and new_state != state_spin:
    if is_instance_valid(charge_sword):
      charge_sword.queue_free()
    charge_sword = null
  super._change_state(new_state)


# A cutscene can start mid-jump; put us back on the ground.
func hold() -> void:
  super.hold()
  elevation = 0.0
  jump_peaked = false
  shadow.visible = false
  push_timer = 0.0


func _walk_animation() -> String:
  return "Carry" if carrying else "Walk"


func _show_idle() -> void:
  if carrying:
    _play_animation("Carry")
    sprite.stop()
  else:
    super._show_idle()


func state_rolling(_delta: float) -> void:
  sprite.speed_scale = 2
  _play_animation("Jump")
  velocity = roll_dir * speed * 2
  move_and_slide()
  _update_sprite_direction(input_direction)
  _check_collisions()
  if elapsed_state_time >= ROLL_TIME:
    _change_state(state_default)


func state_default(delta: float) -> void:
  _walk()
  _update_sprite_direction(input_direction)
  if _try_ledge_jump(false):
    return
  _check_collisions(push_timer)

  # Handle animations
  var pushing: bool = (
    velocity != Vector2.ZERO
    and is_on_wall()
    and test_move(transform, move_direction)
  )
  if pushing:
    _play_animation("Push")
    push_timer += delta
  else:
    push_timer = 0
    if carrying:
      _play_animation("Carry")
    elif velocity:
      _play_animation("WalkShield" if show_shield else "Walk")
    else:
      _play_animation("StandShield" if show_shield else "Stand")
    if not velocity:
      sprite.stop()

  # Handle item usage
  for button: String in ITEM_BUTTONS:
    if Input.is_action_just_pressed(button):
      show_shield = false
      break

  if Input.is_action_just_pressed("a"):
    _on_a_pressed()
  elif Input.is_action_just_pressed("b"):
    _use_item(feather)
  if Input.is_action_just_pressed("x"):
    _change_state(state_arrow)
  if Input.is_action_just_pressed("y"):
    _use_item(sword)
  if Input.is_action_just_pressed("l"):
    current_action_node = _use_item(boots)
  if Input.is_action_just_pressed("r"):
    current_action_node = _use_item(shield)


func state_shield(_delta: float) -> void:
  is_defending = true
  show_shield = true
  _check_collisions(push_timer)
  if !Input.is_action_pressed("r"):
    _change_state(state_default)
    return
  _play_animation(
    "StandShieldActive" if input_direction == Vector2.ZERO
    else "WalkShieldActive",
  )
  shield_collider.position = SHIELD_OFFSETS[move_direction]
  shield_collider.rotation_degrees = 90 if move_direction.x != 0 else 0
  _walk()


func state_run(_delta: float) -> void:
  if !Input.is_action_pressed("l"):
    charging = false
    _change_state(state_default)
    return
  # We've come back from jumping or something and want to play
  # the sound again
  if current_action_node == null:
    current_action_node = _use_item(boots)
  _play_animation("Walk")
  velocity = input_direction * speed
  if elapsed_state_time > 1 or charging:
    # Steering away from the run direction cancels the charge
    if input_direction != Vector2.ZERO and input_direction.dot(move_direction) <= 0:
      charging = false
      # I shouldn't do this but I bet it works
      elapsed_state_time = 0
      return
    charging = true
    # Always run
    _handle_charging_movement()
  else:
    _update_sprite_direction(input_direction)
  var collided: bool = move_and_slide()
  _check_collisions(push_timer)
  # Running into a ledge jumps straight off instead of bonking.
  if charging and _try_ledge_jump(true):
    return
  if collided and charging and _hit_wall_head_on():
    _bonk()
    return
  # Jumping is handled here so we don't have to leave the running state
  if Input.is_action_just_pressed("b"):
    _use_item(feather)


func state_jump(_delta: float) -> void:
  _play_animation("Jump")
  shadow.visible = true
  var jump_speed: int = 2 if elevation < 6 else 1

  if not jump_peaked:
    elevation = minf(elevation + jump_speed, JUMP_HEIGHT)
    jump_peaked = elevation >= JUMP_HEIGHT
  else:
    # Save this cliff logic somewhere
    #if (!cliff || (cliff && place_free(x, y))) {
    elevation = maxf(elevation - jump_speed, 0)
    if elevation == 0:
      jump_peaked = false
      _change_state(state_run if charging else state_default)
      shadow.visible = false
      Sound.play(LAND_SFX)
  sprite.position.y = -elevation
  if charging:
    _handle_charging_movement()
  else:
    velocity = input_direction * speed
  if move_and_slide() and charging and _hit_wall_head_on():
    _bonk()
    return
  _update_sprite_direction(input_direction)


# Knocked back off a wall after a charge: a short hop away from it.
func state_bonk(delta: float) -> void:
  _play_animation("Stand")
  bonk_z_speed -= BONK_GRAVITY * delta
  elevation = maxf(elevation + bonk_z_speed * delta, 0)
  sprite.position.y = -elevation
  velocity = -move_direction * BONK_SPEED
  move_and_slide()
  if elevation == 0:
    shadow.visible = false
    _change_state(state_default)


# Hopping off a ledge. Like LADX, there's no steering and no tile collision
# until we land. Unlike LADX, we don't land inside anything solid: if the
# cliff is more than one tile deep, we stay in the air until we're past it.
func state_ledge_jump(delta: float) -> void:
  _play_animation("Carry" if carrying else "Jump")
  ledge_z_speed -= LEDGE_JUMP_GRAVITY * delta
  elevation = maxf(elevation + ledge_z_speed * delta, 0)
  position += velocity * delta
  if elevation == 0 and not _overlapping_solid():
    shadow.visible = false
    Sound.play(LAND_SFX)
    _change_state(state_default)


func state_swing(_delta: float) -> void:
  _check_collisions(push_timer)
  _play_animation("Swing")


# Holding the sword out after a swing, charging a spin attack. Like
# drawing the bow, we can walk but keep facing the same way. Letting go
# spins once it's charged, and just lowers the sword before that.
func state_sword_charge(_delta: float) -> void:
  if not is_instance_valid(charge_sword):
    _change_state(state_default)
    return
  # We can't move while poking, and letting go waits for the poke to end.
  if charge_sword.get("poking"):
    velocity = Vector2.ZERO
    _wall_poke_frames = 0
    show_poke()
    return
  sprite.position.x = 0
  if not Input.is_action_pressed("y"):
    if charge_sword.get("charged"):
      _change_state(state_spin)
      charge_sword.call("spin")
    else:
      _change_state(state_default)
    return
  _walk()
  _check_collisions()
  _play_animation("Walk" if velocity else "Stand")
  if not velocity:
    sprite.stop()
  # LADX's wall poke (bank2.asm, around 02:72FA): the count only runs on
  # frames we push into a wall the way we face.
  var pushing: bool = (
    input_direction.dot(move_direction) > 0
    and is_on_wall()
    and test_move(transform, move_direction)
  )
  _wall_poke_frames = _wall_poke_frames + 1 if pushing else 0
  if _wall_poke_frames >= SWORD_POKE_PUSH_FRAMES:
    _wall_poke_frames = 0
    charge_sword.call("poke_wall")


# Spinning the sword. We can't move; the sword ends the spin.
func state_spin(_delta: float) -> void:
  velocity = Vector2.ZERO
  if not is_instance_valid(charge_sword):
    _change_state(state_default)


# Called by the sword at the end of a swing. If the button is still held,
# keeps it out to charge a spin attack. Returns whether it did.
func hold_sword(held: Action) -> bool:
  if current_state != state_swing or not Input.is_action_pressed("y"):
    return false
  _change_state(state_sword_charge)
  charge_sword = held
  _wall_poke_frames = 0
  return true


# Turns with the spinning sword, as Link does in LADX. Diagonals keep the
# last way we faced.
func face_spin(dir: Vector2) -> void:
  if dir.x != 0 and dir.y != 0:
    return
  move_direction = dir
  _show_swing_end()


# The poke pose: held still on the arm-out swing frame, lunging toward a
# poke to the side, as LADX does. Also called by the sword the moment a
# poke starts, so the walk cycle never shows for a frame.
func show_poke() -> void:
  _show_swing_end()
  sprite.position.x = move_direction.x * SWORD_POKE_LUNGE


# Holds the last (arm-out) frame of the swing animation.
func _show_swing_end() -> void:
  _play_animation("Swing")
  sprite.pause()
  sprite.frame = sprite.sprite_frames.get_frame_count(sprite.animation) - 1


func state_arrow(_delta: float) -> void:
  if !Input.is_action_pressed("x"):
    sprite.stop()
    if arrows_in_flight < ARROW_MAX_ACTIVE:
      _use_item(arrow)
      arrows_in_flight += 1
    _change_state(state_default)
    return
  # Facing is locked while drawing the bow: move_direction isn't updated
  # here, so the walk cycle plays in the original direction (strafing).
  _walk()
  _check_collisions()
  _play_animation("Walk" if velocity else "Stand")
  if not velocity:
    sprite.stop()


func state_drown(_delta: float) -> void:
  # State init
  if sprite.animation != "SwimDown":
    sprite.animation = "SwimDown"
    sprite.stop()
    Sound.play(DROWN_SFX)

  # Show drown effect. Instance frees itself
  if elapsed_state_time > 0.25:
    sprite.hide()


func state_fall(_delta: float) -> void:
  var step: int = floori(float(_fall_frames) / FALL_STEP_FRAMES)
  _fall_frames += 1
  if step >= FALL_SCALES.size():
    sprite.scale = Vector2.ONE
    health -= FALL_DAMAGE
    emit_signal("on_hit", health)
    if health <= 0:
      _die()
    else:
      _respawn()
    return
  sprite.visible = FALL_SCALES[step] > 0
  sprite.scale = Vector2.ONE * FALL_SCALES[step]


func state_respawning(_delta: float) -> void:
  if elapsed_state_time >= 1:
    _respawn()


func _respawn() -> void:
  position = last_safe_position
  sprite.show()
  sprite.scale = Vector2.ONE
  Sound.play(hit_sfx)
  _change_state(state_default)


# Where a fall into a pit puts the player back. Set on entering each room.
func remember_safe_position() -> void:
  last_safe_position = position


func _on_can_bomb_again() -> void:
  can_bomb_again = true


func _clear_carrying_flag() -> void:
  carrying = null


func _on_arrow_done() -> void:
  arrows_in_flight = maxi(arrows_in_flight - 1, 0)


# A: throw what we're holding, otherwise talk, otherwise lift, otherwise
# drop a bomb.
func _on_a_pressed() -> void:
  if carrying:
    if is_instance_valid(carrying):
      # A bomb could explode in our hands
      carrying.throw()
    else:
      print_debug("Dealwiththis %s", carrying)
    carrying = null
  elif _try_talk():
    pass
  elif not _try_lift() and can_bomb_again:
    _use_item(bomb)
    can_bomb_again = false


# Talks to the nearest NPC in front of us. Returns whether we did.
func _try_talk() -> bool:
  for thing: Object in _things_in_front():
    var npc: NPC = thing as NPC
    if npc and npc.can_talk():
      npc.interact(self)
      return true
  return false


# Lifts the nearest Liftable in front of us. Returns whether it did.
func _try_lift() -> bool:
  for thing: Object in _things_in_front():
    var liftable: Liftable = thing as Liftable
    if liftable and liftable.can_be_lifted():
      _play_animation("Pull")
      carrying = liftable
      liftable.lift(self)
      return true
  return false


# NPC bodies and Liftable areas in a short box ahead of us, the way we face,
# nearest first. Asked only when A is pressed.
func _things_in_front() -> Array[Object]:
  var box: RectangleShape2D = RectangleShape2D.new()
  box.size = (
    Vector2(INTERACT_REACH, INTERACT_WIDTH) if move_direction.x != 0
    else Vector2(INTERACT_WIDTH, INTERACT_REACH)
  )
  var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
  query.shape = box
  query.transform = Transform2D(
    0.0, global_position + move_direction * INTERACT_REACH / 2
  )
  query.collision_mask = INTERACT_MASK
  query.collide_with_areas = true
  query.exclude = [get_rid()]
  var found: Array[Object] = []
  for hit: Dictionary in get_world_2d().direct_space_state.intersect_shape(query, 8):
    found.append(hit.collider)
  found.sort_custom(func(a: Object, b: Object) -> bool:
    return _distance_to(a) < _distance_to(b)
  )
  return found


func _distance_to(thing: Object) -> float:
  var node: Node2D = thing as Node2D
  return global_position.distance_to(node.global_position) if node else INF


func _walk() -> void:
  velocity = input_direction * speed
  move_and_slide()


func _bonk() -> void:
  charging = false
  jump_peaked = false
  bonk_z_speed = BONK_HOP_SPEED
  shadow.visible = true
  _change_state(state_bonk)
  Sound.play(BONK_SFX)
  var camera: GridCamera = get_viewport().get_camera_2d() as GridCamera
  if camera:
    camera.shake(move_direction, BONK_SHAKE_FRAMES)


# Holds the sword out while charging, and puts it away otherwise.
func _sync_run_sword() -> void:
  var wanted: bool = (
    charging and (current_state == state_run or current_state == state_jump)
  )
  if wanted and not is_instance_valid(run_sword):
    run_sword = sword.instantiate()
    get_parent().add_child(run_sword)
    run_sword.call("hold", self)
  elif not wanted and is_instance_valid(run_sword):
    run_sword.queue_free()
    run_sword = null


# Enemies ahead meet the held-out sword before they can touch us.
func _touch_actor(actor: Actor) -> void:
  var held: Action = run_sword if is_instance_valid(run_sword) else charge_sword
  if (
    is_instance_valid(held)
    and (actor.global_position - global_position).dot(move_direction) > 0
  ):
    if held == charge_sword and current_state == state_sword_charge:
      held.call("strike_held", actor)
    else:
      held.strike(actor)
    return
  super._touch_actor(actor)


# Pit slipping, as in Link's Awakening: only while on the ground, so jumping
# clears pits. start is where we were before this frame's movement.
func _apply_pit(start: Vector2) -> void:
  var map: Map = get_parent() as Map
  var probe: Vector2 = global_position + PIT_PROBE_OFFSET
  var grounded: bool = (
    not scripted
    and elevation == 0
    and current_state != state_jump
    and current_state != state_bonk
    and current_state != state_ledge_jump
    and current_state != state_fall
    and current_state != state_respawning
  )
  if not grounded or map == null or not map.is_pit(probe):
    _pit_slip_frames = 0
    return

  _pit_slip_frames += 1
  var frame: int = Engine.get_physics_frames()
  # Our own movement only goes through on some frames.
  var move_mask: int = 1 if _pit_slip_frames < PIT_MAX_SLIPPING else 7
  if frame & move_mask != 0:
    position = start

  if frame % PIT_PULL_INTERVAL != 0:
    return
  var to_center: Vector2 = map.cell_center(probe) - probe
  global_position += to_center.sign()
  to_center -= to_center.sign()
  if absf(to_center.x) <= PIT_FALL_RADIUS and absf(to_center.y) <= PIT_FALL_RADIUS:
    _fall_into_pit()


func _fall_into_pit() -> void:
  if carrying:
    if is_instance_valid(carrying):
      carrying.drop()
    carrying = null
  _pit_slip_frames = 0
  _fall_frames = 0
  velocity = Vector2.ZERO
  _play_animation("Stand")
  sprite.stop()
  _change_state(state_fall)


# LADX's ledge check (bank2.asm, around 02:7053): pushing into a ledge tile
# that faces the way we're facing, while holding that way, for
# LEDGE_PUSH_FRAMES in a row, hops us off it. Running skips the wait.
# Returns whether we jumped.
func _try_ledge_jump(running: bool) -> bool:
  var dir: Vector2 = _ledge_ahead()
  var pushing: bool = running or input_direction.dot(dir) > 0
  if dir == Vector2.ZERO or dir != move_direction or not pushing:
    _ledge_push_frames = 0
    return false
  _ledge_push_frames += 1
  if not running and _ledge_push_frames < LEDGE_PUSH_FRAMES:
    return false

  _ledge_push_frames = 0
  jump_peaked = false
  velocity = dir * LEDGE_JUMP_SPEED
  ledge_z_speed = LEDGE_JUMP_Z_SPEED
  shadow.visible = true
  Sound.play(LEDGE_JUMP_SFX)
  _change_state(state_ledge_jump)
  return true


# The ledge direction of the tile we just walked into head-on, or
# Vector2.ZERO if it isn't a ledge.
func _ledge_ahead() -> Vector2:
  for i: int in get_slide_collision_count():
    var hit_info: KinematicCollision2D = get_slide_collision(i)
    var map: Map = Map.of(hit_info.get_collider())
    if map and hit_info.get_normal() == -move_direction:
      # The contact point is on the tile's edge; step 1 px into it.
      return map.ledge_direction(hit_info.get_position() + move_direction)
  return Vector2.ZERO


# Whether our body overlaps anything we'd normally collide with.
func _overlapping_solid() -> bool:
  var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
  query.shape = collision.shape
  query.transform = collision.global_transform
  query.collision_mask = collision_mask
  query.exclude = [get_rid()]
  return not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


func _hit_wall_head_on() -> bool:
  return get_last_slide_collision().get_normal() == -move_direction


# Facing right with the shield out, the shield is hidden behind the body,
# so the plain side animations are used.
func _play_animation(animation: String) -> void:
  if sprite_direction == "Right" and animation in ["WalkShield", "StandShield"]:
    animation = animation.trim_suffix("Shield")
  super._play_animation(animation)


func _handle_charging_movement() -> void:
  velocity = move_direction * RUN_SPEED
  if move_direction.x != 0:
    velocity += Vector2(0, input_direction.y * speed)
  elif move_direction.y != 0:
    velocity += Vector2(input_direction.x * speed, 0)
