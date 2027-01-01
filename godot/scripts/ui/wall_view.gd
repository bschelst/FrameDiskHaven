# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name WallView
extends Control
## The big wall: rankings, types, search, bookmarks and settings.

signal go_to(id: int)
signal pointed(id: int)
signal lit(ids: PackedInt64Array)
signal rescan
signal save_here
signal cancel_scan
signal settings_changed

enum Tab { FOLDERS, FILES, OLD, RECENT, TYPES, SEARCH, PLACES, SETTINGS }

const TITLES := {
	Tab.FOLDERS: "Biggest folders",
	Tab.FILES: "Biggest files",
	Tab.OLD: "Big and untouched for a year",
	Tab.RECENT: "Changed this week",
	Tab.TYPES: "Space per type",
	Tab.SEARCH: "Search",
	Tab.PLACES: "Bookmarks",
	Tab.SETTINGS: "Settings",
}
const NAMES := ["Folders", "Files", "Old", "Changed", "Types", "Search", "Bookmarks", "Settings"]
const KEYS := ["1234567890", "qwertyuiop", "asdfghjkl-", "zxcvbnm._"]
const ROWS := 20

var haven: Node
var settings: Settings
var tab := Tab.FOLDERS
var whole_disk := false
var focus := 0
var query := ""
var open := true
## On a screen and not in a headset, then there is one more choice.
var flat := false

var _title: Label
var _under: Label
var _status: Label
var _scope: Button
var _tabs: Array[Button] = []
var _list := RowList.new()
var _keys := VBoxContainer.new()
var _query_label: Label
var _options := VBoxContainer.new()
var _up: Button
var _down: Button
var _save: Button
var _keep_place := false
var _stale := false


func _ready() -> void:
	var sheet := UiKit.sheet(34)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(sheet)
	add_child(UiKit.handle())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	sheet.add_child(body)
	body.add_child(_make_header())
	body.add_child(_make_tabs())
	_query_label = UiKit.text("", 38, Palette.BRAND, true)
	_query_label.custom_minimum_size.y = 48.0
	body.add_child(_query_label)
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.picked.connect(func(id: int) -> void: go_to.emit(id))
	_list.pointed.connect(func(id: int) -> void: pointed.emit(id))
	body.add_child(_list)
	_make_keys()
	body.add_child(_keys)
	_options.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_options.add_theme_constant_override("separation", 10)
	body.add_child(_options)
	body.add_child(_make_footer())
	haven.ranking_ready.connect(_on_ranking)
	haven.classes_ready.connect(_on_classes)
	haven.search_ready.connect(_on_search)
	open_tab(Tab.FOLDERS)


func _make_header() -> Control:
	var row := HBoxContainer.new()
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", -8)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title = UiKit.text("", 54, Palette.TEXT, true)
	_under = UiKit.text("", 27, Palette.DIM)
	names.add_child(_title)
	names.add_child(_under)
	row.add_child(names)
	_scope = UiKit.button("", 26, _switch_scope)
	_scope.custom_minimum_size.x = 270.0
	_scope.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_scope)
	row.add_theme_constant_override("separation", 18)
	row.add_child(UiKit.sizer())
	return row


func _make_tabs() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for n in NAMES.size():
		var made := UiKit.button(NAMES[n], 24, open_tab.bind(n))
		made.toggle_mode = true
		made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tabs.append(made)
		row.add_child(made)
	return row


func _make_footer() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_status = UiKit.text("", 26, Palette.DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	_save = UiKit.button("Save this folder", 24, func() -> void: save_here.emit())
	row.add_child(_save)
	_up = UiKit.button("Previous", 24, _scroll.bind(-1))
	_down = UiKit.button("Next", 24, _scroll.bind(1))
	for made: Button in [_up, _down]:
		made.custom_minimum_size.x = 130.0
		row.add_child(made)
	return row


func _make_keys() -> void:
	_keys.add_theme_constant_override("separation", 6)
	for line: String in KEYS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		for letter in line:
			_add_key(row, letter, type_letter.bind(letter))
		_keys.add_child(row)
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 6)
	_add_key(last, "Clear", clear_query)
	_add_key(last, "Space", type_letter.bind(" "))
	_add_key(last, "Delete", delete_letter)
	_keys.add_child(last)


