# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name WristView
extends Control
## Small panel on the left hand (or in the corner on the desktop).

signal go_up
signal go_back
signal go_start
signal toggle_wall
signal reset_view
signal bookmark

var _name: Label
var _size: Label
var _scan: Label
var _save: Button
var _start: Button


func _ready() -> void:
	var sheet := UiKit.sheet(24)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	sheet.add_child(body)
	_size = UiKit.text("", 54, Palette.TEXT, true)
	_name = UiKit.text("", 32, Palette.BRAND, true)
	_scan = UiKit.text("", 25, Palette.DIM)
	for label: Label in [_name, _size, _scan]:
		body.add_child(label)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	_save = UiKit.button("Bookmark", 26, func() -> void: bookmark.emit())
	_start = UiKit.button("Start folder", 26, func() -> void: go_start.emit())
	var buttons: Array[Button] = [
		_start,
		UiKit.button("Parent", 26, func() -> void: go_up.emit()),
		UiKit.button("Back", 26, func() -> void: go_back.emit()),
		UiKit.button("Wall", 26, func() -> void: toggle_wall.emit()),
		_save,
		UiKit.button("Reset view", 26, func() -> void: reset_view.emit()),
	]
	for made in buttons:
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		made.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(made)


func show_folder(info: Dictionary, saved: bool, at_start: bool) -> void:
	_name.text = info.get("name", "")
	_size.text = info.get("size_text", "")
	_start.disabled = at_start
	_save.text = "Bookmarked" if saved else "Bookmark"


func set_status(text: String) -> void:
	_scan.text = text
