class_name DialogBox
extends Control

# The text box, after Link's Awakening's: a black box across the screen
# showing two lines at a time, at the bottom, or at the top when the player
# is in the lower half so it doesn't cover them. Text types out, A shows the
# rest of the page at once, and a blinking arrow waits for A to go on.
#
# Cutscenes await say() and ask(); find it with
# get_tree().get_first_node_in_group("dialog_box"), or Cutscene.dialog.
#
# It lives in a CanvasLayer inside the game's viewport, so all sizes are in
# game pixels and the viewport handles the scaling up.

const FONT: Font = preload("res://data/fonts/Silver.ttf")
# Silver is drawn on a 19 px grid: one font pixel per game pixel.
const FONT_SIZE: int = 19
const LINE_HEIGHT: int = 16
const LINES_PER_PAGE: int = 2
# Gap between the box and the screen's edges.
const MARGIN: int = 4
# At the top, the box starts below the hearts.
const TOP_MARGIN: int = 16
const PADDING_X: int = 8
# Silver's line box has room above the capitals; this centers the text.
const PADDING_Y: int = 1
const BOX_HEIGHT: int = LINES_PER_PAGE * LINE_HEIGHT + 2 * 4
const TEXT_COLOR: Color = Color.WHITE
const BOX_COLOR: Color = Color.BLACK
const CHARS_PER_SECOND: float = 40.0
# The "more" arrow, rows of pixels from the top, and how fast it blinks.
const ARROW_ROWS: Array[int] = [7, 5, 3, 1]
const ARROW_BLINK_MS: int = 266
const CURSOR: String = "▶"
const OPTION_GAP: String = "    "
# Game pixels between the cursor and its option.
const CURSOR_GAP: int = 3
const CURSOR_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Menu_Cursor.wav")
const SELECT_SFX: AudioStreamWAV = preload("res://data/sfx/LA_Menu_Select.wav")

var _box: Rect2
var _show_arrow: bool = false
# Where to draw the choice cursor, as a text baseline in screen pixels, or
# null for none.
var _cursor_at: Variant = null

@onready var label: Label = $Text


func _ready() -> void:
  add_to_group("dialog_box")
  label.label_settings = LabelSettings.new()
  label.label_settings.font = FONT
  label.label_settings.font_color = TEXT_COLOR
  hide()


func _process(_delta: float) -> void:
  if _show_arrow:
    queue_redraw()


func _draw() -> void:
  # Square box with its corner pixels knocked out.
  draw_rect(_box.grow_individual(-1, 0, -1, 0), BOX_COLOR)
  draw_rect(_box.grow_individual(0, -1, 0, -1), BOX_COLOR)
  if _show_arrow and posmod(Time.get_ticks_msec(), 2 * ARROW_BLINK_MS) < ARROW_BLINK_MS:
    var tip: Vector2 = _box.end - Vector2(PADDING_X, 3)
    for row: int in ARROW_ROWS.size():
      var width: int = ARROW_ROWS[row]
      # Whole pixels: the odd widths center on a pixel, not between two.
      var top_left: Vector2 = tip + Vector2(-(width / 2) - 3, row - ARROW_ROWS.size())
      draw_rect(Rect2(top_left, Vector2(width, 1)), TEXT_COLOR)
  if _cursor_at != null:
    draw_string(
      FONT, _cursor_at as Vector2, CURSOR, HORIZONTAL_ALIGNMENT_LEFT, -1,
      FONT_SIZE, TEXT_COLOR,
    )


# Shows text, a page of two lines at a time, until the player has pressed A
# through all of it.
func say(text: String) -> void:
  _open()
  var pages: Array[PackedStringArray] = _paginate(_wrap(text))
  for page: PackedStringArray in pages:
    await _type_out(page)
    await _wait_for_a()
  _close()


