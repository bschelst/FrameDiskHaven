# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name UiKit
extends RefCounted
## Shared look of the panels: flat, thin lines, big letters.

const MEDIUM: Font = preload("res://fonts/SairaSemiCondensed-Medium.ttf")
const BOLD: Font = preload("res://fonts/SairaSemiCondensed-Bold.ttf")


static func flat(fill: Color, border: Color, width: int = 2, pad: float = 14.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.content_margin_left = pad
	box.content_margin_right = pad
	box.content_margin_top = pad * 0.5
	box.content_margin_bottom = pad * 0.5
	return box


static func sheet(pad: int) -> PanelContainer:
	var panel := PanelContainer.new()
	var box := flat(Palette.PANEL, Palette.LINE, 2, pad)
	box.border_width_top = 5
	box.border_color = Palette.BRAND
	box.border_width_left = 0
	box.border_width_right = 0
	box.border_width_bottom = 0
	box.content_margin_top = pad * 0.7
	box.content_margin_bottom = pad * 0.7
	panel.add_theme_stylebox_override("panel", box)
	return panel


## 670524 becomes 670 524.
static func number(value: int) -> String:
	var digits := str(value)
	var out := ""
	for n in digits.length():
		if n > 0 and (digits.length() - n) % 3 == 0:
			out += " "
		out += digits[n]
	return out


static func text(content: String, font_size: int, colour: Color, bold: bool = false) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_override("font", BOLD if bold else MEDIUM)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	return label


static func button(content: String, font_size: int, action: Callable) -> Button:
	var made := Button.new()
	made.text = content
	made.focus_mode = Control.FOCUS_NONE
	made.custom_minimum_size = Vector2(0.0, font_size * 2.1)
	made.add_theme_font_override("font", BOLD)
	made.add_theme_font_size_override("font_size", font_size)
	made.add_theme_color_override("font_color", Palette.TEXT)
	made.add_theme_color_override("font_hover_color", Palette.VOID)
	made.add_theme_color_override("font_pressed_color", Palette.VOID)
	made.add_theme_color_override("font_hover_pressed_color", Palette.VOID)
	made.add_theme_stylebox_override("normal", flat(Color(1, 1, 1, 0.03), Palette.LINE))
	made.add_theme_color_override("font_disabled_color", Color(Palette.DIM, 0.5))
	made.add_theme_stylebox_override("disabled", flat(Color(1, 1, 1, 0.0), Color(Palette.LINE, 0.5)))
	made.add_theme_stylebox_override("hover", flat(Palette.ACCENT, Palette.ACCENT))
	made.add_theme_stylebox_override("pressed", flat(Palette.BRAND, Palette.BRAND))
	made.add_theme_stylebox_override("hover_pressed", flat(Palette.ACCENT, Palette.ACCENT))
	if action.is_valid():
		made.pressed.connect(action)
	return made



## Scroll bars that you can also take with a laser or a cross.
static func thick_bars(scroll: ScrollContainer) -> void:
	scroll.get_v_scroll_bar().custom_minimum_size.x = 18.0
	scroll.get_h_scroll_bar().custom_minimum_size.y = 18.0


## Two buttons to make a panel smaller and bigger. The panel itself listens to them.
static func sizer() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Sizer"
	row.add_theme_constant_override("separation", 6)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for title: String in ["-", "+"]:
		var made := button(title, 28, Callable())
		made.name = "Smaller" if title == "-" else "Bigger"
		made.custom_minimum_size.x = 59.0
		row.add_child(made)
	return row


## The little bar in the upper edge that says: you can move this.
static func handle() -> ColorRect:
	var made := ColorRect.new()
	made.color = Palette.DIM
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.set_anchors_preset(Control.PRESET_CENTER_TOP)
	made.offset_left = -60.0
	made.offset_right = 60.0
	made.offset_top = 12.0
	made.offset_bottom = 18.0
	return made
