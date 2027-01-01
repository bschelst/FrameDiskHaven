# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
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
	_test_places()
	_test_start_folder()
	_test_background()
	_test_hands()
	_test_fish()
	await _test_lightning()
	_test_ship()
	TestCrew.run(main.harbour._pirates, _check)
	await _test_move_card()
	_test_card_in_sight()
	await _test_open_blocks()
	await _test_failed_start()
	await _test_change_place()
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
	var shakes: bool = main.settings.vibration
	wall._flip("vibration")
	_check("vibration can be off", main.settings.vibration != shakes)
	wall._flip("vibration")
	await get_tree().process_frame


func _test_walking() -> void:
	var haven: Node = main.haven
	var home: String = haven.info(0).path
	main._go_to(haven.find((home + "/docs/notes.txt").to_utf8_buffer()))
	_check("a file opens its folder", _name(main.city.focus) == "docs")
	_check("info shows the file", main.info_view.id >= 0 and main.info_view._name.text == "notes.txt")
	var item: int = main.info_view.id
	(main.info_view.find_child("Close", true, false) as Button).pressed.emit()
	_check("the close button closes the card", main._selected_path.is_empty())
	main._select(item)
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
	view._ask_about(InfoView.Ask.RUN)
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


func _test_places() -> void:
	var lines := PackedStringArray([
		"/dev/sda8 /home ext4 rw 0 0", "/dev/mmcblk0p1 /run/media/CARD ext4 rw 0 0", "/dev/sdb1 /run/media/me/My\\040Stick vfat rw 0 0",
		"systemd-1 /mnt/nas autofs rw 0 0", "nas:/x /mnt/nas nfs rw 0 0", "broken", "",
	])
	_check("cards and sticks are found", Places.from_mounts(lines) == PackedStringArray(["/run/media/CARD", "/run/media/me/My Stick", "/mnt/nas"]))
	_check("the real mounts can be read", Places.read_mounts().size() > 2)
	_check("a nasty disk name is cleaned", Places.title("/mnt/a\nb\u202Ec") == "a?b?c" and Places.title("/mnt/" + "x".repeat(300)).length() <= Places.MAX_TITLE)
	_check("places have a name", Places.title("/") == "Whole system" and Places.title(OS.get_environment("HOME")) == "Home" and Places.title("/run/media/me/My Stick") == "My Stick")
	_check("the list has home and the system", Places.find("/usr").has("/") and Places.find("/usr").has("/usr"))


func _test_start_folder() -> void:
	main._go_start()
	var inside: PackedInt64Array = main.haven.subfolders(0, 1)
	main._enter(inside[0])
	_check("start folder button works inside a folder", main.city.focus == inside[0] and not main.wrist_view._start.disabled)
	main.wrist_view.go_start.emit()
	_check("back at the start folder", main.city.focus == 0 and main.wrist_view._start.disabled)
	main._go_back()
	_check("back returns to where you were", main.city.focus == inside[0])
	main._go_start()


func _test_failed_start() -> void:
	var view: InfoView = main.info_view
	var bad := folder.path_join("docs/bad.sh")
	var file := FileAccess.open(bad, FileAccess.WRITE)
	file.store_string("#!/bin/sh\nexit 3\n")
	file.close()
	FileAccess.set_unix_permissions(bad, 0x1C0)
	view.path = bad.to_utf8_buffer()
	view._run_file()
	_check("a program that fails is told", await _until(func() -> bool: return view._note.text.contains("error 3")))
	DirAccess.remove_absolute(bad)


func _test_change_place() -> void:
	main.settings.root_path = folder
	main._rescan()
	main.settings.root_path = folder.path_join("videos")
	main._rescan()
	_check("another place during a scan starts by itself", await _until(func() -> bool:
		return not main.haven.is_scanning() and main.haven.path_of(0).get_string_from_utf8() == folder.path_join("videos")))


