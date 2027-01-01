# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name InfoView
extends Control
## Card next to the thing you selected: all details, and buttons to look at it or to start it.

signal view_file(path: PackedByteArray)
signal enter_folder(id: int)
signal go_there(id: int)
signal changed
## So high, in pixels, the card has to be to show everything.
signal fits(height: int)
signal closed
## The answer on "to the trash?" when it is no, or when it is not possible.
signal trash_refused

const MAX_ROWS := 17
## Longer lines of a text make no sense on a card, "View" shows all.
const LONGEST_LINE := 160

enum Ask { NOTHING, OPEN, RUN, TRASH }

var haven: Node
var id := -1
var path := PackedByteArray()

var _name: Label
var _size: Label
var _note: Label
var _picture := TextureRect.new()
var _text: Label
var _rows := GridContainer.new()
var _sheet: PanelContainer
var _scroll := ScrollContainer.new()
var _inside := VBoxContainer.new()
var _buttons := HBoxContainer.new()
var _view: Button
var _open: Button
var _run: Button
var _enter: Button
var _there: Button
## True under water, where you see the file but not its folder.
var far_from_home := false
var _ask := VBoxContainer.new()
var _ask_text: Label
var _ask_name: Label
var _yes: Button
var _wait := Timer.new()
var _open_asks := false
var _asking := Ask.NOTHING
var _trash: Button
var _back: Button
var _may_go := false
## The file is in the trash, and the card only stays to get it back.
var in_trash := false
## Where it is in the trash, when you opened this card there.
var _kept := PackedByteArray()
var _previewed := false
var _remark := ""
var _mark := ColorRect.new()


func _ready() -> void:
	var sheet := UiKit.sheet(30)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	_sheet = sheet
	add_child(UiKit.handle())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	sheet.add_child(body)
	_name = UiKit.text("", 40, Palette.TEXT, true)
	_size = UiKit.text("", 72, Palette.TEXT, true)
	_note = UiKit.text("", 25, Palette.WARN)
	_note.clip_text = false
	_note.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	var close := UiKit.button("Close", 28, func() -> void: closed.emit())
	close.name = "Close"
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(UiKit.sizer())
	head.add_child(close)
	body.add_child(head)
	var big := HBoxContainer.new()
	big.add_theme_constant_override("separation", 18)
	_mark.custom_minimum_size = Vector2(16.0, 56.0)
	_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_size.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	big.add_child(_mark)
	big.add_child(_size)
	body.add_child(big)
	body.add_child(_note)
	_size.add_theme_constant_override("line_spacing", -10)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.custom_minimum_size.y = 200.0
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	UiKit.thick_bars(_scroll)
	_inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inside.add_theme_constant_override("separation", 8)
	_scroll.add_child(_inside)
	body.add_child(_scroll)
	_inside.add_child(_picture)
	_rows.columns = 2
	_rows.add_theme_constant_override("h_separation", 18)
	_rows.add_theme_constant_override("v_separation", 3)
	_inside.add_child(_rows)
	_text = UiKit.text("", 25, Palette.DIM)
	_text.max_lines_visible = 6
	_text.clip_text = false
	_text.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_inside.add_child(_text)
	body.add_child(_buttons)
	_trash = UiKit.button("Move to trash", 26, ask_trash)
	_back = UiKit.button("Put it back", 30, _put_back)
	for made: Button in [_trash, _back]:
		made.size_flags_horizontal = Control.SIZE_SHRINK_END
		made.visible = false
		body.add_child(made)
	_make_buttons()
	_make_question(body)
	sheet.minimum_size_changed.connect(_measure)
	_inside.minimum_size_changed.connect(_measure)
	haven.preview_ready.connect(_on_preview)
	haven.details_ready.connect(_on_details)
	haven.launch_failed.connect(_on_launch_failed)
	haven.trash_ready.connect(_on_trash_ready)
	haven.trashed.connect(_on_trashed)
	haven.returned.connect(_on_returned)


func _measure() -> void:
	var inside := _inside.get_combined_minimum_size()
	var high := _sheet.get_combined_minimum_size().y - _scroll.get_combined_minimum_size().y + inside.y
	if inside.x > _scroll.size.x:
		high += _scroll.get_h_scroll_bar().get_combined_minimum_size().y
	fits.emit(ceili(high) + 2)


func _make_buttons() -> void:
	_buttons.add_theme_constant_override("separation", 8)
	_enter = UiKit.button("Enter", 30, func() -> void: enter_folder.emit(id))
	_view = UiKit.button("View", 30, func() -> void: view_file.emit(path))
	_open = UiKit.button("Open with app", 30, _press_open)
	_run = UiKit.button("Run", 30, _ask_about.bind(Ask.RUN))
	_there = UiKit.button("To its folder", 30, func() -> void: go_there.emit(id))
	for made: Button in [_there, _enter, _view, _open, _run]:
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_buttons.add_child(made)


