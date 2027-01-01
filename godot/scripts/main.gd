# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
extends Node3D
## Starts in VR when there is a headset, else on the screen, and ties the parts together.

const WORLD_HOME := Vector3(0.0, 0.62, -2.9)
const POLL_SECONDS := 0.1
const NODE_LIMIT := 2_000_000
const HISTORY := 50
const SPACE_SECONDS := 60.0
## The number of the ranking for the wrecks, see jobs.rs.
const WRECKS := 4
const PULL_UNDER := Harbour.SEA_DEEP

var haven: Node = ClassDB.instantiate(&"FrameDiskHaven")
var settings := Settings.new()
var world := Node3D.new()
var city := City.new()
var sounds := Sounds.new()
var harbour := Harbour.new()
var wall := Panel3D.new()
var info := Panel3D.new()
var wrist := Panel3D.new()
var viewer := Panel3D.new()
var wall_view := WallView.new()
var info_view := InfoView.new()
var wrist_view := WristView.new()
var viewer_view := ViewerView.new()
var gallery := Gallery.new()
var projector := Projector.new()
var deep := Deep.new()
var inside := Inside.new()
var dive := Dive.new()
var overboard := Overboard.new()
var xr_rig: XrRig
var desktop_rig: DesktopRig

var _pointer: Pointer
var _focus_path := PackedByteArray()
var _selected_path := PackedByteArray()
var _back: Array[PackedByteArray] = []
var _since_poll := 0.0
var _since_space := 0.0
## How big the disk is and what is free, in bytes.
var _space_total := 0
var _space_free := 0
var _asleep := false
var _scan_next := false
var _covered := false
var _unseen := false
var _away := false
var _xr: XRInterface
var _args := {}
var _deck := Surroundings.deck()
# the wall is in the way on a trip, so it closes and comes back after it
var _wall_waits := false


func _ready() -> void:
	if haven == null:
		push_error("The native library is missing. Build it with scripts/build.sh.")
		get_tree().quit(1)
		return
	_read_args()
	settings.load_file()
	add_child(haven)
	_make_surroundings()
	world.position = WORLD_HOME
	add_child(world)
	city.haven = haven
	world.add_child(city)
	add_child(sounds)
	_make_panels()
	if not _start_xr():
		_start_desktop()
	_make_trips()
	_connect_all()
	_apply_settings()
	_scan(true)
	_start_dev_tool("shot", "res://scripts/dev_shots.gd")
	_start_dev_tool("selftest", "res://scripts/dev_test.gd")
	_start_dev_tool("triptest", "res://scripts/dev_test_trips.gd")
	_start_dev_tool("trashtest", "res://scripts/dev_test_trash.gd")


## Pictures and self test. These scripts are not in the exported app.
func _start_dev_tool(option: String, script: String) -> void:
	if not _args.has(option) or not ResourceLoader.exists(script):
		return
	var tool: Node = (load(script) as GDScript).new()
	tool.set("main", self)
	tool.set("folder", _args[option])
	add_child(tool)


## Everything after `--` on the command line: --desktop, --path=/some/folder, --shot=/folder.
func _read_args() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else ""


func _make_surroundings() -> void:
	add_child(Surroundings.night())
	add_child(harbour)
	harbour.thunder.connect(sounds.thunder)
	add_child(_deck)


## Everything that takes you somewhere else, or brings something to you.
func _make_trips() -> void:
	var rig: Node3D = xr_rig if xr_rig else desktop_rig
	var camera: Camera3D = xr_rig.camera if xr_rig else desktop_rig.camera
	for helper: Node in [gallery, projector, deep, overboard]:
		helper.set("haven", haven)
		add_child(helper)
	for helper: Node in [gallery, projector, overboard]:
		helper.set("city", city)
	overboard.harbour = harbour
	overboard.sounds = sounds
	if xr_rig:
		xr_rig.throw_with(overboard, func() -> PackedByteArray: return _selected_path)
	deep.build()
	inside.world = world
	inside.city = city
	inside.rig = rig
	add_child(inside)
	dive.world = world
	dive.harbour = harbour
	dive.deep = deep
	dive.rig = rig
	add_child(dive)
	dive.setup(camera)
	_pointer.others = [gallery, deep]
	inside.changed.connect(_on_inside)
	dive.changed.connect(_on_dive)
	projector.problem.connect(info_view.tell)
	overboard.asks.connect(_on_overboard)
	info_view.trash_refused.connect(func() -> void: overboard.come_back(overboard.path))
	haven.trashed.connect(_on_trashed)
	haven.returned.connect(_on_returned)


