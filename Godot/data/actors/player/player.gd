class_name Player
extends Actor

const DOUBLE_TAP_WINDOW_MS: int = 200
const ROLL_TIME: float = 0.3
const JUMP_HEIGHT: float = 16.0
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
var can_shoot_again: bool = true
var can_bomb_again: bool = true
var carrying: Liftable = null
var push_timer: float = 0.0
var show_shield: bool = false
var roll_dir: Vector2 = Vector2.ZERO
var _last_tap_ms: int = -DOUBLE_TAP_WINDOW_MS

@onready var shadow: Sprite2D = $Shadow
@onready var shield_collider: CollisionShape2D = $ShieldCollider


func _ready() -> void:
  super._ready()
  ray.set_collision_mask_value(4, true) # Liftables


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
  # Taking damage makes you drop whatever you're holding
  if amount > 0 and carrying:
    if is_instance_valid(carrying):
      carrying.drop()
    carrying = null
  super.hit(amount, pos)


func _change_state(new_state: Callable) -> void:
  # Rolling speeds up the sprite; make sure it's restored however we leave.
  sprite.speed_scale = 1
  super._change_state(new_state)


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
  if collided and elapsed_state_time > 1 and _hit_wall_head_on():
    charging = false
    _change_state(state_default)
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
    charging = false
  _update_sprite_direction(input_direction)


func state_swing(_delta: float) -> void:
  _check_collisions(push_timer)
  _play_animation("Swing")


func state_arrow(_delta: float) -> void:
  if !Input.is_action_pressed("x"):
    sprite.stop()
    if can_shoot_again:
      _use_item(arrow)
      can_shoot_again = false
    _change_state(state_default)
    return
  _walk()


func state_drown(_delta: float) -> void:
  # State init
  if sprite.animation != "SwimDown":
    sprite.animation = "SwimDown"
    sprite.stop()
    Sound.play(DROWN_SFX)

  # Show drown effect. Instance frees itself
  if elapsed_state_time > 0.25:
    sprite.hide()


func state_respawning(_delta: float) -> void:
  if elapsed_state_time >= 1:
    _respawn()


func _respawn() -> void:
  position = last_safe_position
  sprite.show()
  Sound.play(hit_sfx)
  _change_state(state_default)


func _on_scroll_completed() -> void:
  last_safe_position = position


func _on_can_bomb_again() -> void:
  can_bomb_again = true


func _clear_carrying_flag() -> void:
  carrying = null


func _on_can_shoot_again() -> void:
  can_shoot_again = true


# A: throw what we're holding, otherwise lift, otherwise drop a bomb.
func _on_a_pressed() -> void:
  if carrying:
    if is_instance_valid(carrying):
      # A bomb could explode in our hands
      carrying.throw()
    else:
      print_debug("Dealwiththis %s", carrying)
    carrying = null
  elif not _try_lift() and can_bomb_again:
    _use_item(bomb)
    can_bomb_again = false


# Lifts whatever Liftable is in front of us. Returns whether it did.
func _try_lift() -> bool:
  if ray.is_colliding():
    var other: Object = ray.get_collider()
    var liftable: Liftable = other as Liftable
    if liftable and liftable.can_be_lifted():
      _play_animation("Pull")
      carrying = liftable
      liftable.lift(self)
      return true
  return false


func _walk() -> void:
  velocity = input_direction * speed
  move_and_slide()


func _hit_wall_head_on() -> bool:
  return get_last_slide_collision().get_normal() == -move_direction


# Facing right with the shield out, the shield is hidden behind the body,
# so the plain side animations are used.
func _play_animation(animation: String) -> void:
  if sprite_direction == "Right" and animation in ["WalkShield", "StandShield"]:
    animation = animation.trim_suffix("Shield")
  super._play_animation(animation)


func _handle_charging_movement() -> void:
  velocity = move_direction * speed * 3
  if move_direction.x != 0:
    velocity += Vector2(0, input_direction.y * speed)
  elif move_direction.y != 0:
    velocity += Vector2(input_direction.x * speed, 0)
