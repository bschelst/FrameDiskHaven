# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
extends Node
## Takes pictures and frame times from fixed places, for reviews. Starts with --shot=/folder.

var main: Node
var folder := ""


func _ready() -> void:
	_run()


func _wait(frames: int) -> void:
	for n in frames:
		await get_tree().process_frame


func _shot(title: String) -> void:
	await _wait(20)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(folder.path_join(title + ".png"))


func _run() -> void:
	while main.haven.is_scanning() or not main.haven.has_tree():
		await _wait(5)
	await _wait(90)
	var rig: DesktopRig = main.desktop_rig
	await _shot("01-start")
	rig.look(-0.02, 0.53)
	await _shot("02-wall-folders")
	var tabs := { 1: "files", 2: "old", 3: "recent", 4: "types", 6: "saved", 7: "setup" }
	for tab: int in tabs:
		main.wall_view.open_tab(tab)
		main.wall.redraw()
		await _wait(20)
		await _shot("03-wall-" + tabs[tab])
	main.wall_view.open_tab(5)
	for letter in "read":
		main.wall_view.type_letter(letter)
	main.wall.redraw()
	await _wait(30)
	await _shot("04-search")
	main.wall_view.open_tab(6)
	main.wall.grow = 1.6
	main.wall.sharpen()
	await _wait(20)
	await _shot("19-wall-big")
	main.wall.grow = 1.0
	main.wall.sharpen()
	main.wall_view.open_tab(1)
	await _wait(20)
	# a file from the wall: the card comes while the folder still flies in
	var big: PackedInt64Array = main.haven.subfolders(0, 1)
	var files: PackedInt64Array = main.haven.tower_ids(big[0]) if not big.is_empty() else PackedInt64Array()
	if not files.is_empty():
		main._go_to(files[0])
		rig.look(-0.35, -0.2)
		await _wait(60)
		await _shot("20-from-the-wall")
		main._close_info()
		main._go_start()
		await _wait(60)
	main._toggle_wall()
	rig.look(-0.35, 0.0)
	await _shot("05-city-no-wall")
	# names above water, also from other places
	var home: Vector3 = main.world.position
	for spot: Vector3 in [Vector3(1.5, 0.0, 1.5), Vector3(-1.5, -0.5, 2.0)]:
		main.world.position = home + spot
		await _wait(10)
		await _shot("05-city-%d" % int(spot.x * 2.0))
	main.world.position = home
	rig.look(0.33, -0.5)
	await _shot("12-moon")
	rig.look(-0.15, -0.5)
	await _shot("13-water")
	await _wait(60)
	await _shot("14-water-later")
	# the crew through a strong lens
	var lens := Camera3D.new()
	add_child(lens)
	lens.fov = 9.0
	lens.global_position = rig.camera.global_position
	for part: float in [-5.0, 4.0]:
		lens.look_at(main.harbour._pirates.global_transform * Vector3(part, 5.0, 0.0))
		lens.make_current()
		await _shot("15-crew-%s" % ("back" if part < 0.0 else "front"))
	rig.camera.make_current()
	lens.queue_free()
	rig.look(-0.12, 0.0)
	main._toggle_dive()
	await _wait(300)
	await _shot("15-wrecks")
	# somewhere else in the sea the names still have to be at their ships
	for spot: Vector3 in [Vector3(5.0, 0.0, 3.0), Vector3(-4.0, 0.0, 6.0)]:
		main.deep.position = spot
		await _wait(10)
		await _shot("15-wrecks-%d" % int(spot.x))
	main.deep.position = Vector3.ZERO
	main._toggle_inside()
	await _wait(60)
	await _shot("16-trash")
	main._on_selected(main.deep.net.pick(rig.camera.global_position, rig.camera.global_position.direction_to(main.deep.net.anchor_of(TrashNet.FIRST_ID - 1))))
	await _wait(40)
	await _shot("17-trash-card")
	main._end_trips()
	rig.look(-1.0, 0.0)
	await _shot("07-look-down")
	rig.look(-0.12, 2.6)
	await _shot("08-behind")
	rig.look(-0.12, 0.0)
	var next: PackedInt64Array = main.haven.subfolders(main.city.focus, 1)
	if not next.is_empty():
		main._enter(next[0])
		await _wait(8)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(folder.path_join("09-entering.png"))
		await _wait(60)
		await _shot("10-inside")
		var ids: PackedInt64Array = main.haven.tower_ids(main.city.focus)
		if not ids.is_empty():
			main._select(ids[0])
			await _wait(30)
			await _shot("06-info")
			main._view_file(main.info_view.path)
			await _wait(40)
			await _shot("06-viewer")
			main.viewer.set_open(false)
			main._close_info()
	main.world.scale = Vector3.ONE * 4.0
	main.world.position = Vector3(0.0, 0.4, -5.0)
	await _shot("11-giant")
	# close to the towers, the card has to come in front of them
	main.world.position = Vector3(0.0, 0.9, -1.7)
	var all: PackedInt64Array = main.haven.tower_ids(main.city.focus)
	if not all.is_empty():
		main._select(all[all.size() - 1])
		await _wait(30)
		await _shot("18-card-in-front")
		main._close_info()
	await _measure()
	get_tree().quit()


func _measure() -> void:
	main._reset_view()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	await _wait(30)
	var cpu := 0.0
	var gpu := 0.0
	var script := 0.0
	for n in 240:
		await get_tree().process_frame
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
		script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	print("MEASURE gpu_ms=%.2f render_cpu_ms=%.2f frame_ms=%.2f draws=%d primitives=%d size=%s" % [
		gpu / 240.0, cpu / 240.0, script / 240.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		get_viewport().get_visible_rect().size,
	])