func _make_panels() -> void:
	wall_view.haven = haven
	wall_view.settings = settings
	info_view.haven = haven
	wall.setup(wall_view, Vector2i(1000, 900), 1.45)
	viewer_view.haven = haven
	info.setup(info_view, Vector2i(820, 1200), 0.82, 12)
	viewer.setup(viewer_view, Vector2i(1280, 1000), 1.5, 14)
	info.movable = true
	viewer.movable = true
	wrist.setup(wrist_view, Vector2i(620, 540), 0.22, 20)
	add_child(wall)
	add_child(info)
	add_child(viewer)
	info.visible = false
	viewer.visible = false
	_place_wall()


func _place_wall() -> void:
	wall.position = Vector3(-1.12, 1.70, -1.92)
	wall.look_at_from_position(wall.position, Vector3(0.0, 1.6, 0.0), Vector3.UP, true)


func _start_xr() -> bool:
	if _args.has("desktop"):
		return false
	_xr = XRServer.find_interface("OpenXR")
	if _xr == null or not _xr.is_initialized():
		return false
	xr_rig = XrRig.new()
	xr_rig.world = world
	add_child(xr_rig)
	_pointer = xr_rig.pointer
	xr_rig.left.add_child(wrist)
	# above the thumb, else the hand sticks through it
	wrist.position = Vector3(0.0, 0.17, 0.0)
	wrist.rotation = Vector3(deg_to_rad(-35.0), 0.0, 0.0)
	# the headset gives the rhythm, vsync on the window would only slow us down
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().use_xr = true
	get_viewport().vrs_mode = Viewport.VRS_XR
	_xr.connect(&"session_begun", _set_refresh_rate)
	# visible is with the Steam menu in front, synchronized is when nothing of us is on screen
	_xr.connect(&"session_visible", _on_session_state.bind(true, false))
	if _xr.has_signal(&"session_synchronized"):
		_xr.connect(&"session_synchronized", _on_session_state.bind(true, true))
	if _xr.has_signal(&"user_presence_changed"):
		_xr.connect(&"user_presence_changed", _on_presence)
	_xr.connect(&"session_focussed", _on_session_state.bind(false, false))
	_xr.connect(&"session_stopping", _on_session_end)
	_xr.connect(&"pose_recentered", _reset_view)
	xr_rig.go_up.connect(_go_up)
	xr_rig.toggle_wall.connect(_toggle_wall)
	xr_rig.reset_view.connect(_reset_view)
	xr_rig.touched.connect(_on_touched)
	city.entered.connect(func(_id: int) -> void: xr_rig.forget())
	xr_rig.opened.connect(_on_selected)
	xr_rig.closed_by_hand.connect(_close_info)
	return true


func _start_desktop() -> void:
	desktop_rig = DesktopRig.new()
	desktop_rig.world = world
	add_child(desktop_rig)
	_pointer = desktop_rig.pointer
	desktop_rig.camera.add_child(wrist)
	wrist.scale = Vector3.ONE * 1.6
	desktop_rig.go_up.connect(_go_up)
	desktop_rig.go_back.connect(_go_back)
	desktop_rig.go_start.connect(_go_start)
	desktop_rig.toggle_wall.connect(_toggle_wall)
	desktop_rig.reset_view.connect(_reset_view)
	desktop_rig.typed.connect(_on_typed)
	desktop_rig.step_in.connect(_toggle_inside)
	desktop_rig.dive.connect(_toggle_dive)