func _test_background() -> void:
	main.harbour.run(false, false, true)
	_check("moving lights can be off", not main.harbour._ships.visible and not main.harbour.is_processing())
	main._set_asleep(true, false)
	_check("the background stops when nobody looks", not main.harbour.is_processing())
	main._set_asleep(false, false)
	main._apply_settings()
	_check("moving lights are on again", main.harbour._ships.visible and main.harbour.is_processing())


func _test_fish() -> void:
	var fish: Fish = main.harbour._fish
	var clock := 0.0
	var most := 0.0
	var high := -INF
	var far := 0.0
	fish.jump()
	for n in 72 * 20:
		clock += 1.0 / 72.0
		var before := fish._school.map(func(one: Fish.Swimmer) -> Vector3: return one.node.position)
		fish.swim(1.0 / 72.0, clock, Vector3.UP)
		for k in before.size():
			var at: Vector3 = fish._school[k].node.position
			most = maxf(most, at.distance_to(before[k]))
			far = maxf(far, Vector2(at.x, at.z).length())
			high = maxf(high, at.y - fish.sea_level - Waves.height(at, clock))
	_check("fish swim without jerks", most > 0.005 and most < 0.12)
	_check("a fish comes out of the water", high > 0.5 and high < 3.0)
	_check("fish stay around you", far < 30.0)


func _test_lightning() -> void:
	var harbour: Harbour = main.harbour
	var storm: Lightning = harbour._lightning
	var heard: Array[Vector3] = []
	var listen := func(at: Vector3) -> void: heard.append(at)
	harbour.thunder.connect(listen)
	harbour.run(true, false, false)
	storm._wait = 1.0
	for n in 200:
		storm.advance(1.0)
	_check("no lightning when it is off", not storm.is_striking())
	harbour.run(true, false, true)
	storm.advance(0.1)
	_check("no flash at once when you turn it on", not storm.is_striking())
	storm._wait = -1000.0
	storm.advance(0.1)
	_check("lightning strikes when it is time", storm.is_striking() and heard.size() == 1)
	var mast: Vector3 = harbour._pirates.global_transform * PirateShip.FLAG_AT
	_check("it strikes the mast", heard.size() == 1 and heard[0].distance_to(mast) < 2.0)
	var flashes := 0
	var before := 0.0
	var most := 0.0
	for n in 72 * 4:
		storm.advance(1.0 / 72.0)
		if storm.flash > before + 0.1:
			flashes += 1
		before = storm.flash
		most = maxf(most, storm.flash)
	_check("it is bright, with at most two flashes", most > 0.8 and flashes == 2)
	_check("it is dark after it", _is_dark())
	_check("the next one takes a while", storm._wait > 60.0)
	var began := Time.get_ticks_usec()
	for n in 10:
		storm.calm()
	print("      a new bolt takes %.1f ms" % ((Time.get_ticks_usec() - began) / 10000.0))
	for why: Array in [["headset off", true, true, true], ["background off", false, false, true], ["lightning off", true, false, false]]:
		harbour.run(true, false, true)
		storm.strike()
		storm.advance(0.15)
		harbour._light_up()
		var lit: float = harbour._sea_look.get_shader_parameter("flash")
		harbour.run(why[1], why[2], why[3])
		_check("no flash stays on: %s" % why[0], lit > 0.3 and _is_dark())
	harbour.thunder.disconnect(listen)
	# the sound comes after the light, and must not come any more when you turned it off
	main._apply_settings()
	main.sounds.hush()
	main.sounds.thunder(mast)
	main.settings.lightning = false
	main._apply_settings()
	await get_tree().create_timer(Sounds.THUNDER_LATE + 0.2).timeout
	_check("no thunder when you turned it off", not main.sounds._far.playing)
	main.settings.lightning = true
	main._apply_settings()
	main.sounds.thunder(mast)
	_check("thunder comes after the light", await _until(func() -> bool: return main.sounds._far.playing, 2.0))
	main._set_asleep(true, false)
	_check("thunder stops when you take the headset off", not main.sounds._far.playing)
	main._set_asleep(false, false)