func _make_question(body: VBoxContainer) -> void:
	_ask.add_theme_constant_override("separation", 8)
	_ask_name = UiKit.text("", 28, Palette.TEXT, true)
	_ask_text = UiKit.text("", 25, Palette.WARN)
	for label: Label in [_ask_name, _ask_text]:
		label.clip_text = false
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_ask.add_child(label)
	_ask_name.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	# "Yes" works after a moment, so a double click is never a yes
	_wait.one_shot = true
	_wait.wait_time = 0.7
	_wait.timeout.connect(_allow_yes)
	add_child(_wait)
	_yes = UiKit.button("", 30, _on_yes)
	for made: Button in [_yes, UiKit.button("No", 30, stop_asking)]:
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(made)
	_ask.add_child(row)
	_ask.visible = false
	body.add_child(_ask)


func show_item(item: int) -> void:
	stop_asking()
	in_trash = false
	_kept = PackedByteArray()
	_back.visible = false
	id = item
	path = haven.path_of(item)
	var info: Dictionary = haven.info(item)
	if info.is_empty():
		return
	_name.text = info.name
	_size.text = info.size_text
	_mark.color = (Palette.BRAND if info.is_dir else Palette.class_colour(info["class"]))
	Journal.note("card of %s" % info.path)
	_remark = _notes(info)
	_say(_remark)
	_picture.visible = false
	_text.visible = false
	_trash.visible = _may_ask(info)
	_show_question(false)
	_scroll.scroll_vertical = 0
	_scroll.scroll_horizontal = 0
	_fill([], [])
	_enter.visible = info.is_dir
	_there.visible = far_from_home
	_open.visible = false
	_view.visible = false
	_run.visible = false
	_open_asks = false
	_previewed = false
	haven.ask_details(item)
	if not info.is_dir:
		haven.ask_preview(item)


## Something that is in the trash already. You can only look at it or put it back.
func show_kept(item: Dictionary) -> void:
	stop_asking()
	in_trash = true
	id = -1
	path = item.path
	_kept = item.file
	Journal.note("card of %s in the trash" % item.name)
	_name.text = item.name
	_size.text = item.size_text if item.complete else "at least " + item.size_text
	_mark.color = Palette.ACCENT
	_show_question(false)
	_only_back(not path.is_empty())
	var unknown := "Not known"
	_fill(["Type", "Was in", "Deleted"], ["Folder" if item.is_dir else "File", item.folder if item.folder != "" else unknown, item.deleted if item.deleted != "" else unknown])
	_say("In the trash" if _back.visible else "In the trash. Nobody wrote down where it was, so use your file manager to get it back.")


func _only_back(possible: bool) -> void:
	_picture.visible = false
	_text.visible = false
	for made: Button in [_enter, _view, _open, _run, _there, _trash]:
		made.visible = false
	_back.visible = possible


func _notes(info: Dictionary) -> String:
	if info.unreadable:
		return "We may not read this folder"
	if info.mount:
		return "Another disk starts here, not scanned"
	if info.incomplete:
		return "Not complete, not everything in it was read"
	if info.hard_link:
		return "Second name of a file that is counted already"
	return ""


func _say(text: String) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", Palette.TEXT if in_trash else Palette.WARN)
	_note.visible = text != ""


func _fill(labels: PackedStringArray, values: PackedStringArray) -> void:
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for n in mini(labels.size(), MAX_ROWS):
		var label := UiKit.text(labels[n], 27, Palette.DIM)
		label.custom_minimum_size.x = 195.0
		var value := UiKit.text(values[n], 27, Palette.TEXT)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.clip_text = false
		value.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		if labels[n] in ["Location", "Downloaded from", "Points to"]:
			value.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		_rows.add_child(label)
		_rows.add_child(value)


func _on_details(item: int, labels: PackedStringArray, values: PackedStringArray, can_view: bool, can_run: bool, open_asks: bool) -> void:
	if item != id:
		return
	var info: Dictionary = haven.info(item)
	if info.get("is_dir", false):
		labels.insert(1, "Contains")
		values.insert(1, "%s files,  %s things directly in it" % [UiKit.number(info.files), UiKit.number(info.children)])
	_fill(labels, values)
	_view.visible = can_view
	_run.visible = can_run
	_open.visible = not info.get("is_link", true)
	_open_asks = open_asks
	changed.emit()


func _on_preview(item: int, text: String, picture: Image, _problem: String) -> void:
	if item != id:
		return
	_previewed = true
	_picture.visible = picture != null
	_text.visible = text != ""
	if picture != null:
		_picture.texture = ImageTexture.create_from_image(picture)
	var lines := PackedStringArray()
	for line in text.left(1200).split("\n"):
		lines.append(line if line.length() <= LONGEST_LINE else line.left(LONGEST_LINE) + "...")
	_text.text = "\n".join(lines)
	changed.emit()


func _show_question(yes: bool) -> void:
	_ask.visible = yes
	_buttons.visible = not yes and not in_trash
	_trash.visible = not yes and not in_trash and _may_ask(haven.info(id))
	changed.emit()


func _may_ask(info: Dictionary) -> bool:
	return not info.is_empty() and not info.is_dir and not info.is_link


