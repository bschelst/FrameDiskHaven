# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
extends Node
## Tests the weather, the pictures, the video, the streets and the dive.
## Starts with --triptest=/folder/we/may/change, and --part=pictures, streets or dive to do only that.

## When much changes on the disk the app looks less often, so this can take a while.
const CHANGE_SECONDS := 30.0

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


func _id(path: String) -> int:
	return main.haven.find(folder.path_join(path).to_utf8_buffer())


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(folder.path_join(path), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _eye() -> Vector3:
	return get_viewport().get_camera_3d().global_position


func _run() -> void:
	_check("scan finishes", await _until(func() -> bool: return main.haven.has_tree() and not main.haven.is_scanning()))
	await _until(func() -> bool: return main.city.focus == 0 and not main.city.is_entering())
	var part: String = main._args.get("part", "")
	if part in ["", "pictures"]:
		_test_weather()
		await _test_space()
		await _test_gallery()
		await _test_film()
	if part in ["", "streets"]:
		await _test_inside()
		await _test_inside_turned()
		await _test_inside_folder_gone()
		await _test_switch_trips()
	if part in ["", "dive"]:
		await _test_dive()
		await _test_dive_ends()
		await _test_pull_under()
	print("SELFTEST %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
	get_tree().quit(1 if _failed else 0)


func _test_weather() -> void:
	_check("much room is calm", Weather.storm_of(1000, 600) == 0.0)
	_check("a full disk is a storm", Weather.storm_of(1000, 10) == 1.0)
	_check("an unknown disk is calm", Weather.storm_of(0, 0) == 0.0 and Weather.line(0, 0, "", true) == "")
	_check("strange numbers do no harm", Weather.used_part(10, 50) == 0.0 and Weather.used_part(10, -50) == 1.0)
	_check("the line says how full it is", Weather.line(1000, 100, "100 B", false) == "100 B free,  90% full")
	# the floating things count the waves again in script, in a storm they have to be higher there too
	var highest := func(storm: float) -> float:
		Waves.weather(storm)
		var most := 0.0
		for n in 400:
			most = maxf(most, absf(Waves.height(Vector3(n * 0.37, 0.0, n * 0.21), n * 0.13)))
		return most
	var calm: float = highest.call(0.0)
	var rough: float = highest.call(1.0)
	Waves.weather(main.harbour.storm)
	_check("waves are higher in a storm", rough > calm * 1.8 and rough < calm * 2.3)


func _test_space() -> void:
	main._ask_space()
	_check("the size of the disk comes", await _until(func() -> bool: return main._space_total > 0 and main._space_free >= 0))
	main._on_space(1000, 5)
	_check("the storm comes", main.harbour.storm_goal == 1.0)
	main.settings.weather = false
	main._apply_settings()
	_check("the weather can be off", main.harbour.storm_goal == 0.0)
	main.settings.weather = true
	main._on_space(1000, 5)
	main.harbour.storm = 1.0
	main.settings.moving_lights = false
	main._apply_settings()
	_check("no storm stays behind when the background stops", main.harbour.storm == 0.0)
	main.settings.moving_lights = true
	main._apply_settings()
	_check("and it comes back with the background", main.harbour.storm_goal == 1.0)
	main._on_space(1000, 900)
	_check("the storm goes away again", main.harbour.storm_goal == 0.0)


func _enter(path: String) -> void:
	main._enter(_id(path))
	await _until(func() -> bool: return not main.city.is_entering())


func _test_gallery() -> void:
	var gallery: Gallery = main.gallery
	_check("no pictures in a folder without them", gallery.count() == 0)
	await _enter("pics")
	_check("pictures come out of their blocks", await _until(func() -> bool: return gallery.count() == 3))
	await get_tree().create_timer(Gallery.FLY_SECONDS + 0.3).timeout
	var photo: Gallery.Photo = gallery._photos[0]
	var eye := _eye()
	var hit := gallery.pick(eye, (photo.node.global_position - eye).normalized())
	_check("you can point at a picture", hit.get("id", -1) == photo.id)
	main._on_selected(hit)
	_check("choosing one shows it big", await _until(func() -> bool: return main.viewer.visible and main.viewer_view._picture.visible and main.viewer_view._picture.texture != null and not main.info.visible))
	main._close_viewer()
	_check("and then the card", main.info.visible and main.info_view.id == hit.id)
	main._close_info()
	_check("not from behind", gallery.pick(eye + (photo.node.global_position - eye) * 2.0, (eye - photo.node.global_position).normalized()).is_empty())
	main._on_hovered(hit)
	main._on_selected(hit)
	main._close_viewer()
	_check("a picture selects its file", main.info_view.id == photo.id and main.city.is_selected(photo.id))
	_check("the selected picture stays its own", await _until(func() -> bool: return main.city._picture_id == photo.id))
	var nodes := gallery._photos.map(func(one: Gallery.Photo) -> Node: return one.node)
	_write("pics/notes.txt", "something new")
	_check("new file is seen", await _until(func() -> bool: return _id("pics/notes.txt") >= 0, CHANGE_SECONDS))
	await get_tree().process_frame
	_check("pictures stay where they are", gallery._photos.map(func(one: Gallery.Photo) -> Node: return one.node) == nodes)
	_check("and know their new number", gallery._photos.all(func(one: Gallery.Photo) -> bool: return main.haven.path_of(one.id) == one.path))
	DirAccess.remove_absolute(folder.path_join("pics/dot.png"))
	_check("a deleted picture goes away", await _until(func() -> bool: return gallery.count() == 2, CHANGE_SECONDS))
	main._toggle_pictures()
	_check("pictures can be off", gallery.count() == 0 and not main.settings.gallery)
	main._toggle_pictures()
	_check("and on again", await _until(func() -> bool: return gallery.count() == 2))
	main._go_start()
	_check("they do not follow you to another folder", gallery.count() == 0)
	await _until(func() -> bool: return not main.city.is_entering())


func _test_film() -> void:
	var haven: Node = main.haven
	await _enter("videos")
	main._select(_id("videos/broken.mkv"))
	_check("a broken video says so on the card", await _until(func() -> bool: return main.info_view._remark != "", 10.0))
	_check("and it does not stay busy", not main.projector.is_playing() and not haven.is_film_on())
	main._close_info()
	if _id("videos/real.mp4") < 0:
		print("skip  no ffmpeg here, so no real video")
		main._go_start()
		await _until(func() -> bool: return not main.city.is_entering())
		return
	var id := _id("videos/real.mp4")
	main._select(id)
	_check("a video plays", main.projector.is_playing())
	_check("the picture is above its block", await _until(func() -> bool: return main.city._picture_id == id and main.city._picture != null))
	var first: PackedByteArray = main.city._picture.get_data()
	_check("and it moves", await _until(func() -> bool: return main.city._picture.get_data() != first))
	_write("videos/extra.txt", "new")
	_check("new file is seen", await _until(func() -> bool: return _id("videos/extra.txt") >= 0, CHANGE_SECONDS))
	await get_tree().process_frame
	_check("the video goes on after a change on disk", main.projector.is_playing() and main.projector._id == _id("videos/real.mp4"))
	main._set_asleep(true, false)
	_check("it stops when you take the headset off", not haven.is_film_on())
	main._set_asleep(false, false)
	main._select(_id("videos/real.mp4"))
	main._close_info()
	_check("it stops when you close the card", not haven.is_film_on())
	main._select(_id("videos/real.mp4"))
	main._go_start()
	_check("it stops when you go away", not haven.is_film_on())
	await _until(func() -> bool: return not main.city.is_entering())


func _test_inside() -> void:
	var inside: Inside = main.inside
	await _enter("docs")
	var before: Transform3D = main.world.global_transform
	_check("the wall is open before", main.wall_view.open)
	main._toggle_inside()
	_check("you step inside", inside.active and inside.is_moving())
	_check("the wall and the pictures make room", not main.wall_view.open and not main.gallery.visible)
	_check("you arrive", await _until(func() -> bool: return not inside.is_moving()))
	await get_tree().process_frame
	_check("the blocks are as big as houses", main.world.global_basis.get_scale().x >= Inside.SMALLEST - 0.01)
	_check("you do not stand in a block", inside.room() > 0.5)
	_check("the streets have names", await _until(func() -> bool: return main.city._signs._signs.any(func(one: Label3D) -> bool: return one.visible and one.text != "")))
	_check("the big names above the blocks are gone", _names_hidden())
	_write("docs/fresh.txt", "new")
	_check("new file is seen", await _until(func() -> bool: return _id("docs/fresh.txt") >= 0, CHANGE_SECONDS))
	_check("you are still inside after a change on disk", inside.active)
	_check("also after a change on disk", _names_hidden())
	_check("the signs know the new file", await _until(func() -> bool: return main.city._signs._ids.has(_id("docs/fresh.txt"))))
	# as if the blocks moved until you stand in one
	var block: Vector3 = main.city.global_transform * (main.haven.tower_place(main.city.focus, 0) as Vector3)
	var eye := _eye()
	main.world.global_position += Vector3(eye.x - block.x, 0.0, eye.z - block.z)
	_check("now you stand in a block", inside.room() < 0.0)
	for n in 30:
		_write("docs/more%d.txt" % n, "new")
	_check("many new files are seen", await _until(func() -> bool: return _id("docs/more29.txt") >= 0, CHANGE_SECONDS))
	await get_tree().process_frame
	_check("you got a place between the blocks again", inside.active and inside.room() > Inside.TOO_CLOSE)
	main._toggle_inside()
	_check("you step out", not inside.active and await _until(func() -> bool: return not inside.is_moving()))
	_check("the names are back", main.city._named.values().all(func(one: Label3D) -> bool: return one.modulate.a == 1.0 and one.outline_modulate.a == 1.0))
	_check("everything is back as it was", main.world.global_transform.is_equal_approx(before) and main.wall_view.open and main.gallery.visible)
	main._toggle_inside()
	await _until(func() -> bool: return not inside.is_moving())
	main._toggle_inside()
	main._go_start()
	_check("going up on the way out does not disturb", main.world.global_transform.is_equal_approx(before) and not inside.is_moving())
	await _until(func() -> bool: return not main.city.is_entering())
	await _enter("docs")
	main.settings.smooth_flight = false
	main._toggle_inside()
	_check("without flying you are there at once", inside.active and not inside.is_moving())
	main._reset_view()
	_check("reset brings you back", not inside.active and main.world.global_transform.is_equal_approx(before))
	main._toggle_inside()
	main.world.scale = Vector3.ONE * 4.0
	_check("making it small with your hands is stepping out", await _until(func() -> bool: return not inside.active, 1.0))
	main._reset_view()
	main.settings.smooth_flight = true
	main._go_start()
	await _until(func() -> bool: return not main.city.is_entering())


func _names_hidden() -> bool:
	var names: Array = main.city._named.values()
	return not names.is_empty() and names.all(func(one: Label3D) -> bool: return one.modulate.a == 0.0 and one.outline_modulate.a == 0.0)


## You turn a quarter in there. On the way in and out the world may not turn by itself.
func _test_inside_turned() -> void:
	var inside: Inside = main.inside
	await _enter("docs")
	var before: Transform3D = main.world.global_transform
	var turned := [0.0]
	var start := [main.world.global_basis.orthonormalized()]
	var look := func() -> bool:
		var now: Basis = main.world.global_basis.orthonormalized()
		turned[0] = maxf(turned[0], now.x.distance_to((start[0] as Basis).x))
		return not inside.is_moving()
	main._toggle_inside()
	await _until(look)
	var eye := _eye()
	var quarter := Basis(Vector3.UP, PI * 0.5)
	main.world.global_transform = Transform3D(quarter * main.world.global_basis, eye + quarter * (main.world.global_position - eye))
	start[0] = main.world.global_basis.orthonormalized()
	main._toggle_inside()
	await _until(look)
	_check("nothing turns by itself", turned[0] < 0.001)
	_check("the city is as far away as before", absf(main.world.global_position.distance_to(eye) - before.origin.distance_to(eye)) < 0.01 and is_equal_approx(main.world.scale.x, 1.0))
	main._reset_view()
	main._go_start()
	await _until(func() -> bool: return not main.city.is_entering())


func _test_inside_folder_gone() -> void:
	DirAccess.make_dir_absolute(folder.path_join("short"))
	_write("short/one.txt", "1")
	_check("new folder is seen", await _until(func() -> bool: return _id("short/one.txt") >= 0, CHANGE_SECONDS))
	await _enter("short")
	main._toggle_inside()
	await _until(func() -> bool: return not main.inside.is_moving())
	DirAccess.remove_absolute(folder.path_join("short/one.txt"))
	DirAccess.remove_absolute(folder.path_join("short"))
	_check("you are out when the folder disappears", await _until(func() -> bool: return main.city.focus == 0 and not main.inside.active, CHANGE_SECONDS))
	_check("at the normal size", main.world.global_basis.get_scale().is_equal_approx(Vector3.ONE))


func _test_dive() -> void:
	var dive: Dive = main.dive
	var deep: Deep = main.deep
	var before: Transform3D = main.world.global_transform
	main._toggle_dive()
	var highest := 0.0
	while dive.is_moving() and not dive.active:
		highest = maxf(highest, main.harbour.position.y)
		await get_tree().process_frame
	_check("the sea comes up to your eyes", dive.active and absf(highest - Harbour.SEA_DEEP - _eye().y) < 1.5)
	_check("then the harbour is gone", not main.harbour.visible and not main.world.visible and not main._deck.visible and deep.visible)
	_check("nothing of the city can be touched", main.city.pick(_eye(), Vector3.DOWN).is_empty() and main.city.touch(Vector3.ZERO, 50.0).is_empty())
	_check("you reach the bottom", await _until(func() -> bool: return not dive.is_moving()) and is_zero_approx(deep.position.y))
	_check("only big old files are wrecks", await _until(func() -> bool: return deep.wrecks.size() == 1) and deep.has_wreck(_id("docs/old.iso")))
	_check("the harbour rests", not main.harbour.is_processing())
	_check("you hear the water", main.sounds._deep.playing)
	var at := deep.anchor_of(_id("docs/old.iso"))
	var hit := deep.pick(_eye(), (at - _eye()).normalized())
	_check("you can point at a wreck", hit.get("id", -1) == _id("docs/old.iso"))
	await _test_names(deep)
	main._on_selected(hit)
	_check("a wreck shows its card", main.info.visible and main.info_view._there.visible)
	var ship: Node3D = deep.wrecks[0].node
	_write("docs/again.txt", "new")
	_check("new file is seen", await _until(func() -> bool: return _id("docs/again.txt") >= 0, CHANGE_SECONDS))
	await get_tree().create_timer(0.5).timeout
	_check("the wreck stays, with its new number", deep.wrecks.size() == 1 and deep.wrecks[0].node == ship and deep.has_wreck(_id("docs/old.iso")))
	_check("the card stays too", main.info.visible and main.info_view.id == _id("docs/old.iso") and dive.active)
	await _test_chests(deep)
	deep.position = Vector3(90.0, 4.0, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("you do not get lost or go through the sand", deep.position.x < 40.0 and deep.position.y < 3.0)
	main._reset_view()
	_check("reset brings you back to the middle", deep.transform.is_equal_approx(Transform3D.IDENTITY))
	deep.position.y = -Deep.HIGH
	_check("swimming up brings you out", await _until(func() -> bool: return dive.is_moving(), 1.0))
	var lowest := deep.position.y
	var sank := false
	while dive.active:
		sank = sank or deep.position.y > lowest + 0.01
		lowest = minf(lowest, deep.position.y)
		await get_tree().process_frame
	_check("and you never sink on the way", not sank)
	await _until(func() -> bool: return not dive.is_moving())
	_check("the harbour is back", main.harbour.visible and main.world.visible and main._deck.visible and not deep.visible)
	_check("at the same place", main.world.global_transform.is_equal_approx(before) and is_zero_approx(main.harbour.position.y))
	_check("and the wall is open again", main.wall_view.open and main.gallery.visible)
	_check("the harbour moves again", main.harbour.is_processing())
	_check("you hear no water now", await _until(func() -> bool: return not main.sounds._deep.playing, 1.0))


func _test_chests(deep: Deep) -> void:
	var reef := deep.reef
	var near: Reef.Chest = reef.chests[0]
	var far: Reef.Chest = reef.chests[3]
	_check("there are treasure chests and plants", reef.chests.size() == Reef.CHESTS.size() and deep.garden.get_child_count() > 10)
	_check("a chest close to you opens", await _until(func() -> bool: return near.part == 1.0) and near.lid.rotation.x < -1.5)
	_check("one far away stays closed", far.part == 0.0 and is_zero_approx(far.lid.rotation.x))
	var heavy := Reef.CHESTS + Reef.CANNONS + Reef.BARRELS
	var clear := heavy.all(func(spot: Vector3) -> bool:
		var at := Reef.around(spot.x, spot.y)
		return not Reef.is_in_wreck(at.x, at.z, 0.0))
	_check("no chest, cannon or barrel lies where a wreck can be", clear)
	main._set_asleep(true, false)
	_check("headset off: it stops, and a closed chest stays closed", not deep.is_processing() and far.part == 0.0)
	main._set_asleep(false, false)
	_check("headset on: it goes on", deep.is_processing())
	deep.position = Vector3(0.0, 0.0, -12.0)
	_check("it closes when you swim away", await _until(func() -> bool: return near.part == 0.0))
	deep.position = Vector3.ZERO
	deep.moves = false
	_check("without moving things every chest just stands open", reef.chests.all(func(chest: Reef.Chest) -> bool: return chest.part == 1.0))
	var stood := deep._clock
	deep._process(0.1)
	_check("the sea stands still then, and the names still find their place", deep._clock == stood and deep.is_processing())
	deep.moves = true


func _test_dive_ends() -> void:
	main._toggle_dive()
	await _until(func() -> bool: return not main.dive.is_moving())
	await _until(func() -> bool: return main.deep.wrecks.size() == 1)
	main._select(_id("docs/old.iso"))
	main.info_view.go_there.emit(main.info_view.id)
	_check("from a wreck to its folder", main.city.focus == _id("docs") and not main.dive.active and main.world.visible)
	_check("with the file selected", main.city.is_selected(_id("docs/old.iso")) and not main.info_view._there.visible)
	await _until(func() -> bool: return not main.city.is_entering())
	main._close_info()
	main._toggle_dive()
	await get_tree().create_timer(0.4).timeout
	main._go_start()
	_check("going somewhere stops a dive that just began", not main.dive.is_moving() and is_zero_approx(main.harbour.position.y) and main.city.focus == 0)
	await _until(func() -> bool: return not main.city.is_entering())
	main.settings.smooth_flight = false
	main._toggle_dive()
	_check("without flying you are down at once", main.dive.active and not main.dive.is_moving())
	main._toggle_dive()
	_check("and up at once", not main.dive.active and main.harbour.visible)
	main.settings.smooth_flight = true


func _test_pull_under() -> void:
	var home: Transform3D = main.world.global_transform
	main.world.position.y += Harbour.SEA_DEEP + 1.0
	_check("pulling yourself down is a dive", await _until(func() -> bool: return main.dive.is_moving(), 1.0))
	await _until(func() -> bool: return main.dive.active and not main.dive.is_moving())
	main._toggle_dive()
	await _until(func() -> bool: return not main.dive.is_moving())
	_check("the city is at its own height after it", main.world.global_transform.is_equal_approx(home) and not main.dive.active)


func _test_switch_trips() -> void:
	await _enter("docs")
	var home: Transform3D = main.world.global_transform
	main._toggle_inside()
	await _until(func() -> bool: return not main.inside.is_moving())
	main._toggle_dive()
	_check("from the street under the sea", not main.inside.active and main.dive.is_moving())
	await _until(func() -> bool: return main.dive.active and not main.dive.is_moving())
	_check("everything still makes room", not main.wall_view.open and not main.gallery.visible)
	main._toggle_inside()
	_check("no streets under water", not main.inside.active)
	await _until(func() -> bool: return not main.dive.is_moving())
	main._toggle_dive()
	await _until(func() -> bool: return not main.dive.is_moving())
	_check("and back where it began", main.world.global_transform.is_equal_approx(home) and main.wall_view.open)


## Two ships that are behind each other: one name, until you point at the other.
func _test_names(deep: Deep) -> void:
	var one: Deep.Wreck = deep.wrecks[0]
	var two := Deep.Wreck.new()
	two.box = one.box
	two.label = one.label.duplicate()
	two.node.transform = one.node.transform.translated(Vector3(0.4, 0.0, -6.0))
	deep.add_child(two.node)
	deep.add_child(two.label)
	WreckNames.hang(two)
	var ship := one.node.global_transform * one.box
	var name_at := one.label.global_position
	_check("the name hangs right above its ship", absf(name_at.x - ship.get_center().x) < 0.1 and absf(name_at.z - ship.get_center().z) < 0.1 and name_at.y - ship.end.y < 0.4 and name_at.y > ship.end.y)
	var both: Array[Deep.Wreck] = [one, two]
	var eye := name_at + Vector3(0.0, 0.5, 8.0)
	WreckNames.arrange(both, deep.net._sign, eye, func(_w: Deep.Wreck) -> bool: return false)
	_check("names never run through each other", one.label.visible and not two.label.visible)
	WreckNames.arrange(both, deep.net._sign, eye, func(w: Deep.Wreck) -> bool: return w == two)
	_check("the ship that you point at has its name", two.label.visible and not one.label.visible)
	two.node.position = one.node.position + Vector3(16.0, 0.0, 0.0)
	WreckNames.hang(two)
	var nothing := Label3D.new()
	deep.add_child(nothing)
	WreckNames.arrange(both, nothing, name_at + Vector3(8.0, 0.5, 14.0), func(_w: Deep.Wreck) -> bool: return false)
	nothing.free()
	_check("next to each other you see both", one.label.visible and two.label.visible)
	var close := Vector3(ship.end.x + 1.0, ship.position.y + 0.5, ship.get_center().z)
	WreckNames.arrange(both, deep.net._sign, close, func(w: Deep.Wreck) -> bool: return w == one)
	var steep := one.label.global_position - close
	_check("close to a ship its name does not go out of sight", atan2(steep.y, Vector2(steep.x, steep.z).length()) < 0.31)
	two.node.free()
	two.label.free()
	await _test_city_names()


func _test_city_names() -> void:
	var room := NameRoom.new()
	add_child(room)
	var eye := get_viewport().get_camera_3d().global_position
	for n in 3:
		var label := Label3D.new()
		label.text = "some long name"
		room.add_child(label)
		label.global_position = eye + Vector3(0.05 * n if n < 2 else 4.0, 0.0, -4.0)
		room.used.append(label)
	await get_tree().process_frame
	room.tidy()
	_check("above water the important name wins, the one next to it stays", room.used[0].visible and not room.used[1].visible and room.used[2].visible)
	room.files.assign([room.used[2]])
	room.tag = room.used[1]
	room.used.remove_at(1)
	room.tag.visible = true
	room.tidy()
	_check("the name you point at goes first, file names go away", room.tag.visible and not room.used[0].visible and not room.used[1].visible)
	room.free()
