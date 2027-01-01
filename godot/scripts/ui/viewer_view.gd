# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name ViewerView
extends Control
## Shows what is in a file: text and bytes per page, pictures as a whole. Reads only.

signal closed
signal changed

const MONO: Font = preload("res://fonts/IBMPlexMono-Regular.ttf")
const STEP := 420

var haven: Node
var path := PackedByteArray()

var _title: Label
var _where: Label
var _scroll := ScrollContainer.new()
var _text := Label.new()
var _picture := TextureRect.new()
var _previous: Button
var _next_button: Button
var _starts: Array[int] = []
var _next := -1


func _ready() -> void:
	var sheet := UiKit.sheet(32)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	add_child(UiKit.handle())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	sheet.add_child(body)
	var top := HBoxContainer.new()
	_title = UiKit.text("", 42, Palette.TEXT, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var close := UiKit.button("Close", 28, func() -> void: closed.emit())
	close.name = "Close"
	close.custom_minimum_size.x = 150.0
	top.add_child(UiKit.sizer())
	top.add_child(close)
	body.add_child(top)
	_text.add_theme_font_override("font", MONO)
	_text.add_theme_font_size_override("font_size", 25)
	_text.add_theme_color_override("font_color", Palette.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_text)
	UiKit.thick_bars(_scroll)
	body.add_child(_scroll)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_picture)
	body.add_child(_make_footer())
	haven.view_ready.connect(_on_view)


func _make_footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_where = UiKit.text("", 24, Palette.DIM)
	_where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_where)
	_previous = UiKit.button("Previous page", 25, turn_page.bind(false))
	_next_button = UiKit.button("Next page", 25, turn_page.bind(true))
	for made: Button in [UiKit.button("Scroll up", 25, scroll.bind(-1)), UiKit.button("Scroll down", 25, scroll.bind(1)), _previous, _next_button]:
		made.custom_minimum_size.x = 100.0
		row.add_child(made)
	return row


func show_file(file: PackedByteArray, title: String) -> void:
	path = file
	Journal.note("view: %s" % Journal.name_of(path))
	_title.text = title
	_starts = [0]
	_next = -1
	_text.text = ""
	_where.text = "Reading"
	haven.ask_view(path, 0)


func turn_page(forward: bool) -> void:
	if forward and _next >= 0:
		_starts.append(_next)
	elif not forward and _starts.size() > 1:
		_starts.pop_back()
	else:
		return
	_next = -1
	haven.ask_view(path, _starts.back())


func scroll(step: int) -> void:
	_scroll.scroll_vertical += step * STEP
	changed.emit()


func _on_view(text: String, picture: Image, hex: bool, start: int, next: int, total: int, problem: String) -> void:
	_next = next
	_scroll.visible = picture == null
	_picture.visible = picture != null
	_picture.texture = ImageTexture.create_from_image(picture) if picture != null else null
	_text.text = text if problem == "" else problem
	_scroll.scroll_vertical = 0
	_previous.visible = picture == null
	_next_button.visible = picture == null
	_previous.disabled = _starts.size() < 2
	_next_button.disabled = next < 0
	if picture != null:
		_where.text = "%s" % haven.size_text(total)
	else:
		var end := next if next >= 0 else total
		_where.text = "%s  %s to %s of %s" % ["Bytes" if hex else "Text", haven.size_text(start), haven.size_text(end), haven.size_text(total)]
	changed.emit()