func _add_key(row: HBoxContainer, title: String, action: Callable) -> void:
	var key := UiKit.button(title, 27, action)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)


func open_tab(which: int) -> void:
	tab = which as Tab
	for n in _tabs.size():
		_tabs[n].set_pressed_no_signal(n == which)
	_title.text = TITLES[tab]
	_keys.visible = tab == Tab.SEARCH
	_query_label.visible = tab == Tab.SEARCH
	_options.visible = tab == Tab.SETTINGS
	_list.visible = tab != Tab.SETTINGS
	_scope.visible = tab < Tab.PLACES
	_save.visible = tab == Tab.PLACES
	lit.emit(PackedInt64Array())
	_list.show_rows([], "")
	if tab == Tab.SETTINGS:
		_fill_options()
	refresh()


## Asks for the rows again, for example after a new scan.
func refresh() -> void:
	# nobody looks at it, so do the work when it opens
	_stale = not open
	if _stale:
		return
	_scope.text = "Scope:  whole scan" if whole_disk else "Scope:  this folder"
	var scope := 0 if whole_disk else focus
	var info: Dictionary = haven.info(scope)
	_under.text = "%s    %s" % [info.get("size_text", ""), info.get("path", "Nothing scanned yet")]
	match tab:
		Tab.FOLDERS, Tab.FILES, Tab.OLD, Tab.RECENT:
			haven.ask_ranking(tab, scope, ROWS)
		Tab.TYPES:
			haven.ask_classes(scope)
		Tab.SEARCH:
			_query_label.text = query + "_"
			haven.ask_search(scope, query)
		Tab.PLACES:
			_show_bookmarks()
		Tab.SETTINGS:
			_under.text = "Saved when you press them"
	_update_scroll()


func set_focus_folder(id: int, keep_place: bool) -> void:
	focus = id
	_keep_place = keep_place
	refresh()


## Call this when a new tree comes in, before anything else.
func forget_ids() -> void:
	_list.disarm()


func set_open(now: bool) -> void:
	open = now
	if open and _stale:
		refresh()


func set_status(text: String) -> void:
	_status.text = text


func type_letter(letter: String) -> void:
	if query.length() < 60:
		query += letter
		refresh()


func delete_letter() -> void:
	query = query.left(-1)
	refresh()


func clear_query() -> void:
	query = ""
	refresh()


func _switch_scope() -> void:
	whole_disk = not whole_disk
	refresh()


func _scroll(step: int) -> void:
	_list.scroll(step * maxi(1, _list.fits() - 1))
	_update_scroll()


func scroll_rows(step: int) -> void:
	_list.scroll(step)
	_update_scroll()


func _update_scroll() -> void:
	_up.visible = _list.visible and _list.rows.size() > 0
	_down.visible = _up.visible
	_up.disabled = not _list.can_scroll(-1)
	_down.disabled = not _list.can_scroll(1)


func _on_ranking(kind: int, ids: PackedInt64Array) -> void:
	if kind != tab:
		return
	var nothing := "Nothing here." if haven.has_tree() else "Still reading the disk."
	_show_ids(ids, nothing)


func _on_search(ids: PackedInt64Array) -> void:
	if tab == Tab.SEARCH:
		var nothing := "Point at the keys, or type on a keyboard."
		if query != "":
			nothing = "No file or folder has a name like this." if whole_disk or focus == 0 else "Not in this folder. Try Scope: whole scan."
		_show_ids(ids, nothing)


func _show_ids(ids: PackedInt64Array, nothing: String) -> void:
	var list: Array[Dictionary] = []
	var most := 1.0
	for id in ids:
		most = maxf(most, float(haven.info(id).get("size", 0)))
	for id in ids:
		var info: Dictionary = haven.info(id)
		if info.is_empty():
			continue
		list.append({
			"id": id,
			"name": info.name,
			"place": haven.date_text(info.mtime) if tab == Tab.RECENT else info.path,
			"value": info.size_text,
			"share": float(info.size) / most,
			"colour": Palette.BRAND if info.is_dir else Palette.class_colour(info["class"]),
		})
	_list.show_rows(list, nothing, _keep_place)
	_keep_place = false
	_update_scroll()
	lit.emit(ids)