func _is_dark() -> bool:
	var harbour: Harbour = main.harbour
	harbour._light_up()
	var looks: Array[ShaderMaterial] = [harbour._sky_look, harbour._sea_look]
	looks.append_array(harbour._pirates._looks)
	for look in looks:
		var left: Variant = look.get_shader_parameter("flash")
		# never set is dark too
		if left != null and not is_zero_approx(left):
			return false
	var storm: Lightning = harbour._lightning
	return not (storm.is_striking() or storm._bolt.visible or storm._hit.visible or storm._sparks.visible)


func _test_open_blocks() -> void:
	var city: City = main.city
	var haven: Node = main.haven
	var home: String = haven.info(0).path
	main._close_info()
	main._enter(haven.find((home + "/pics").to_utf8_buffer()))
	_check("folder is there", await _until(func() -> bool: return not city.is_entering()))
	var id: int = haven.find((home + "/pics/dot.png").to_utf8_buffer())
	var top := city.anchor_of(id)
	var hit := city.touch(top, 0.014)
	_check("a finger feels the block", hit.get("id", -1) == id)
	_check("a finger in the air feels nothing", city.touch(top + Vector3.UP * 0.5, 0.014).is_empty())
	_check("the lid can be taken", is_zero_approx(city.take_lid(hit)))
	_check("the closed block is hidden", city._light_of(id) < 0.0)
	city.pull_lid(id, 0.5)
	_check("the lid follows the hand", is_equal_approx(city._open.amount, 0.5))
	city.leave_lid(id, false)
	_check("not far enough closes again", await _until(func() -> bool: return city._open == null))
	_check("the block is back", city._light_of(id) >= 0.0)

	var rig := XrRig.new()
	rig.world = main.world
	add_child(rig)
	rig.pointer.city = city
	rig.vibration = false
	var opened: Array[Dictionary] = []
	rig.opened.connect(func(one: Dictionary) -> void: opened.append(one))
	rig._touch[rig.left] = hit
	rig._on_button("grip_click", rig.left)
	_check("grip on a block does not grab the world", not rig._grab[&"left"] and rig._lid.hand == rig.left)
	rig._on_release("grip_click", rig.left)
	_check("taking a block opens it", opened.size() == 1 and opened[0].id == id)
	rig._on_button("grip_click", rig.left)
	rig._lid.way = 0.0
	rig.let_go()
	_check("going to sleep is not a press", opened.size() == 1 and rig._lid.is_empty())
	rig._touch[rig.left] = hit
	rig._on_button("grip_click", rig.left)
	city.forget_ids()
	city._drop_open()
	rig._on_release("grip_click", rig.left)
	_check("a block that is gone opens nothing", opened.size() == 1)
	rig._touch[rig.left] = {}
	rig._on_button("grip_click", rig.left)
	_check("grip in the air still grabs the world", rig._grab[&"left"])
	rig._touch[rig.left] = hit
	rig._on_button("trigger_click", rig.left)
	rig._on_release("grip_click", rig.left)
	_check("the world does not stick to the hand", not rig._grab[&"left"] and rig._lid.is_empty())
	rig._on_button("grip_click", rig.left)
	rig._on_button("trigger_click", rig.left)
	rig._on_release("trigger_click", rig.left)
	_check("the other button does not end it", not rig._lid.is_empty())
	rig._lid.way = -0.06
	rig._on_release("grip_click", rig.left)
	_check("a hand that sinks still opens it", opened.size() == 2)
	await _test_push(rig, id)
	TestSize.run(main, rig, _check)
	TestSize.journal(_check)
	TestSize.arrive(main, id, _check)
	rig.queue_free()

	main._select(id)
	_check("open block shows the picture", await _until(func() -> bool: return city._open != null and city._open.amount > 0.99 and city._open._content_look.get_shader_parameter("has_picture") == 1.0))
	var note: int = haven.find((home + "/docs/notes.txt").to_utf8_buffer())
	main._go_to(note)
	_check("an other block opens after it", await _until(func() -> bool: return city._open != null and city._open.id == note and city._open.amount > 0.99))
	main._close_info()
	_check("closing the card closes the block", await _until(func() -> bool: return city._open == null))
	_check("a wrong block does nothing", city.take_lid({ "id": 5, "folder": -9, "index": 99 }) < 0.0)


