class_name Weather
extends Node

# Rain, night and lightning for one map. Drop one into a map scene (as a
# child of the root) and set it up in the inspector; maps without one stay
# dry and lit, so interiors and dungeons need nothing.
#
# The rain is a 32x128 tile repeated across the world, not pinned to the
# screen, so it scrolls with the map on room transitions and shakes with the
# camera. It falls by stepping the tile down 16 px a frame, the way the
# source sheet's 8 frames do. Art is GBC-reduced by tools/vfx/gbc_weather.py.
#
# Night tints the world with a CanvasModulate. That multiplies every color
# by the same amount, which is a palette swap in GBC terms: tiles keep their
# 4 colors, just darker ones. Rain and lightning draw on their own canvas
# layer above the world and below the HUD, so the tint doesn't reach them;
# the rain is dimmed by its own, lighter tint so it still stands out.
#
# Splashes pop up at random spots on screen while it rains: one-tile,
# 8-frame animations pinned to the world, drawn under the falling rain.
#
# A lightning strike flashes the screen white for a frame, twice, shows a
# bolt, lights the world back up to full color and lets it fade to night,
# then rolls thunder after a short delay.

enum Intensity { NONE, LIGHT, HEAVY, POURING }


class RainLayer:
  var texture: Texture2D
  # Seconds per step.
  var step_time: float
  var offset: int = 0
  var _timer: float = 0.0


  func _init(p_texture: Texture2D, p_step_time: float) -> void:
    texture = p_texture
    step_time = p_step_time


  # Returns true when the layer moved and needs redrawing.
  func advance(delta: float) -> bool:
    _timer += delta
    if _timer < step_time:
      return false
    while _timer >= step_time:
      _timer -= step_time
      offset = (offset + RAIN_STEP) % texture.get_height()
    return true


class Splash:
  var position: Vector2
  # Seconds alive.
  var age: float = 0.0


  func _init(p_position: Vector2) -> void:
    position = p_position


  func frame() -> int:
    return int(age / SPLASH_FRAME_TIME)


const RAIN_STEP: int = 16
const HEAVY_TEXTURE: Texture2D = preload("res://data/vfx/rain_heavy.png")
const LIGHT_TEXTURE: Texture2D = preload("res://data/vfx/rain_light.png")
# Seconds per step, from the asset's readme.
const HEAVY_STEP_TIME: float = 0.1
const LIGHT_STEP_TIME: float = 0.05

# 8 frames of 16x16 side by side. Already 3 colors + transparent.
const SPLASH_TEXTURE: Texture2D = preload("res://data/vfx/20.07b - Weather Effects 2.0/weather effects, rain impact anim 16x16.png")
const SPLASH_SIZE: int = 16
const SPLASH_FRAMES: int = 8
# Seconds per frame, from the asset's readme.
const SPLASH_FRAME_TIME: float = 0.075
# Splashes per second on screen, indexed by Intensity.
const SPLASH_RATES: Array[float] = [0.0, 10.0, 18.0, 28.0]

# Two bolts side by side, each 32x128 with its impact at the bottom.
const LIGHTNING_TEXTURE: Texture2D = preload("res://data/vfx/lightning.png")
const BOLT_SIZE: Vector2 = Vector2(32, 128)
# The bolt's top sits up to this far above the screen, so its impact lands
# somewhere in the bottom of the screen.
const BOLT_RISE: int = 16
# Keep the bolt this far in from the screen's sides.
const BOLT_MARGIN: int = 16
const FLASH_FRAMES: int = 1
# Dark frames between the two flashes.
const FLICKER_FRAMES: int = 3
const BOLT_TIME: float = 0.25
# How long the world takes to fade from full color back to night.
const FADE_TIME: float = 1.2
const THUNDER_SFX: AudioStream = preload("res://data/sfx/LA_Bomb_Explode.wav")
# Pitched down, the bomb becomes a rumble.
const THUNDER_PITCH: float = 0.45
const THUNDER_VOLUME_DB: float = -4.0
# Seconds from the flash to the thunder, picked at random.
const THUNDER_DELAY: Vector2 = Vector2(0.2, 1.0)
# Above the world, below the HUD (2) and the dialog box (3).
const SKY_LAYER: int = 1
# How much of the night tint the rain gets, 0 to 1.
const RAIN_NIGHT_DIMMING: float = 0.5