func _on_classes(sizes: PackedInt64Array, files: PackedInt64Array) -> void:
	if tab != Tab.TYPES:
		return
	var total := 1.0
	for bytes in sizes:
		total += bytes
	var list: Array[Dictionary] = []
	for n in sizes.size():
		list.append({
			"id": -1,
			"name": haven.class_label(n),
			"place": "%s files,  %.1f%%" % [UiKit.number(files[n]), 100.0 * sizes[n] / total],
			"value": haven.size_text(sizes[n]),
			"bytes": sizes[n],
			"share": sizes[n] / total,
			"colour": Palette.class_colour(n),
		})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.bytes > b.bytes)
	_list.show_rows(list, "")
	_update_scroll()


func _show_bookmarks() -> void:
	_under.text = "Folders you want to find again"
	var ids := PackedInt64Array()
	for path in settings.bookmarks:
		var id: int = haven.find(path)
		if id >= 0:
			ids.append(id)
	_show_ids(ids, "No bookmarks in this scan yet.")


## A choice changed somewhere else.
func refresh_options() -> void:
	if tab == Tab.SETTINGS:
		_fill_options.call_deferred()


func _fill_options() -> void:
	for old in _options.get_children():
		_options.remove_child(old)
		old.queue_free()
	_options.add_child(UiKit.text("Scan this place", 27, Palette.BRAND, true))
	var places := HFlowContainer.new()
	places.add_theme_constant_override("h_separation", 8)
	places.add_theme_constant_override("v_separation", 8)
	for place in Places.find(settings.root_path):
		var made := UiKit.button(Places.title(place), 24, _choose_root.bind(place))
		made.toggle_mode = true
		made.set_pressed_no_signal(place == settings.root_path)
		places.add_child(made)
	_options.add_child(places)
	var note := Places.visible_text(settings.root_path)
	if not settings.cross_mounts:
		note += "   (other disks inside it are skipped)"
	_options.add_child(UiKit.text(note, 24, Palette.DIM))
	_options.add_child(UiKit.text("Choices", 27, Palette.BRAND, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_add_choice(grid, "Battery saver", "battery_saver")
	_add_choice(grid, "Fly into folders", "smooth_flight")
	_add_choice(grid, "Dark edges while moving", "vignette")
	_add_choice(grid, "Sound", "sound")
	_add_choice(grid, "Moving background", "moving_lights")
	_add_choice(grid, "Lightning", "lightning")
	_add_choice(grid, "Weather shows a full disk", "weather")
	_add_choice(grid, "Pictures around you", "gallery")
	_add_choice(grid, "Dark skin on hands", "dark_hands")
	_add_choice(grid, "Controller vibration", "vibration")
	_add_choice(grid, "Enter other disks", "cross_mounts")
	if flat:
		grid.add_child(_sharpness_button())
	_options.add_child(grid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(UiKit.button("Scan again", 27, func() -> void: rescan.emit()))
	row.add_child(UiKit.button("Stop the scan", 27, func() -> void: cancel_scan.emit()))
	_options.add_child(row)


## Every press takes the next one.
func _sharpness_button() -> Button:
	var all := Settings.SHARPNESS
	var made := UiKit.button("Sharpness:  %s" % ("4K" if settings.sharpness == 2160 else "%dp" % settings.sharpness), 26, func() -> void:
		settings.sharpness = all[(all.find(settings.sharpness) + 1) % all.size()]
		settings.save_file()
		settings_changed.emit()
		_fill_options.call_deferred())
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return made


func _add_choice(grid: GridContainer, title: String, field: String) -> void:
	var on: bool = settings.get(field)
	var made := UiKit.button("%s:  %s" % [title, "on" if on else "off"], 26, _flip.bind(field))
	made.toggle_mode = true
	made.set_pressed_no_signal(on)
	made.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(made)


func _flip(field: String) -> void:
	settings.set(field, not settings.get(field))
	settings.save_file()
	settings_changed.emit()
	_fill_options.call_deferred()
	if field == "cross_mounts":
		# this one changes what is counted
		rescan.emit()


func _choose_root(place: String) -> void:
	settings.root_path = place
	settings.save_file()
	_fill_options.call_deferred()
	rescan.emit()