## A finger on a closed block opens it. The finger that just closed it does not.
func _test_press(rig: XrRig, id: int, put: Callable) -> void:
	var city: City = main.city
	var opened: Array[int] = []
	var listen := func(one: Dictionary) -> void: opened.append(one.id)
	rig.opened.connect(listen)
	var top := city.anchor_of(id)
	var feel := func(high: float) -> void:
		put.call(top + Vector3.UP * high)
		rig._update_touch(0.05, false)
	rig._shut_at = Time.get_ticks_msec()
	for high: float in [0.2, 0.015, 0.0, -0.01]:
		feel.call(high)
	_check("the finger that closed it does not open it", opened.is_empty())
	await get_tree().create_timer(XrRig.REST_MS / 1000.0 + 0.1).timeout
	for high: float in [-0.012, 0.2, 0.015, 0.012]:
		feel.call(high)
	_check("a finger that only touches opens nothing", opened.is_empty())
	feel.call(-0.005)
	_check("pushing a finger on a block opens it", opened.size() == 1 and opened[0] == id)
	main._select(id)
	for high: float in [-0.02, -0.03]:
		feel.call(high)
	_check("the push is over when it is open", rig._press.is_empty())
	_check("and it stays open", await _until(func() -> bool: return city.open_id() == id))
	# somebody presses Close while the finger still lies on the block
	main._close_info()
	await _until(func() -> bool: return city._open == null)
	for high: float in [-0.035, -0.05, -0.06]:
		feel.call(high)
	_check("closing with a finger on it does not open it again", opened.size() == 1)
	var beside := top + Vector3(city.haven.tower_width(city.touch(top, 0.014).folder, city.touch(top, 0.014).index) * 0.5, -0.02, 0.0)
	put.call(top + Vector3.UP * 0.3)
	rig._update_touch(0.05, false)
	for out: float in [0.016, 0.008, 0.001]:
		put.call(beside + Vector3.RIGHT * out)
		rig._update_touch(0.05, false)
	_check("a finger that stays outside opens nothing", opened.size() == 1)
	# grip on the card, and the hand gets lost
	main._select(id)
	await _until(func() -> bool: return city.open_id() == id)
	var card: Panel3D = main.info
	rig.pointer.panels = [card]
	put.call(card.global_position)
	rig._touch.clear()
	rig._on_button("grip_click", rig.left)
	_check("grip on the card takes the card, not the world", card.is_held_by(rig.left) and not rig._grab[&"left"])
	rig._on_release("grip_click", rig.left)
	_check("letting go of the grip puts it down", card._holder == null and rig._carry.is_empty())
	card.moved = false
	rig.opened.disconnect(listen)
	main._close_info()
	await _until(func() -> bool: return city._open == null)


## The hull must stay in the water it is in.
func _test_ship() -> void:
	var ship: PirateShip = main.harbour._pirates
	var old := ship.transform
	var most := 0.0
	var jerk := 0.0
	var tilt := 0.0
	var together := 0.0
	var before := Transform3D()
	for n in 72 * 30:
		var clock := 500.0 + n / 72.0
		ship.sail(clock, Vector3.UP)
		for along: float in [-PirateShip.HALF_LONG, 0.0, PirateShip.HALF_LONG]:
			var at := ship.transform * Vector3(along, PirateShip.DRAUGHT, 0.0)
			most = maxf(most, absf(at.y - ship.sea_level - Waves.height(at, clock)))
		# leans to the same side as the water, else she rolls the wrong way
		var port := ship.transform * Vector3(0.0, PirateShip.DRAUGHT, -PirateShip.HALF_WIDE)
		var starboard := ship.transform * Vector3(0.0, PirateShip.DRAUGHT, PirateShip.HALF_WIDE)
		together += (starboard.y - port.y) * (Waves.height(starboard, clock) - Waves.height(port, clock))
		if n > 0:
			jerk = maxf(jerk, before.origin.distance_to(ship.transform.origin))
		tilt = maxf(tilt, ship.transform.basis.y.angle_to(Vector3.UP))
		before = ship.transform
	print("      ship: %.2f m from the water at most, %.1f degrees" % [most, rad_to_deg(tilt)])
	_check("the ship follows the waves", most < 0.6)
	_check("the ship leans with the water", together > 0.0)
	_check("and does it calm", jerk < 0.02 and tilt > 0.02 and tilt < 0.25)
	ship.transform = old