# Shows text, then the options side by side on the line after it, picked
# with the arrows and A. Returns the index of the one picked.
func ask(text: String, options: Array[String]) -> int:
  _open()
  var pages: Array[PackedStringArray] = _paginate(_wrap(text))
  # The options go on the line under the question's last line. If the last
  # page is full, that line carries over to a page of its own.
  var last: PackedStringArray = pages.pop_back()
  if last.size() == LINES_PER_PAGE:
    pages.append(last)
    last = [last[-1]]
  for page: PackedStringArray in pages:
    await _type_out(page)
    await _wait_for_a()
  await _type_out(last)

  # Each option gets a gap in front of it, wide enough for the cursor, which
  # is drawn separately so the options never shift as it moves.
  var slot: String = " "
  while _text_px(slot) < _text_px(CURSOR) + CURSOR_GAP:
    slot += " "
  var line: String = ""
  var starts: Array[float] = []
  for option: String in options:
    if not line.is_empty():
      line += OPTION_GAP
    starts.append(_text_px(line + slot))
    line += slot + option
  var shown: PackedStringArray = last.duplicate()
  shown.append(line)
  label.text = "\n".join(shown)

  var baseline: float = roundf(
    FONT.get_ascent(FONT_SIZE) + last.size() * LINE_HEIGHT
  )
  var choice: int = 0
  while true:
    var x: float = starts[choice] - _text_px(CURSOR) - CURSOR_GAP
    _cursor_at = (label.position + Vector2(x, baseline)).round()
    queue_redraw()
    await get_tree().process_frame
    if Input.is_action_just_pressed("a"):
      Sound.play(SELECT_SFX)
      break
    var step: int = 0
    if Input.is_action_just_pressed("left") or Input.is_action_just_pressed("up"):
      step = -1
    elif Input.is_action_just_pressed("right") or Input.is_action_just_pressed("down"):
      step = 1
    if step != 0:
      choice = posmod(choice + step, options.size())
      Sound.play(CURSOR_SFX)
  _close()
  return choice


func _open() -> void:
  _layout(_player_in_lower_half())
  label.text = ""
  show()


func _close() -> void:
  _show_arrow = false
  _cursor_at = null
  hide()


# Places the box at the top or bottom of the screen.
func _layout(at_top: bool) -> void:
  var y: float = float(TOP_MARGIN) if at_top else size.y - MARGIN - BOX_HEIGHT
  _box = Rect2(
    Vector2(MARGIN, y),
    Vector2(size.x - 2 * MARGIN, BOX_HEIGHT),
  )
  label.label_settings.font_size = FONT_SIZE
  # Silver's own line height is 21 px; pull it in to LADX's 16.
  label.label_settings.line_spacing = LINE_HEIGHT - _font_line_height()
  label.position = _box.position + Vector2(PADDING_X, PADDING_Y + 4)
  label.size = Vector2(_text_width(), LINES_PER_PAGE * LINE_HEIGHT)
  queue_redraw()


func _type_out(page: PackedStringArray) -> void:
  _show_arrow = false
  queue_redraw()
  label.text = "\n".join(page)
  label.visible_characters = 0
  var total: int = label.get_total_character_count()
  var shown: float = 0.0
  while int(shown) < total:
    # Waiting first also skips the frame that opened us, so the A press
    # that started a conversation doesn't skip its first line.
    await get_tree().process_frame
    if Input.is_action_just_pressed("a"):
      break
    shown += CHARS_PER_SECOND * get_process_delta_time()
    label.visible_characters = int(shown)
  label.visible_characters = -1


func _wait_for_a() -> void:
  _show_arrow = true
  while true:
    await get_tree().process_frame
    if Input.is_action_just_pressed("a"):
      break
  _show_arrow = false
  queue_redraw()


# Breaks text into lines that fit the box, keeping words whole. Newlines in
# text start a new line.
func _wrap(text: String) -> PackedStringArray:
  var lines: PackedStringArray = []
  for paragraph: String in text.split("\n"):
    var line: String = ""
    for word: String in paragraph.split(" ", false):
      var candidate: String = word if line.is_empty() else line + " " + word
      if line.is_empty() or _fits(candidate):
        line = candidate
      else:
        lines.append(line)
        line = word
    lines.append(line)
  return lines


func _paginate(lines: PackedStringArray) -> Array[PackedStringArray]:
  var pages: Array[PackedStringArray] = []
  for i: int in range(0, lines.size(), LINES_PER_PAGE):
    pages.append(lines.slice(i, i + LINES_PER_PAGE))
  return pages


# Whether text fits on one line, measured in game pixels.
func _fits(text: String) -> bool:
  return _text_px(text) <= _text_width()


# Width of text in game pixels.
func _text_px(text: String) -> float:
  return FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x


# Room for text on a line, leaving space for the arrow.
func _text_width() -> float:
  return size.x - 2 * (MARGIN + PADDING_X) - 8


func _font_line_height() -> float:
  return FONT.get_height(FONT_SIZE)


func _player_in_lower_half() -> bool:
  var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
  if player == null:
    return false
  var y: float = player.get_global_transform_with_canvas().origin.y
  return y > player.get_viewport_rect().size.y / 2
