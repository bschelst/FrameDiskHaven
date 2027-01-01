# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name PadHelp
extends CanvasLayer
## The small cross in the middle of the screen, and a list of what every button of the controller does.

const HINT_SECONDS := 8.0
const ARM := 15.0
const GAP := 5.0

var open := false

var _cross := Control.new()
var _hint: Label
var _sheet: PanelContainer
var _names: Array[Label] = []
var _hinted := false


func _ready() -> void:
	layer = 50
	visible = false
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	add_child(_cross)
	_hint = _line("Menu button: what all buttons do", 22, Palette.TEXT)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 8)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 24)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.visible = false
	add_child(_hint)
	_make_sheet()


## Our labels cut what does not fit, here the sheet has to grow instead.
func _line(text: String, size: int, color: Color, bold: bool = false) -> Label:
	var made := UiKit.text(text, size, color, bold)
	made.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	made.clip_text = false
	return made


func _make_sheet() -> void:
	_sheet = UiKit.sheet(36)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.visible = false
	add_child(_sheet)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	_sheet.add_child(body)
	body.add_child(_line("Controller", 40, Palette.TEXT, true))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for row in _rows(false):
		var button := _line(row[0], 22, Palette.BRAND, true)
		_names.append(button)
		grid.add_child(button)
		grid.add_child(_line(row[1], 22, Palette.TEXT))
	body.add_child(_line("Menu: close this list.  View: quit the app.", 20, Palette.DIM))
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sheet.grow_vertical = Control.GROW_DIRECTION_BOTH


## Two columns next to each other, so left and right take turns.
func _rows(sony: bool) -> Array[PackedStringArray]:
	return [
		PackedStringArray(["Left stick", "Move"]),
		PackedStringArray(["Cross" if sony else "A", "Choose, hold to drag a card"]),
		PackedStringArray(["Press left stick", "Faster"]),
		PackedStringArray(["Circle" if sony else "B", "Close card, or parent folder"]),
		PackedStringArray(["Right stick", "Turn and aim"]),
		PackedStringArray(["Square" if sony else "X", "Big wall on or off"]),
		PackedStringArray(["Press right stick, pad", "Same as %s" % ("Cross" if sony else "A")]),
		PackedStringArray(["Triangle" if sony else "Y", "Step inside or out, under water: trash"]),
		PackedStringArray(["R2, L2", "Zoom in, zoom out"]),
		PackedStringArray(["D-pad up", "Dive or come up"]),
		PackedStringArray(["R1, L1", "Up, down"]),
		PackedStringArray(["D-pad down", "Start folder"]),
		PackedStringArray(["R2, L2 on a panel", "Scroll, D-pad works too"]),
		PackedStringArray(["D-pad left", "Back"]),
		PackedStringArray(["View", "Reset the view"]),
		PackedStringArray(["D-pad right", "Pictures on or off"]),
	]


func show_for(pad: bool, controller: String) -> void:
	visible = pad
	if not pad:
		set_open(false)
		return
	var rows := _rows(_is_sony(controller))
	for n in _names.size():
		_names[n].text = rows[n][0]
	if not _hinted:
		_hinted = true
		_hint.visible = true
		get_tree().create_timer(HINT_SECONDS).timeout.connect(_hint.hide)


static func _is_sony(controller: String) -> bool:
	var small := controller.to_lower()
	return ["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5"].any(func(part: String) -> bool: return small.contains(part))


func set_open(now: bool) -> void:
	open = now
	_sheet.visible = now
	_cross.visible = not now
	if now:
		_hint.visible = false


func _draw_cross() -> void:
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_cross.draw_line(way * (GAP - 1.0), way * (ARM + 1.0), Color(0.0, 0.0, 0.0, 0.7), 6.0)
		_cross.draw_line(way * GAP, way * ARM, Palette.BRAND, 3.0)
