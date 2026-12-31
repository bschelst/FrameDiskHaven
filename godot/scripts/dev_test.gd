extends Node
## Uses the app like a person would, without a screen. Starts with --selftest=/folder/we/may/change.

var main: Node
var folder := ""
var _failed := 0


func _ready() -> void:
	_run()


func _check(what: String, good: bool) -> void:
	print("%s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed += 1


func _until(test: Callable, seconds: float = 6.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await get_tree().process_frame
	return false


func _name(id: int) -> String:
	return main.haven.info(id).get("name", "")


func _rows() -> Array[Dictionary]:
	return main.wall_view._list.rows


func _run() -> void:
	var haven: Node = main.haven
	_check("scan finishes", await _until(func() -> bool: return haven.has_tree() and not haven.is_scanning()))
	await _until(func() -> bool: return main.city.focus == 0)
	await _test_wall()
	await _test_walking()
	await _test_run_safety()
	await _test_pointer()
	await _test_live()
	_test_bad_input()
	_test_settings()
	print("SELFTEST %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
	get_tree().quit(1 if _failed else 0)


func _test_wall() -> void:
	var wall: WallView = main.wall_view
	wall.open_tab(WallView.Tab.FILES)
	_check("biggest file is on top", await _until(func() -> bool: return _rows().size() > 0 and _rows()[0].name == "film.mkv"))
	wall.open_tab(WallView.Tab.FOLDERS)
	_check("biggest folder is on top", await _until(func() -> bool: return _rows().size() > 0 and _rows()[0].name == "videos"))
	wall.open_tab(WallView.Tab.OLD)
	_check("old file is found", await _until(func() -> bool: return _rows().size() == 1 and _rows()[0].name == "old.iso"))
	wall.open_tab(WallView.Tab.RECENT)
	_check("new files are found", await _until(func() -> bool: return _rows().size() >= 3))
	wall.open_tab(WallView.Tab.TYPES)
	_check("types are sorted", await _until(func() -> bool: return _rows().size() == 9 and _rows()[0].name == "Video"))
	wall.open_tab(WallView.Tab.SEARCH)
	for letter in "nots":
		wall.type_letter(letter)
	_check("search forgives a missing letter", await _until(func() -> bool: return _rows().size() > 0 and _rows()[0].name == "notes.txt"))
	wall.open_tab(WallView.Tab.SETTINGS)
	_check("settings has buttons", wall._options.get_child_count() > 3)
	var before: bool = main.settings.sound
	wall._flip("sound")
	_check("a choice changes", main.settings.sound != before and main.sounds.enabled != before)
	wall._flip("sound")
	await get_tree().process_frame


func _test_walking() -> void:
	var haven: Node = main.haven
	var home: String = haven.info(0).path
	main._go_to(haven.find((home + "/docs/notes.txt").to_utf8_buffer()))
	_check("a file opens its folder", _name(main.city.focus) == "docs")
	_check("info shows the file", main.info_view.id >= 0 and main.info_view._name.text == "notes.txt")
	var details := func(label: String) -> String:
		var cells: Array[Node] = main.info_view._rows.get_children()
		for n in range(0, cells.size(), 2):
			if (cells[n] as Label).text == label:
				return (cells[n + 1] as Label).text
		return ""
	_check("details with owner", await _until(func() -> bool: return details.call("Owner") != "" and details.call("Type") == "Plain text"))
	_check("no run button for text", main.info_view._view.visible and not main.info_view._run.visible)
	main._view_file(main.info_view.path)
	_check("viewer shows the text", await _until(func() -> bool: return main.viewer_view._text.text.begins_with("hello")))
	main.viewer.set_open(false)
	_check("text preview", await _until(func() -> bool: return main.info_view._text.text.begins_with("hello")))
	main._go_to(haven.find((home + "/pics/dot.png").to_utf8_buffer()))
	_check("picture preview", await _until(func() -> bool: return main.info_view._picture.visible))
	main._go_to(haven.find((home + "/docs/start.sh").to_utf8_buffer()))
	_check("run button for a program", await _until(func() -> bool: return main.info_view._run.visible))
	main.info_view._run.pressed.emit()
	_check("asks before it runs", main.info_view._ask.visible and not FileAccess.file_exists(home + "/docs/ran"))
	_check("the whole name is in the question", main.info_view._ask_name.text == "start.sh")
	_check("yes waits a moment", main.info_view._yes.disabled)
	_check("and then works", await _until(func() -> bool: return not main.info_view._yes.disabled))
	main.info_view._yes.pressed.emit()
	_check("runs after yes", await _until(func() -> bool: return FileAccess.file_exists(home + "/docs/ran")))
	main._go_to(haven.find((home + "/videos/film.mkv").to_utf8_buffer()))
	main._view_file(main.info_view.path)
	_check("bytes for other files", await _until(func() -> bool: return main.viewer_view._text.text.begins_with("00000000")))
	main.viewer_view.turn_page(true)
	_check("next page", await _until(func() -> bool: return main.viewer_view._text.text.begins_with("00000400")))
	main.viewer.set_open(false)
	main._go_back()
	_check("back", _name(main.city.focus) == "docs")
	main._toggle_bookmark()
	main.wall_view.open_tab(WallView.Tab.PLACES)
	_check("bookmark is listed", _rows().size() == 1 and _rows()[0].name == "docs")
	main._toggle_bookmark()
	_check("bookmark is gone", _rows().is_empty())
	main._go_up()
	_check("up", main.city.focus == 0)
	main._go_up()
	_check("up from the top does nothing", main.city.focus == 0)


## Ways to start a file by accident.
func _test_run_safety() -> void:
	var haven: Node = main.haven
	var view: InfoView = main.info_view
	var card: Panel3D = main.info
	var home: String = haven.info(0).path
	var ran := home + "/docs/ran"
	DirAccess.remove_absolute(ran)
	main._go_to(haven.find((home + "/docs/start.sh").to_utf8_buffer()))
	await _until(func() -> bool: return view._run.visible)
	view._run.pressed.emit()
	await _until(func() -> bool: return not view._yes.disabled)
	await get_tree().process_frame
	var yes := view._yes.get_global_rect().get_center()
	card.point_at(yes)
	card.press(true)
	card.leave()
	_check("pulling away from yes is a no", not await _until(func() -> bool: return FileAccess.file_exists(ran), 0.7))
	var middle := card.global_position
	var front := card.global_basis.z.normalized()
	_check("a card works from the front only", not card.hit(middle + front, -front).is_empty() and card.hit(middle - front, front).is_empty())
	# a new scan while the viewer and the question are open
	main.viewer.set_open(true)
	view.id = 0
	var before: int = haven.node_count()
	var place := card.global_transform
	main._scan(false)
	await _until(func() -> bool: return haven.node_count() > 0 and not haven.is_scanning())
	await _until(func() -> bool: return view.id != 0, 2.0)
	_check("the card follows a new scan", before > 0 and haven.path_of(view.id) == view.path)
	_check("the question stays open", view._ask.visible and card.global_transform.is_equal_approx(place))
	view._ask_about(true)
	_check("the question names the file on the card", view._ask_name.text == "start.sh")
	card.point_at(Vector2.ZERO)
	view._show_question(false)
	main._close_info()
	main._go_up()
	await _until(func() -> bool: return main.city.focus == 0)


func _test_pointer() -> void:
	main._reset_view()
	main.haven.poll()
	await _until(func() -> bool: return main.city.scale.is_equal_approx(Vector3.ONE))
	var pictures: int = main.haven.find((main.haven.info(0).path + "/pics").to_utf8_buffer())
	var target: Vector3 = main.city.anchor_of(pictures)
	var eye := target + Vector3(0.0, 1.5, 0.05)
	var hit: Dictionary = main.city.pick(eye, target - eye)
	_check("pointing at a disc", not hit.is_empty())
	var file: int = main.haven.tower_ids(0)[0]
	var top: Vector3 = main.city.anchor_of(file)
	hit = main.city.pick(top + Vector3(0.0, 1.0, 0.0), Vector3.DOWN)
	_check("pointing at a tower", hit.get("id", -1) == file)
	var wall: Panel3D = main.wall
	wall.visible = true
	var from := wall.global_position + wall.global_basis.z * 1.0
	var on_panel := wall.hit(from, -wall.global_basis.z)
	_check("pointing at the wall", not on_panel.is_empty() and on_panel.pixel.distance_to(Vector2(wall.view.size) * 0.5) < 2.0)
	var tab: Button = main.wall_view._tabs[WallView.Tab.FILES]
	wall.point_at(tab.get_global_rect().get_center())
	wall.press(true)
	wall.press(false)
	_check("clicking a tab", main.wall_view.tab == WallView.Tab.FILES)


func _test_live() -> void:
	var file := FileAccess.open(folder.path_join("just_made.bin"), FileAccess.WRITE)
	file.store_buffer(PackedByteArray([1, 2, 3]))
	file.close()
	var path := folder.path_join("just_made.bin").to_utf8_buffer()
	_check("a new file appears by itself", await _until(func() -> bool: return main.haven.find(path) >= 0, 10.0))
	DirAccess.remove_absolute(folder.path_join("just_made.bin"))
	_check("and goes away again", await _until(func() -> bool: return main.haven.find(path) < 0, 20.0))
	var gone := folder.path_join("empty").to_utf8_buffer()
	_check("empty folder is there", main.haven.find(gone) >= 0)
	DirAccess.remove_absolute(folder.path_join("empty"))
	_check("a deleted folder goes away", await _until(func() -> bool: return main.haven.find(gone) < 0, 25.0))


func _test_bad_input() -> void:
	var haven: Node = main.haven
	for id: int in [-1, 999999, 9223372036854775807]:
		haven.build_folder(id, 1.0, 10)
		haven.ask_ranking(id, id, id)
		haven.ask_preview(id)
		haven.drop_folder(id)
		_check("strange id %d" % id, haven.info(id).is_empty() and haven.path_of(id).is_empty() and haven.parent_of(id) == -1 and haven.subfolders(id, id).is_empty())
	_check("strange radius", haven.build_folder(0, NAN, 10).is_empty() and haven.build_folder(0, -1.0, 10).is_empty())
	_check("strange scan", not haven.start_scan("relative/path", false, -5, -5, false))


func _test_settings() -> void:
	var file := FileAccess.open(Settings.FILE, FileAccess.WRITE)
	file.store_string("[bookmarks\npaths = [\"2f")
	file.close()
	Settings.new().load_file()
	_check("a broken settings file is kept", FileAccess.file_exists(Settings.FILE + ".bad") and not FileAccess.file_exists(Settings.FILE))
	var map := load("res://openxr_action_map.tres") as OpenXRActionMap
	var frame := map.find_interaction_profile("/interaction_profiles/valve/frame_controller_valve")
	_check("the Frame controllers are known", frame != null and frame.get_binding_count() > 20)