@export var intensity: Intensity = Intensity.LIGHT:
  set(value):
    intensity = value
    _build_rain()

@export_group("Storm")
@export var night: bool = false
# What the world's colors are multiplied by at night.
@export var night_color: Color = Color(0.2, 0.24, 0.42)
@export var lightning: bool = false
# Off, strikes still flash and thunder but no bolt is drawn, as if the
# lightning hit somewhere off screen.
@export var lightning_bolt: bool = true
# Seconds between strikes, picked at random between x and y.
@export var lightning_interval: Vector2 = Vector2(5.0, 14.0)

# Bottom layer first. Pouring puts heavy under light, as the readme says.
var _rain: Array[RainLayer] = []
var _splashes: Array[Splash] = []
var _splash_spawn: float = 0.0
var _last_view: Rect2
var _sky: CanvasLayer
var _drawer: Node2D
var _darkness: CanvasModulate
var _thunder: AudioStreamPlayer
var _strike_timer: float = 0.0
var _flash: bool = false
# Which bolt is showing, or -1, and where its top-left is in the world.
var _bolt: int = -1
var _bolt_position: Vector2


func _init() -> void:
  # Keep running while the tree is paused for screen scrolls, so the rain
  # is redrawn over the screen sliding in. Everything holds still meanwhile.
  process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
  _sky = CanvasLayer.new()
  _sky.layer = SKY_LAYER
  # Use the camera's transform, so the drawer works in world coordinates.
  _sky.follow_viewport_enabled = true
  add_child(_sky)
  _drawer = Node2D.new()
  _drawer.draw.connect(_on_drawer_draw)
  _sky.add_child(_drawer)

  if night:
    _darkness = CanvasModulate.new()
    _darkness.color = night_color
    add_child(_darkness)

  _thunder = AudioStreamPlayer.new()
  _thunder.stream = THUNDER_SFX
  _thunder.pitch_scale = THUNDER_PITCH
  _thunder.volume_db = THUNDER_VOLUME_DB
  add_child(_thunder)

  _reset_strike_timer()
  _build_rain()


func _process(delta: float) -> void:
  if get_tree().paused:
    delta = 0.0
  var dirty: bool = false
  for layer: RainLayer in _rain:
    if layer.advance(delta):
      dirty = true

  if _update_splashes(delta):
    dirty = true

  if lightning:
    _strike_timer -= delta
    if _strike_timer <= 0.0:
      _reset_strike_timer()
      strike()

  var view: Rect2 = _visible_rect()
  if dirty or view != _last_view:
    _last_view = view
    _drawer.queue_redraw()


# Strikes lightning somewhere on screen now.
func strike() -> void:
  if lightning_bolt:
    var view: Rect2 = _visible_rect()
    _bolt = randi() % 2
    _bolt_position = Vector2(
      roundf(randf_range(view.position.x + BOLT_MARGIN, view.end.x - BOLT_MARGIN - BOLT_SIZE.x)),
      view.position.y - randi_range(0, BOLT_RISE),
    )

  var frame: float = 1.0 / Engine.physics_ticks_per_second
  var flashes: Tween = _create_tween()
  flashes.tween_callback(_set_flash.bind(true))
  flashes.tween_interval(FLASH_FRAMES * frame)
  flashes.tween_callback(_set_flash.bind(false))
  flashes.tween_interval(FLICKER_FRAMES * frame)
  flashes.tween_callback(_set_flash.bind(true))
  flashes.tween_interval(FLASH_FRAMES * frame)
  flashes.tween_callback(_set_flash.bind(false))
  flashes.tween_interval(BOLT_TIME)
  flashes.tween_callback(_hide_bolt)

  if _darkness:
    _darkness.color = Color.WHITE
    var fade: Tween = _create_tween()
    fade.tween_property(_darkness, "color", night_color, FADE_TIME) \
      .set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    # The rain's tint follows the world's, so redraw it all the way down.
    fade.parallel().tween_method(_redraw.unbind(1), 0.0, 1.0, FADE_TIME)

  var thunder: Tween = _create_tween()
  thunder.tween_interval(randf_range(THUNDER_DELAY.x, THUNDER_DELAY.y))
  thunder.tween_callback(_thunder.play)

  _drawer.queue_redraw()