func _connect_all() -> void:
	_pointer.city = city
	_pointer.panels = [wrist, viewer, info, wall]
	_pointer.selected.connect(_on_selected)
	_pointer.hovered.connect(_on_hovered)
	haven.scan_progress.connect(_on_progress)
	haven.tree_changed.connect(_on_tree)
	haven.scan_stopped.connect(_on_stopped)
	haven.ranking_ready.connect(_on_ranking)
	haven.classes_ready.connect(func(_s: PackedInt64Array, _f: PackedInt64Array) -> void: wall.redraw())
	haven.space_ready.connect(_on_space)
	haven.search_ready.connect(func(_i: PackedInt64Array) -> void: wall.redraw())
	haven.preview_ready.connect(func(id: int, _t: String, picture: Image, _e: String) -> void:
		if id == info_view.id:
			info.redraw()
			if not projector.is_playing():
				city.show_picture(id, picture)
		gallery.take(id, picture))
	haven.details_ready.connect(func(_i: int, _l: PackedStringArray, _v: PackedStringArray, _a: bool, _b: bool, _c: bool) -> void: info.redraw())
	info_view.changed.connect(info.redraw)
	info_view.enter_folder.connect(_enter)
	info_view.view_file.connect(_view_file)
	info_view.go_there.connect(_go_to)
	info_view.closed.connect(_close_info)
	viewer_view.changed.connect(viewer.redraw)
	viewer_view.closed.connect(_close_viewer)
	wall_view.go_to.connect(_go_to)
	wall_view.pointed.connect(func(id: int) -> void: city.hover({ "id": id }))
	wall_view.lit.connect(city.light_up)
	wall_view.save_here.connect(_toggle_bookmark)
	wall_view.rescan.connect(_rescan)
	wall_view.cancel_scan.connect(_stop_scan)
	wall_view.settings_changed.connect(_apply_settings)
	wrist_view.go_up.connect(_go_up)
	wrist_view.go_back.connect(_go_back)
	wrist_view.go_start.connect(_go_start)
	wrist_view.toggle_wall.connect(_toggle_wall)
	wrist_view.reset_view.connect(_reset_view)
	wrist_view.bookmark.connect(_toggle_bookmark)
	wrist_view.step_in.connect(_toggle_inside)
	wrist_view.dive.connect(_toggle_dive)
	wrist_view.pictures.connect(_toggle_pictures)


func _process(delta: float) -> void:
	_since_poll += delta
	if _since_poll >= (1.0 if _asleep else POLL_SECONDS):
		_since_poll = 0.0
		haven.poll()
		if _scan_next and not haven.is_scanning():
			_scan(false)
	if _asleep:
		return
	_since_space += delta
	if _since_space >= SPACE_SECONDS:
		_ask_space()
	sounds.rain(harbour.rain_now() if settings.moving_lights and not dive.active else 0.0)
	sounds.under_water(dive.active)
	_watch_trips()
	if xr_rig:
		xr_rig.update(delta, city.is_entering() or inside.is_moving() or dive.is_moving())
	elif desktop_rig:
		desktop_rig.typing = wall.visible and wall_view.tab == WallView.Tab.SEARCH
		desktop_rig.update(delta)
		desktop_rig.dock(wrist)


func _set_refresh_rate() -> void:
	var rates: Array = _xr.call(&"get_available_display_refresh_rates")
	var best := 0.0
	for rate: float in rates:
		if settings.battery_saver or _asleep:
			best = rate if best == 0.0 else minf(best, rate)
		elif rate <= 91.0:
			best = maxf(best, rate)
	if best > 0.0:
		_xr.call(&"set_display_refresh_rate", best)


func _apply_settings() -> void:
	sounds.enabled = settings.sound
	_show_space()
	_run_background()
	if gallery.enabled != settings.gallery:
		gallery.enabled = settings.gallery
		gallery.show_folder(city.focus)
	_show_trip()
	if _asleep or not (settings.sound and settings.moving_lights and settings.lightning):
		sounds.hush()
	if xr_rig:
		xr_rig.use_vignette = settings.vignette
		xr_rig.set_dark_hands(settings.dark_hands)
		xr_rig.vibration = settings.vibration
		_set_refresh_rate()
	elif settings.battery_saver:
		Engine.max_fps = 30
	else:
		Engine.max_fps = 90


## Under water nobody sees the harbour, so then it rests.
func _run_background() -> void:
	harbour.run(settings.moving_lights, _asleep or dive.active, settings.lightning)
	gallery.moves = settings.moving_lights
	deep.moves = settings.moving_lights
	deep.asleep = _asleep


func _on_session_state(covered: bool, unseen: bool) -> void:
	_covered = covered
	_unseen = unseen
	if not covered:
		# we have the full attention, so somebody is there
		_away = false
	_set_asleep(_covered or _away, _unseen or _away)


## Apart from the menu: putting the headset back on with the menu open is no reason to wake up.
func _on_presence(here: bool) -> void:
	_away = not here
	_set_asleep(_covered or _away, _unseen or _away)