func _test_move_card() -> void:
	var card: Panel3D = main.info
	var eye := get_viewport().get_camera_3d()
	main._select(main.haven.find(main.haven.info(0).path.to_utf8_buffer()))
	var stick := Node3D.new()
	add_child(stick)
	stick.global_transform = eye.global_transform
	_check("the upper edge takes the card", card.is_bar(Vector2(200, 30)) and not card.is_bar(Vector2(200, 300)))
	await get_tree().process_frame
	var close := card.content.find_child("Close", true, false) as Control
	_check("the close button still closes", close != null and not card.is_bar(close.get_global_rect().get_center()))
	_check("the card can be taken", card.take(stick) and not card.take(eye))
	var before := card.global_position
	stick.rotate_y(0.2)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the card goes with your hand", card.global_position.distance_to(before) > 0.1)
	_check("the card looks at you", card.global_basis.z.normalized().dot(card.global_position.direction_to(eye.global_position)) > 0.99)
	card.put_down(eye)
	_check("only the hand that holds it puts it down", card.is_held_by(stick))
	card.put_down(stick)
	var put := card.global_position
	main._place_info(Vector3(0.3, 1.0, -2.0))
	_check("it stays where you put it", card.global_position.is_equal_approx(put))
	main._reset_view()
	main._place_info(Vector3(0.3, 1.0, -2.0))
	_check("reset the view puts it back", not card.global_position.is_equal_approx(put))
	# with the line you point with, like the trigger and the mouse do it
	var line: Pointer = main._pointer
	line._panel = card
	line._pixel = Vector2(200, 30)
	line._held = card if card.take(line) else null
	_check("the line holds the card", line.is_holding())
	main._close_info()
	line.update()
	_check("a card that closes is not held any more", not line.is_holding() and card._holder == null)
	stick.queue_free()
	main._close_info()


## Towers between you and the card: another side, or else in front of them.
func _test_card_in_sight() -> void:
	var line: Pointer = main._pointer
	main.wall.visible = true
	main.info.visible = true
	main.info.look_at_from_position(main.wall.global_position - main.wall.global_basis.z * 0.3, main.wall.global_position + main.wall.global_basis.z * 2.0, Vector3.UP, true)
	line.look_at_from_position(main.wall.global_position + main.wall.global_basis.z * 2.0, main.wall.global_position)
	line.update()
	_check("a click is for the panel that you see on top", line.panel_ahead() == main.info)
	line.transform = Transform3D.IDENTITY
	main.info.visible = false
	var card: Panel3D = main.info
	var eye := get_viewport().get_camera_3d().global_position
	card.moved = false
	var anchor := eye + Vector3(0.0, -0.3, -2.0)
	CardPlace.put(card, anchor, func(_from: Vector3, _way: Vector3) -> Dictionary: return {})
	_check("with nothing in the way it is on the right", card.global_position.x > eye.x and is_equal_approx(card.scale.x, 1.0))
	var right := func(_from: Vector3, way: Vector3) -> Dictionary: return { "distance": 0.7 } if way.x > 0.15 else {}
	CardPlace.put(card, anchor, right)
	_check("a tower on the right: then on the left", card.global_position.x < eye.x and is_equal_approx(card.scale.x, 1.0))
	var around := func(_from: Vector3, _way: Vector3) -> Dictionary: return { "distance": 0.7 }
	CardPlace.put(card, anchor, around)
	_check("towers everywhere: then in front of them", card.global_position.distance_to(eye) < 0.7 and card.scale.x < 0.7 and card.scale.x >= CardPlace.SMALLEST)
	card.visible = true
	_check("in your hand it has its own size again", card.take(main) and is_equal_approx(card.scale.x, card.grow))
	card.put_down(main)
	card.visible = false
	card.moved = true
	card.kept = card.global_transform.translated(Vector3.FORWARD * 0.6)
	CardPlace.put(card, anchor, around)
	_check("a card that you moved does not hide either", card.global_position.distance_to(eye) < 0.7)
	card.moved = false
	card.scale = Vector3.ONE