func _on_drawer_draw() -> void:
  var view: Rect2 = _visible_rect()
  var rain_tint: Color = Color.WHITE
  if _darkness:
    rain_tint = Color.WHITE.lerp(_darkness.color, RAIN_NIGHT_DIMMING)
  for splash: Splash in _splashes:
    var region: Rect2 = Rect2(splash.frame() * SPLASH_SIZE, 0, SPLASH_SIZE, SPLASH_SIZE)
    _drawer.draw_texture_rect_region(SPLASH_TEXTURE,
      Rect2(splash.position, Vector2(SPLASH_SIZE, SPLASH_SIZE)), region, rain_tint)
  for layer: RainLayer in _rain:
    var size: Vector2 = layer.texture.get_size()
    # Tiles are aligned to the world (plus the fall offset), covering view.
    var origin: Vector2 = Vector2(0, layer.offset)
    var first: Vector2 = ((view.position - origin) / size).floor() * size + origin
    var y: float = first.y
    while y < view.end.y:
      var x: float = first.x
      while x < view.end.x:
        _drawer.draw_texture(layer.texture, Vector2(x, y), rain_tint)
        x += size.x
      y += size.y

  if _bolt >= 0:
    var region: Rect2 = Rect2(Vector2(_bolt * BOLT_SIZE.x, 0), BOLT_SIZE)
    _drawer.draw_texture_rect_region(LIGHTNING_TEXTURE, Rect2(_bolt_position, BOLT_SIZE), region)

  if _flash:
    _drawer.draw_rect(view, Color.WHITE)


# Ages, retires and spawns splashes. Returns true when any frame changed.
func _update_splashes(delta: float) -> bool:
  var changed: bool = false
  var i: int = 0
  while i < _splashes.size():
    var splash: Splash = _splashes[i]
    var before: int = splash.frame()
    splash.age += delta
    var after: int = splash.frame()
    if after != before:
      changed = true
    if after >= SPLASH_FRAMES:
      _splashes.remove_at(i)
    else:
      i += 1

  _splash_spawn += delta * SPLASH_RATES[intensity]
  var view: Rect2 = _visible_rect()
  while _splash_spawn >= 1.0:
    _splash_spawn -= 1.0
    _splashes.append(Splash.new(Vector2(
      roundf(randf_range(view.position.x, view.end.x - SPLASH_SIZE)),
      roundf(randf_range(view.position.y, view.end.y - SPLASH_SIZE)),
    )))
    changed = true
  return changed


# A tween that holds still while the tree is paused, unlike this node.
func _create_tween() -> Tween:
  return create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)


func _redraw() -> void:
  _drawer.queue_redraw()


func _set_flash(on: bool) -> void:
  _flash = on
  _drawer.queue_redraw()


func _hide_bolt() -> void:
  _bolt = -1
  _drawer.queue_redraw()


func _reset_strike_timer() -> void:
  _strike_timer = randf_range(lightning_interval.x, lightning_interval.y)


func _build_rain() -> void:
  _rain.clear()
  _splashes.clear()
  _splash_spawn = 0.0
  if intensity in [Intensity.HEAVY, Intensity.POURING]:
    _rain.append(RainLayer.new(HEAVY_TEXTURE, HEAVY_STEP_TIME))
  if intensity in [Intensity.LIGHT, Intensity.POURING]:
    _rain.append(RainLayer.new(LIGHT_TEXTURE, LIGHT_STEP_TIME))
  if _drawer:
    _drawer.queue_redraw()


# The part of the world on screen, camera shake included.
func _visible_rect() -> Rect2:
  var viewport: Viewport = get_viewport()
  if viewport == null:
    return Rect2()
  return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
