class_name TitleScreen
extends Control

# A bare-bones title screen for testing: lists every map scene in MAPS_DIR
# and loads the one picked with A. Up and down move the cursor.
#
# Lives in the game viewport, so sizes are in game pixels.

signal map_chosen(map_path: String)

const MAPS_DIR: String = "res://data/maps"
const FONT: Font = preload("res://data/fonts/Silver.ttf")
const FONT_SIZE: int = 19
const LINE_HEIGHT: int = 16
const MARGIN: int = 8
# Rows of map names that fit under the heading.
const VISIBLE_ROWS: int = 7
const CURSOR: String = "▶"
const CURSOR_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Menu_Cursor.wav")
const SELECT_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Menu_Select.wav")

var maps: Array[String] = []
var choice: int = 0
# Index of the first map shown, for lists longer than VISIBLE_ROWS.
var _scroll: int = 0


func _init(selected_map: String = "") -> void:
  maps = find_maps()
  choice = maxi(maps.find(selected_map), 0)


func _ready() -> void:
  size = get_viewport_rect().size


# Every scene in MAPS_DIR, sorted by name.
static func find_maps() -> Array[String]:
  var found: Array[String] = []
  for file: String in DirAccess.get_files_at(MAPS_DIR):
    # Exported builds list scenes as .tscn.remap.
    file = file.trim_suffix(".remap")
    if file.get_extension() == "tscn":
      found.append(MAPS_DIR.path_join(file))
  found.sort()
  return found


func _process(_delta: float) -> void:
  if maps.is_empty():
    return
  if Input.is_action_just_pressed("a"):
    Sound.play(SELECT_SFX)
    set_process(false)
    map_chosen.emit(maps[choice])
    return
  var step: int = 0
  if Input.is_action_just_pressed("up"):
    step = -1
  elif Input.is_action_just_pressed("down"):
    step = 1
  if step != 0:
    choice = posmod(choice + step, maps.size())
    Sound.play(CURSOR_SFX)
    queue_redraw()


func _draw() -> void:
  draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
  var ascent: float = FONT.get_ascent(FONT_SIZE)
  var y: float = MARGIN + ascent
  draw_string(FONT, Vector2(MARGIN, y), "Choose a map", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
  y += LINE_HEIGHT * 1.5

  if maps.is_empty():
    draw_string(FONT, Vector2(MARGIN, y), "No maps in " + MAPS_DIR, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
    return

  _scroll = clampi(_scroll, choice - VISIBLE_ROWS + 1, choice)
  var cursor_width: float = FONT.get_string_size(CURSOR, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
  for i: int in range(_scroll, mini(_scroll + VISIBLE_ROWS, maps.size())):
    if i == choice:
      draw_string(FONT, Vector2(MARGIN, y), CURSOR, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
    var label: String = maps[i].get_file().get_basename()
    draw_string(FONT, Vector2(MARGIN + cursor_width + 4, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)
    y += LINE_HEIGHT