## Fingers on the lid of an open block, with a made up controller.
func _test_push(rig: XrRig, id: int) -> void:
	var city: City = main.city
	rig.let_go()
	rig.forget()
	var shut: Array[bool] = []
	rig.closed_by_hand.connect(func() -> void: shut.append(true))
	var tracker := XRControllerTracker.new()
	tracker.name = &"left_hand"
	XRServer.add_tracker(tracker)
	# puts the fingertip somewhere in the world, and lets the rig look at it
	var put := func(place: Vector3) -> void:
		var model: HandModel = rig._hands[rig.left]
		var local := rig.left.get_parent_node_3d().global_transform.affine_inverse() * place
		tracker.set_pose(rig.left.pose, Transform3D(Basis.IDENTITY, local - model.fingertip), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		rig._update_push(false)
	var up := Vector3.UP
	var small: Transform3D = main.world.transform
	for size: float in [1.0, 5.0]:
		var how := "big: " if size > 1.0 else ""
		main.world.transform = small.scaled(Vector3.ONE * size)
		# the hand opens it itself, and then goes down along the block
		var hit := city.touch(city.anchor_of(id), 0.014)
		put.call(city.anchor_of(id))
		rig._touch[rig.left] = hit
		rig._on_button("grip_click", rig.left)
		rig._on_release("grip_click", rig.left)
		rig._touch.clear()
		main._select(id)
		_check(how + "it opens", await _until(func() -> bool: return city.open_id() == id))
		var wide: float = city._open._wide * main.world.global_basis.get_scale().x
		var tip: Vector3 = city._open._lid.global_transform * Vector3(0.0, 0.0, city._open._wide)
		var way := city._open.lid_way()
		var push := clampf(wide * 0.7, XrRig.PUSH, XrRig.PUSH_MOST)
		_check(how + "the made up hand is there", rig.left.get_is_active())
		put.call(tip)
		put.call(tip - up * push)
		_check(how + "the hand that opened it does not close it", rig._push.is_empty() and city.open_id() == id)
		put.call(tip + up * 2.0)
		_check(how + "next to the lid is not on it", city.touch_lid(tip + way * (wide * 0.6 + 0.05), XrRig.LID_SPARE).is_empty())
		put.call(tip)
		put.call(tip - up * push * 0.3)
		_check(how + "the lid goes with your fingers", absf(city._open.amount - 0.7) < 0.02 and shut.is_empty())
		put.call(tip + up * 2.0)
		_check(how + "not far enough opens it again", await _until(func() -> bool: return city.open_id() == id) and shut.is_empty())
		for busy: String in ["sleep", "the world in your hand"]:
			put.call(tip + up * 2.0)
			put.call(tip)
			put.call(tip - up * push * 0.3)
			if busy == "sleep":
				rig.let_go()
			else:
				rig._update_push(true)
			_check(how + "never half open after " + busy, await _until(func() -> bool: return city.open_id() == id))
		put.call(tip + up * 2.0)
		put.call(tip)
		put.call(tip + way * push * 0.6)
		_check(how + "fingers push the block closed", shut.size() == 1)
		main._close_info()
		_check(how + "and it is closed", await _until(func() -> bool: return city._open == null))
		shut.clear()
		main._select(id)
		await _until(func() -> bool: return city.open_id() == id)
		put.call(tip + up * 2.0)
		put.call(tip)
		put.call(tip - up * push * 0.3)
		main._close_info()
		put.call(tip - up * push * 0.35)
		put.call(tip + up * 2.0)
		_check(how + "closing the card wins from a hand on the lid", await _until(func() -> bool: return city._open == null))
		# a real hand goes in small steps, and the lid moves away under it
		for slow: Vector3 in [-up, way]:
			main._select(id)
			await _until(func() -> bool: return city.open_id() == id)
			shut.clear()
			put.call(tip + up * 2.0)
			for step in ceili(push / 0.0015):
				put.call(tip + slow * 0.0015 * step)
			_check(how + "a slow hand closes it too, " + ("down" if slow.y < 0.0 else "to you"), shut.size() == 1)
			put.call(tip + up * 2.0)
			main._close_info()
			await _until(func() -> bool: return city._open == null)
		shut.clear()
	main.world.transform = small
	await _test_press(rig, id, put)
	XRServer.remove_tracker(tracker)


func _test_settings() -> void:
	var odd := ConfigFile.new()
	odd.set_value("panels", "wall", "big")
	odd.set_value("panels", "card", INF)
	odd.set_value("panels", "viewer", 900)
	odd.save(Settings.FILE)
	var made := Settings.new()
	made.load_file()
	_check("strange sizes do no harm", not made.panel_sizes.has("wall") and not made.panel_sizes.has("card") and made.panel_sizes.viewer == Panel3D.MOST)
	var file := FileAccess.open(Settings.FILE, FileAccess.WRITE)
	file.store_string("[bookmarks\npaths = [\"2f")
	file.close()
	Settings.new().load_file()
	_check("a broken settings file is kept", FileAccess.file_exists(Settings.FILE + ".bad") and not FileAccess.file_exists(Settings.FILE))
	var kept := Settings.new()
	kept.lightning = false
	kept.save_file()
	var again := Settings.new()
	again.load_file()
	_check("lightning off is remembered", not again.lightning)
	var map := load("res://openxr_action_map.tres") as OpenXRActionMap
	var frame := map.find_interaction_profile("/interaction_profiles/valve/frame_controller_valve")
	_check("the Frame controllers are known", frame != null and frame.get_binding_count() > 20)


func _test_hands() -> void:
	var tips: Array[Vector3] = []
	for is_left: bool in [true, false]:
		var side := "left" if is_left else "right"
		var hand := HandModel.new()
		add_child(hand)
		hand.setup(is_left)
		_check("%s hand has all its fingers" % side, hand._bones.size() == 24)
		var tip := hand._skeleton.find_bone("Index_Tip_L" if is_left else "Index_Tip_R")
		var pointing := hand._skeleton.get_bone_global_pose(tip).origin
		_check("%s finger points forward" % side, pointing.z < -0.15)
		_check("%s hand rests when nothing happens" % side, not hand.update(0.1))
		hand.feel(1.0, 1.0, true, true)
		hand.update(5.0)
		_check("%s finger bends with the trigger" % side, hand._skeleton.get_bone_global_pose(tip).origin.distance_to(pointing) > 0.05)
		hand.feel(NAN, INF, false, false)
		hand.update(5.0)
		_check("%s hand survives strange numbers" % side, hand._skeleton.get_bone_global_pose(tip).origin.is_finite())
		var grip := Transform3D(Basis(), Vector3(0.1, 1.0, -0.2))
		hand.place(Transform3D(Basis(), Vector3(0.1, 1.05, -0.3)), grip, true)
		tips.append(hand.fingertip)
		hand.queue_free()
	_check("the hands are each others mirror", (tips[0] * Vector3(-1.0, 1.0, 1.0)).distance_to(tips[1]) < 0.01)
	var rig := XrRig.new()
	rig.world = Node3D.new()
	add_child(rig.world)
	add_child(rig)
	rig.set_dark_hands(true)
	rig.update(0.1, false)
	_check("both controllers have a hand", rig._hands.size() == 2)
	rig.world.queue_free()
	rig.queue_free()
	# the headset is not on, so the camera of the window has to come back
	main.desktop_rig.camera.make_current()