## Headset off or the Steam menu open: do as little as possible.
func _set_asleep(asleep: bool, hidden: bool) -> void:
	get_viewport().disable_3d = hidden
	if asleep == _asleep:
		return
	_asleep = asleep
	_run_background()
	if asleep or not (settings.sound and settings.moving_lights and settings.lightning):
		sounds.hush()
	if asleep:
		sounds.rain(0.0)
		sounds.under_water(false)
		projector.stop()
	if xr_rig:
		xr_rig.let_go()
		_set_refresh_rate()


func _on_session_end() -> void:
	get_tree().quit()


func _notification(what: int) -> void:
	if desktop_rig == null or _args.has("shot"):
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Engine.max_fps = 5
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_apply_settings()


func _scan(use_index: bool) -> void:
	_scan_next = false
	var root: String = _args.get("path", settings.root_path)
	if haven.start_scan(root, settings.cross_mounts, settings.threads, NODE_LIMIT, use_index):
		_say("Reading %s" % root)
	elif haven.is_scanning():
		# the old one needs a moment to stop, _process starts the new one after that
		_say("Stopping the old scan")
		_scan_next = true
		haven.cancel_scan()
	else:
		_say("Cannot scan %s" % root)


func _rescan() -> void:
	# a place that was picked in the settings wins from the command line
	_args.erase("path")
	_scan(false)


func _stop_scan() -> void:
	_scan_next = false
	haven.cancel_scan()


func _say(text: String) -> void:
	wall_view.set_status(text)
	wrist_view.set_status(text)
	wall.redraw()
	wrist.redraw()


func _on_progress(_folders: int, files: int, bytes: int, _current: String) -> void:
	_say("Reading:  %s in %s files" % [haven.size_text(bytes), UiKit.number(files)])


func _on_stopped(problem: String) -> void:
	_say("Scan stopped" if problem == "" else problem)


func _on_tree(finished: bool, live: bool) -> void:
	city.forget_ids()
	wall_view.forget_ids()
	deep.forget_ids()
	var id: int = _nearest(_focus_path)
	_show(id, city.focus < 0, live)
	var selected: int = haven.find(_selected_path) if not _selected_path.is_empty() else -1
	if selected >= 0 and info.visible:
		# also with the viewer open: the card may never keep a number from the old tree
		if dive.active:
			deep.select(selected)
		else:
			city.select(selected, true)
		projector.renew(selected)
		info_view.renew(selected)
		overboard.renew(_selected_path)
	elif not info_view.in_trash:
		projector.stop()
		info_view.stop_asking()
		overboard.drop()
		info.set_open(false)
	if dive.active:
		_ask_wrecks()
	if finished:
		_ask_space()
	if finished and not live:
		_say("Ready:  %s files and folders" % UiKit.number(haven.node_count()))


func _ask_space() -> void:
	_since_space = 0.0
	haven.ask_space()


func _on_space(total: int, free: int) -> void:
	_space_total = total
	_space_free = free
	_show_space()


## A full disk gives bad weather.
func _show_space() -> void:
	harbour.storm_goal = Weather.storm_of(_space_total, _space_free) if settings.weather and settings.moving_lights else 0.0
	wrist_view.set_space(Weather.line(_space_total, _space_free, haven.size_text(_space_free), settings.weather and settings.moving_lights))
	wrist.redraw()


## The folder itself, or the first one above it that still exists.
func _nearest(path: PackedByteArray) -> int:
	var at := path
	while at.size() > 1:
		var id: int = haven.find(at)
		if id >= 0:
			return id if haven.info(id).is_dir else haven.parent_of(id)
		at = at.slice(0, maxi(0, at.rfind(0x2F)))
	return 0


func _show(id: int, animate: bool, live: bool = false) -> void:
	# the folder where you stand in can disappear
	if haven.path_of(id) != _focus_path:
		inside.step_out(false)
	city.show_folder(id, animate and settings.smooth_flight)
	_focus_path = haven.path_of(id)
	haven.watch(city.shown_folders())
	wrist_view.show_folder(haven.info(id), settings.bookmarks.has(_focus_path), id == 0)
	wrist.redraw()
	wall_view.set_focus_folder(id, live)
	wall.redraw()
	gallery.show_folder(id)
	inside.make_room()
	_show_trip()


func _enter(id: int, remember: bool = true) -> void:
	if id < 0 or id == city.focus:
		return
	_end_trips()
	if remember:
		_back.append(_focus_path)
		if _back.size() > HISTORY:
			_back.pop_front()
	_close_info()
	sounds.play(&"enter", world.global_position)
	_show(id, true)


