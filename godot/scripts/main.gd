# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
extends Node3D
## Starts in VR when there is a headset, else on the screen, and ties the parts together.

const WORLD_HOME := Vector3(0.0, 0.62, -2.9)
const POLL_SECONDS := 0.1
const NODE_LIMIT := 2_000_000
const HISTORY := 50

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
var xr_rig: XrRig
var desktop_rig: DesktopRig

var _pointer: Pointer
var _focus_path := PackedByteArray()
var _selected_path := PackedByteArray()
var _back: Array[PackedByteArray] = []
var _since_poll := 0.0
var _asleep := false
var _scan_next := false
var _covered := false
var _unseen := false
var _away := false
var _last_eye_ratio := 0.0
var _xr: XRInterface
var _args := {}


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
	_connect_all()
	_apply_settings()
	_scan(true)
	_start_dev_tool("shot", "res://scripts/dev_shots.gd")
	_start_dev_tool("selftest", "res://scripts/dev_test.gd")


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
	var environment := Environment.new()
	# the sky is a mesh in harbour.gd: a real Sky draws its reflections again each time something moves
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Palette.VOID
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var node := WorldEnvironment.new()
	node.environment = environment
	add_child(node)
	add_child(harbour)
	harbour.thunder.connect(sounds.thunder)
	var deck := MeshInstance3D.new()
	var plate := PlaneMesh.new()
	plate.size = Vector2(2.0, 2.0)
	deck.mesh = plate
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/deck.gdshader")
	material.set_shader_parameter("brand", Palette.BRAND)
	deck.material_override = material
	deck.scale = Vector3(0.85, 1.0, 0.85)
	add_child(deck)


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
	wrist.setup(wrist_view, Vector2i(620, 420), 0.22, 20)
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


func _connect_all() -> void:
	_pointer.city = city
	_pointer.panels = [wrist, viewer, info, wall]
	_pointer.selected.connect(_on_selected)
	_pointer.hovered.connect(_on_hovered)
	haven.scan_progress.connect(_on_progress)
	haven.tree_changed.connect(_on_tree)
	haven.scan_stopped.connect(_on_stopped)
	haven.ranking_ready.connect(func(_k: int, _i: PackedInt64Array) -> void: wall.redraw())
	haven.classes_ready.connect(func(_s: PackedInt64Array, _f: PackedInt64Array) -> void: wall.redraw())
	haven.search_ready.connect(func(_i: PackedInt64Array) -> void: wall.redraw())
	haven.preview_ready.connect(func(id: int, _t: String, picture: Image, _e: String) -> void:
		info.redraw()
		city.show_picture(id, picture))
	haven.details_ready.connect(func(_i: int, _l: PackedStringArray, _v: PackedStringArray, _a: bool, _b: bool, _c: bool) -> void: info.redraw())
	info_view.changed.connect(info.redraw)
	info_view.enter_folder.connect(_enter)
	info_view.view_file.connect(_view_file)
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


func _process(delta: float) -> void:
	_since_poll += delta
	if _since_poll >= (1.0 if _asleep else POLL_SECONDS):
		_since_poll = 0.0
		haven.poll()
		if _scan_next and not haven.is_scanning():
			_scan(false)
	if _asleep:
		return
	if xr_rig:
		xr_rig.update(delta, city.is_entering())
	elif desktop_rig:
		desktop_rig.typing = wall.visible and wall_view.tab == WallView.Tab.SEARCH
		desktop_rig.update(delta)
		_dock_wrist()


## Bottom right corner of the window, whatever its shape is.
func _dock_wrist() -> void:
	var room := get_viewport().get_visible_rect().size
	var ratio := room.x / maxf(room.y, 1.0)
	if is_equal_approx(ratio, _last_eye_ratio):
		return
	_last_eye_ratio = ratio
	var half := tan(deg_to_rad(desktop_rig.camera.fov * 0.5))
	var size := wrist.size_m * wrist.scale.x * 0.5
	wrist.position = Vector3(half * ratio - size.x - 0.03, -half + size.y + 0.03, -1.0)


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
	harbour.run(settings.moving_lights, _asleep, settings.lightning)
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
	harbour.run(settings.moving_lights, asleep, settings.lightning)
	if asleep or not (settings.sound and settings.moving_lights and settings.lightning):
		sounds.hush()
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
	var id: int = _nearest(_focus_path)
	_show(id, city.focus < 0, live)
	var selected: int = haven.find(_selected_path) if not _selected_path.is_empty() else -1
	if selected >= 0 and info.visible:
		# also with the viewer open: the card may never keep a number from the old tree
		city.select(selected, true)
		info_view.renew(selected)
	else:
		info.set_open(false)
	if finished and not live:
		_say("Ready:  %s files and folders" % UiKit.number(haven.node_count()))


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
	city.show_folder(id, animate and settings.smooth_flight)
	_focus_path = haven.path_of(id)
	haven.watch(city.shown_folders())
	wrist_view.show_folder(haven.info(id), settings.bookmarks.has(_focus_path), id == 0)
	wrist.redraw()
	wall_view.set_focus_folder(id, live)
	wall.redraw()


func _enter(id: int, remember: bool = true) -> void:
	if id < 0 or id == city.focus:
		return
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
	if item.is_dir:
		_enter(id)
	else:
		_enter(haven.parent_of(id))
		_select(id)


func _on_hovered(hit: Dictionary) -> void:
	city.hover(hit)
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
	_selected_path = haven.path_of(id)
	city.select(id)
	info_view.show_item(id)
	_place_info(city.anchor_of(id))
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
	viewer.set_open(false)
	_selected_path = PackedByteArray()
	city.select(-1)
	info.set_open(false)


func _toggle_wall() -> void:
	wall_view.set_open(not wall_view.open)
	wall.set_open(wall_view.open)


func _reset_view() -> void:
	info.moved = false
	viewer.moved = false
	world.transform = Transform3D(Basis.IDENTITY, WORLD_HOME)
	_place_wall()
	if info.visible and city.is_selected(info_view.id):
		_place_info(city.anchor_of(info_view.id))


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
