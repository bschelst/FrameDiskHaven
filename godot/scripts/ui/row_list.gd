# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name RowList
extends Control
## Draws the ranking rows itself: number, name, place, size and a bar behind it.

signal picked(id: int)
signal pointed(id: int)

const ROW := 68.0

var rows: Array[Dictionary] = []
var empty_text := ""
var _top := 0
var _hover := -1
var _font: Font = preload("res://fonts/SairaSemiCondensed-Medium.ttf")
var _bold: Font = preload("res://fonts/SairaSemiCondensed-Bold.ttf")


func _ready() -> void:
	clip_contents = true
	mouse_exited.connect(_on_leave)


## The ids mean nothing any more. Keep the rows on screen, but don't let anybody click them.
func disarm() -> void:
	for row in rows:
		row.id = -1
	_set_hover(-1)


func show_rows(list: Array[Dictionary], nothing: String, keep_place: bool = false) -> void:
	rows = list
	empty_text = nothing
	_top = clampi(_top, 0, maxi(0, rows.size() - fits())) if keep_place else 0
	_hover = -1
	queue_redraw()


func fits() -> int:
	return maxi(1, int(size.y / ROW))


func can_scroll(step: int) -> bool:
	return _top > 0 if step < 0 else _top + fits() < rows.size()


func scroll(step: int) -> void:
	_top = clampi(_top + step, 0, maxi(0, rows.size() - fits()))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(_top + int((event as InputEventMouseMotion).position.y / ROW))
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_WHEEL_UP:
				scroll(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				scroll(1)
			MOUSE_BUTTON_LEFT:
				_set_hover(_top + int((event as InputEventMouseButton).position.y / ROW))
				if _hover >= 0:
					picked.emit(rows[_hover].id)


func _set_hover(row: int) -> void:
	if row < 0 or row >= rows.size() or rows[row].id < 0:
		row = -1
	if row == _hover:
		return
	_hover = row
	pointed.emit(rows[row].id if row >= 0 else -1)
	queue_redraw()


func _on_leave() -> void:
	_set_hover(-1)


func _draw() -> void:
	if rows.is_empty():
		draw_string(_font, Vector2(4.0, 48.0), empty_text, HORIZONTAL_ALIGNMENT_LEFT, size.x, 30, Palette.DIM)
		return
	for n in mini(fits(), rows.size() - _top):
		_draw_row(rows[_top + n], _top + n, n * ROW)


func _draw_row(row: Dictionary, number: int, y: float) -> void:
	var hot := number == _hover
	var colour: Color = row.colour
	var wide := size.x
	draw_rect(Rect2(0.0, y + ROW - 5.0, wide, 3.0), Palette.LINE)
	draw_rect(Rect2(0.0, y + ROW - 5.0, maxf(3.0, wide * float(row.share)), 3.0), Palette.ACCENT if hot else colour)
	if hot:
		draw_rect(Rect2(0.0, y, wide, ROW - 5.0), Color(Palette.ACCENT, 0.12))
	draw_string(_bold, Vector2(6.0, y + 42.0), "%02d" % (number + 1), HORIZONTAL_ALIGNMENT_LEFT, 50.0, 30, Palette.TEXT if hot else Palette.DIM)
	draw_rect(Rect2(50.0, y + 17.0, 10.0, 30.0), colour)
	var value: String = row.value
	var value_wide := _bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 32).x
	draw_string(_bold, Vector2(wide - value_wide - 6.0, y + 42.0), value, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 32, Palette.TEXT)
	var room := wide - value_wide - 102.0
	draw_string(_bold, Vector2(74.0, y + 29.0), _fit(row.name, room, 28), HORIZONTAL_ALIGNMENT_LEFT, room, 28, Palette.TEXT)
	draw_string(_font, Vector2(74.0, y + 55.0), _fit(row.place, room, 24), HORIZONTAL_ALIGNMENT_LEFT, room, 24, Palette.DIM)


## Cuts the front away, because the end of a path says the most.
func _fit(text: String, room: float, font_size: int) -> String:
	if _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x <= room * 0.94:
		return text
	var cut := text
	while cut.length() > 4 and _font.get_string_size("…" + cut, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > room * 0.94:
		cut = cut.substr(maxi(1, cut.length() / 12))
	return "…" + cut