func _go_up() -> void:
	_enter(haven.parent_of(city.focus))


## The folder where the scan started, that is always the first one.
func _go_start() -> void:
	if haven.has_tree():
		_enter(0)


func _go_back() -> void:
	if not _back.is_empty():
		_enter(_nearest(_back.pop_back()), false)


## From a ranking: enter the folder, or enter the folder of the file and select it.
func _go_to(id: int) -> void:
	var item: Dictionary = haven.info(id)
	if item.is_empty():
		return
	if dive.active or dive.is_moving():
		_end_trips()
	if item.is_dir:
		_enter(id)
	else:
		_enter(haven.parent_of(id))
		_select(id)


func _on_hovered(hit: Dictionary) -> void:
	city.hover(hit)
	gallery.hover(hit.get("id", -1))
	deep.hover(hit.get("id", -1))
	if not hit.is_empty():
		sounds.play(&"point", hit.point)
		if xr_rig:
			xr_rig.buzz(0.15)


## A finger on a block. The rig gives the buzz itself, in the right hand.
func _on_touched(hit: Dictionary) -> void:
	city.hover(hit)
	if not hit.is_empty():
		sounds.play(&"point", hit.point)


func _on_selected(hit: Dictionary) -> void:
	if hit.is_empty():
		_close_info()
	elif hit.is_dir and hit.id != city.focus:
		_enter(hit.id)
	else:
		sounds.play(&"select", hit.point)
		_select(hit.id)


func _select(id: int) -> void:
	overboard.drop()
	_selected_path = haven.path_of(id)
	info_view.far_from_home = dive.active
	if dive.active:
		deep.select(id)
	else:
		city.select(id)
		# in a very full folder not every file has a block to play above
		if haven.tower_ids(city.focus).has(id):
			projector.play(id)
		else:
			projector.stop()
	info_view.show_item(id)
	_place_info(deep.anchor_of(id) if dive.active else city.anchor_of(id))
	info.set_open(true)


func _view_file(path: PackedByteArray) -> void:
	var eye := get_viewport().get_camera_3d()
	var ahead := -eye.global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	if ahead == Vector3.ZERO:
		ahead = Vector3.FORWARD
	if not _keeps_place(viewer):
		viewer.look_at_from_position(eye.global_position + ahead * 1.6, eye.global_position, Vector3.UP, true)
	viewer_view.show_file(path, haven.info(haven.find(path)).get("name", ""))
	info.set_open(false)
	viewer.set_open(true)


func _close_viewer() -> void:
	viewer.set_open(false)
	# the disk can be different by now, so look it up again
	var id: int = haven.find(_selected_path) if not _selected_path.is_empty() else -1
	if id >= 0:
		_select(id)
	else:
		_close_info()


## A panel that you put somewhere yourself goes back there, as long as you can see that place from here.
func _keeps_place(panel: Panel3D) -> bool:
	if not panel.moved:
		return false
	var eye := get_viewport().get_camera_3d()
	var way := panel.kept.origin - eye.global_position
	if way.length() > Panel3D.FURTHEST + 0.5 or way.normalized().dot(-eye.global_basis.z) < 0.4:
		return false
	panel.global_transform = panel.kept
	return true


func _place_info(anchor: Vector3) -> void:
	if _keeps_place(info):
		return
	var eye := get_viewport().get_camera_3d().global_position
	# always at arm's length and a bit to the right, so the tower stays in view
	var along := (anchor - eye).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var at := eye + along * clampf(eye.distance_to(anchor) * 0.8, 1.1, 1.35) + side * 0.55
	at.y = clampf(at.y, eye.y - 0.25, eye.y + 0.15)
	info.look_at_from_position(at, eye, Vector3.UP, true)


func _close_info() -> void:
	info_view.stop_asking()
	info_view.in_trash = false
	overboard.drop()
	viewer.set_open(false)
	_selected_path = PackedByteArray()
	projector.stop()
	city.select(-1)
	deep.select(-1)
	info.set_open(false)


## Something is in the sea, so ask. Only when the card is still about that file.
func _on_overboard(at: Vector3) -> void:
	if info.visible and overboard.path == _selected_path:
		_place_info(at)
		info_view.ask_trash()
	else:
		overboard.come_back(overboard.path)