## The same as pressing No, for when the card goes away with a question on it.
func stop_asking() -> void:
	var was := _asking
	_asking = Ask.NOTHING
	if was == Ask.NOTHING:
		return
	_show_question(false)
	if was == Ask.TRASH:
		haven.forget_trash()
		trash_refused.emit()


func _press_open() -> void:
	if _open_asks:
		_ask_about(Ask.OPEN)
	else:
		_open_file(false)


## The whole name, so an ending like .sh cannot hide behind a row of spaces.
func _ask_about(what: Ask) -> void:
	_asking = what
	# the name that is on the card, that one belongs to `path`
	var shown := _name.text
	while shown.contains("   "):
		shown = shown.replace("   ", " ␣ ")
	_ask_name.text = shown
	_ask_text.text = "It can do everything that you can do. Only go on when you trust it."
	match what:
		Ask.OPEN:
			_ask_text.text = "Your system may start this file as a program. " + _ask_text.text
			_yes.text = "Yes, open it"
		Ask.RUN:
			_yes.text = "Yes, run it"
		Ask.TRASH:
			_ask_text.text = "Looking if this file can go"
			_yes.text = "Yes, to the trash"
	_yes.disabled = true
	_wait.start()
	_show_question(true)


func _allow_yes() -> void:
	# for the trash the disk has to answer first
	_yes.disabled = _asking == Ask.TRASH and not _may_go
	changed.emit()


func _on_yes() -> void:
	var what := _asking
	_asking = Ask.NOTHING
	_show_question(false)
	match what:
		Ask.RUN:
			_run_file()
		Ask.OPEN:
			_open_file(true)
		Ask.TRASH:
			# a second try while it is busy makes no sense
			_trash.visible = false
			if haven.trash_file(path):
				_say("Moving it to the trash")
			else:
				_say("Not moved, ask it again")
				trash_refused.emit()


## Only asks. Nothing happens to the file before the yes.
func ask_trash() -> void:
	if in_trash or not _may_ask(haven.info(id)):
		_say("Only normal files can go to the trash")
		changed.emit()
		trash_refused.emit()
		return
	if _asking == Ask.TRASH:
		# the button and then the throw: a new question, not a no
		haven.forget_trash()
		_asking = Ask.NOTHING
	stop_asking()
	_may_go = false
	Journal.note("asked if it can go to the trash: %s" % Journal.name_of(path))
	_ask_about(Ask.TRASH)
	haven.ask_trash(path)


func _on_trash_ready(which: PackedByteArray, careful: bool, problem: String) -> void:
	if _asking != Ask.TRASH or which != path:
		return
	if problem != "":
		stop_asking()
		_say(problem)
	else:
		_may_go = true
		_ask_text.text = "Move this one file (%s) to the trash? You can put it back." % _size.text
		if careful:
			_ask_text.text = "Careful, this is a program or a hidden file. Something can need it. " + _ask_text.text
		if _wait.is_stopped():
			_allow_yes()
	changed.emit()


func _on_trashed(which: PackedByteArray, problem: String) -> void:
	if which != path:
		return
	if problem != "":
		_show_question(false)
		_say(problem)
		changed.emit()
		return
	in_trash = true
	# the old number means nothing any more, and late answers for it may not come on this card
	id = -1
	_fill([], [])
	_only_back(true)
	_say("In the trash. After you close this card you find it in the trash of your file manager.")
	changed.emit()


func _put_back() -> void:
	_back.visible = false
	var asked: bool = haven.put_back(path) if _kept.is_empty() else haven.put_back_kept(_kept)
	_say("Putting it back" if asked else "Not possible any more, look in the trash of your file manager")
	changed.emit()


func _on_returned(which: PackedByteArray, problem: String) -> void:
	if which != path or not in_trash:
		return
	_back.visible = problem != ""
	_say("It is back where it was" if problem == "" else problem)
	changed.emit()


## The same file in a new tree: leave everything on the card where it is.
func renew(item: int) -> void:
	if in_trash:
		# it came back
		show_item(item)
		return
	id = item
	var info: Dictionary = haven.info(item)
	_size.text = info.get("size_text", "")
	haven.ask_details(item)
	# a message like "Started" stays
	if _note.text == _remark and not info.is_empty():
		_remark = _notes(info)
		_say(_remark)
	# the answer for the old tree does not come any more
	if not _previewed and not info.get("is_dir", true):
		haven.ask_preview(item)


func _open_file(confirmed: bool) -> void:
	var problem: String = haven.open_file(path, confirmed)
	Journal.note("open with app: %s%s" % [Journal.name_of(path), Journal._why(problem)])
	if problem != "":
		haven.ask_details(id)
	_say("Asked your system to open it" if problem == "" else problem)


## A message about this file from somewhere else in the app.
func tell(item: int, text: String) -> void:
	if item == id:
		_remark = text
		_say(text)
		changed.emit()


## Comes a moment later, the card can show something else by then.
func _on_launch_failed(which: PackedByteArray, problem: String) -> void:
	if which == path:
		_say(problem)
		changed.emit()


func _run_file() -> void:
	var problem: String = haven.run_file(path)
	Journal.note("run: %s%s" % [Journal.name_of(path), Journal._why(problem)])
	_say("Started" if problem == "" else problem)