func _on_trashed(path: PackedByteArray, problem: String) -> void:
	if problem != "":
		overboard.come_back(path)
		return
	overboard.let_sink(path, path == _selected_path)
	city.lose(haven.find(path))
	if path == _selected_path:
		_selected_path = PackedByteArray()
		projector.stop()
		deep.select(-1)


## The card shows it again as soon as the new tree is here.
func _on_returned(path: PackedByteArray, problem: String) -> void:
	if problem != "" or not info_view.in_trash:
		return
	_selected_path = path
	var id: int = haven.find(path)
	if id >= 0:
		# so fast that the tree never saw that it was gone
		city.lose(-1)
		_select(id)


func _toggle_wall() -> void:
	wall_view.set_open(not wall_view.open)
	wall.set_open(wall_view.open)


func _reset_view() -> void:
	info.moved = false
	viewer.moved = false
	if dive.active:
		if not dive.is_moving():
			deep.transform = Transform3D.IDENTITY
		return
	dive.come_up(false)
	inside.forget()
	world.transform = Transform3D(Basis.IDENTITY, WORLD_HOME)
	_place_wall()
	if info.visible and city.is_selected(info_view.id):
		_place_info(city.anchor_of(info_view.id))


func _on_ranking(kind: int, ids: PackedInt64Array) -> void:
	if kind == WRECKS:
		deep.show_files(ids)
	else:
		wall.redraw()


func _ask_wrecks() -> void:
	haven.ask_ranking(WRECKS, 0, 40)


func _toggle_inside() -> void:
	if dive.active or dive.is_moving():
		return
	if inside.active:
		_close_info()
		inside.step_out(settings.smooth_flight)
	else:
		_close_info()
		inside.step_in(get_viewport().get_camera_3d().global_transform, settings.smooth_flight)


func _toggle_dive() -> void:
	if dive.is_moving():
		return
	_close_info()
	if dive.active:
		dive.come_up(settings.smooth_flight)
		return
	if not haven.has_tree():
		return
	if inside.active or inside.is_moving():
		inside.step_out(false)
	_ask_wrecks()
	dive.go_down(world.global_transform, settings.smooth_flight)


func _toggle_pictures() -> void:
	settings.gallery = not settings.gallery
	settings.save_file()
	_apply_settings()
	wall_view.refresh_options()


## Back in the harbour at once, for when you go to another folder.
func _end_trips() -> void:
	dive.come_up(false)
	inside.step_out(false)


func _on_inside(_now: bool) -> void:
	_make_room()


func _on_dive(under: bool) -> void:
	_deck.visible = not under
	if under:
		sounds.hush()
	_run_background()
	_make_room()


## On a trip the wall and the pictures are in the way.
func _make_room() -> void:
	var away := inside.active or dive.active
	gallery.visible = not away
	overboard.allowed = not away
	if away and wall_view.open:
		_wall_waits = true
		_toggle_wall()
	elif not away and _wall_waits:
		_wall_waits = false
		if not wall_view.open:
			_toggle_wall()
	_show_trip()


func _show_trip() -> void:
	wrist_view.show_trip(inside.active, not dive.active and city.focus >= 0 and haven.direct_files(city.focus) > 0, dive.active, settings.gallery)
	wrist.redraw()


func _watch_trips() -> void:
	inside.watch()
	if dive.watch(get_viewport().get_camera_3d().global_position):
		_toggle_dive()
	# pulling yourself down until the sea is above your head is diving too
	var pulled := world.global_position.y - WORLD_HOME.y
	if pulled > PULL_UNDER and world.scale.x < 3.0 and not (dive.active or dive.is_moving() or inside.active or inside.is_moving() or city.is_entering()):
		_close_info()
		_ask_wrecks()
		var home := world.global_transform
		home.origin.y = WORLD_HOME.y
		dive.go_down(home, settings.smooth_flight)


func _toggle_bookmark() -> void:
	settings.toggle_bookmark(_focus_path)
	wrist_view.show_folder(haven.info(city.focus), settings.bookmarks.has(_focus_path), city.focus == 0)
	wrist.redraw()
	wall_view.refresh()
	wall.redraw()


func _on_typed(event: InputEventKey) -> void:
	if event.keycode == KEY_BACKSPACE:
		wall_view.delete_letter()
	elif event.keycode == KEY_ESCAPE:
		wall_view.clear_query()
	elif event.unicode >= 32:
		wall_view.type_letter(char(event.unicode))
	wall.redraw()
