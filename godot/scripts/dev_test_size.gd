# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name TestSize
extends RefCounted
## Tests making a panel bigger with made up VR controllers. dev_test.gd starts it.


## One hand holds the big wall, and the other hand or the stick makes it bigger.
static func run(main: Node, rig: XrRig, check: Callable) -> void:
	var wall: Panel3D = main.wall
	wall.visible = true
	rig.let_go()
	rig.pointer.panels = [wall]
	var hands: Array[XRControllerTracker] = []
	for hand in [rig.left, rig.right]:
		var tracker := XRControllerTracker.new()
		tracker.name = hand.tracker
		XRServer.add_tracker(tracker)
		hands.append(tracker)
	var put := func(n: int, place: Vector3) -> void:
		var local := rig.left.get_parent_node_3d().global_transform.affine_inverse() * place
		hands[n].set_pose(rig.left.pose, Transform3D(Basis.IDENTITY, local), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		rig._update_widen()
	var middle := wall.global_position
	put.call(0, middle)
	put.call(1, middle + Vector3.RIGHT * 0.4)
	rig._on_button("grip_click", rig.left)
	check.call("a hand takes the big wall", wall.is_held_by(rig.left))
	rig._on_button("grip_click", rig.right)
	check.call("the second hand does not take the world", not rig._grab[&"right"] and rig._widen.get("hand") == rig.right)
	put.call(1, middle + Vector3.RIGHT * 0.6)
	check.call("hands apart make it bigger", is_equal_approx(wall.grow, 1.5) and is_equal_approx(wall.scale.x, 1.5))
	rig._on_release("grip_click", rig.right)
	put.call(1, middle + Vector3.RIGHT * 0.9)
	check.call("without the second hand it stays so", is_equal_approx(wall.grow, 1.5))
	hands[1].set_input(&"primary", Vector2(0.0, -1.0))
	rig._update_sticks(0.2)
	check.call("the stick makes it smaller", wall.grow < 1.45)
	wall.resize(100.0)
	var most := wall.grow
	check.call("there is a biggest size", most <= Panel3D.MOST and most > 1.5)
	rig._on_release("grip_click", rig.left)
	check.call("letting go gives sharp letters", wall._holder == null and wall.view.size.x == int(wall.pixels.x * clampf(most, 1.0, 2.0)))
	wall.resize(0.5)
	check.call("nobody holds it, nothing happens", wall.grow == most)
	var tab: Button = main.wall_view._tabs[WallView.Tab.OLD]
	wall.point_at(tab.get_global_rect().get_center())
	wall.press(true)
	wall.press(false)
	check.call("buttons on a big wall still work", main.wall_view.tab == WallView.Tab.OLD)
	var again := Settings.new()
	again.load_file()
	check.call("the size is kept for next time", is_equal_approx(again.panel_sizes.get("wall"), most))
	rig._on_button("grip_click", rig.left)
	check.call("the wall can be taken again", wall.is_held_by(rig.left))
	wall.resize(1.0 / wall.grow)
	hands[1].set_input(&"primary", Vector2(0.0, 0.3))
	rig._update_sticks(0.2)
	check.call("a thumb that rests on the stick changes nothing", is_equal_approx(wall.grow, 1.0))
	rig._on_button("grip_click", rig.right)
	wall._drop()
	rig._update_touch(0.01, true)
	check.call("a panel that closes leaves both hands", rig._carry.is_empty() and rig._widen.is_empty())
	rig._on_release("grip_click", rig.right)
	rig._on_release("grip_click", rig.left)
	main._place_wall()
	rig.pointer.panels = []
	for tracker in hands:
		XRServer.remove_tracker(tracker)


## Small files here, so it has to go round a few times.
static func journal(check: Callable) -> void:
	var made := Journal.new()
	made._folder = "user://logtest"
	made._limit = 2000
	made.open()
	for n in 400:
		made.write("ACTION", "number %d" % n)
	made.write("ACTION", "a\nname")
	for n in 50:
		made.write("ERROR", "the same")
	for n in 300:
		made.write("ERROR", "flood %d" % n)
	made.write("ACTION", "after the flood")
	made.close()
	var files := DirAccess.get_files_at(made._folder)
	check.call("never more than five log files", files.size() == Journal.FILES)
	var sizes: Array = Array(files).map(func(one: String) -> int: return FileAccess.get_file_as_bytes(made._folder.path_join(one)).size())
	check.call("and none is too big", sizes.max() < 2100)
	var all := FileAccess.get_file_as_string(made._path(1)) + FileAccess.get_file_as_string(made._path(0))
	check.call("the newest is in it, a new line in a name is not", all.contains("number 399") and all.contains("ACTION a name"))
	check.call("the same again is counted", all.count("the same") == 1 and all.contains("times more"))
	check.call("only you can read it", FileAccess.get_unix_permissions(made._path(0)) == 384)
	check.call("a flood of errors stops, an action still comes", all.count("flood ") < 60 and all.contains("after the flood"))
	for one in files:
		DirAccess.remove_absolute(made._folder.path_join(one))
	DirAccess.remove_absolute(made._folder)
	push_warning("test of the log")
	var real := FileAccess.get_file_as_string(Journal.FOLDER.path_join(Journal.NAME + ".log"))
	check.call("the app writes what happens", real.contains("START FrameDiskHaven") and real.contains("ACTION scan finished") and real.contains("ACTION card of ") and real.contains("WARNING test of the log"))


## Whatever you look at, what opens has to be in view, with its Close button.
static func arrive(main: Node, id: int, check: Callable) -> void:
	var rig: DesktopRig = main.desktop_rig
	var card: Panel3D = main.info
	var eye := rig.camera
	for way: Vector2 in [Vector2(-0.2, 0.0), Vector2(-0.1, 1.2), Vector2(-0.1, 3.0), Vector2(-0.9, 0.4)]:
		for size: float in [1.0, 2.5]:
			var how := " (look %.1f %.1f, size %.1f)" % [way.x, way.y, size]
			rig.look(way.x, way.y)
			card.grow = size
			main.viewer.grow = size
			main._select(id)
			check.call("the card comes in view" + how, _in_view(eye, card))
			main._view_file(main.info_view.path)
			check.call("the viewer too" + how, _in_view(eye, main.viewer) and not main.info.visible or main.info._open != null)
			main._select(id)
			check.call("a next card closes the viewer" + how, main.viewer._open != null or not main.viewer.visible)
			main._close_info()
	rig.look(-0.1, 2.6)
	if main.wall_view.open:
		main._toggle_wall()
	main._press_wall()
	check.call("the wall comes to where you look", _in_view(eye, main.wall))
	check.call("on the left, not in the middle", eye.to_local(main.wall.global_position).x < -0.2)
	main._toggle_wall()
	var was: float = main.wall.grow
	main.wall.grow = 1.5
	main._press_wall()
	check.call("a bigger wall too, and all of it is on the screen", main.wall.fits_screen() and eye.to_local(main.wall.global_position).x < -0.2)
	main.wall.grow = was
	main._reset_view()
	check.call("reset the view turns you to the front", is_equal_approx(eye.rotation.y, 0.0) and is_equal_approx(eye.rotation.x, DesktopRig.PITCH))
	card.grow = 1.0
	main.viewer.grow = 1.0


## The middle and the upper right corner, where Close is.
static func _in_view(eye: Camera3D, panel: Panel3D) -> bool:
	return [Vector2.ZERO, Vector2(0.44, 0.46)].all(func(spot: Vector2) -> bool:
		return eye.is_position_in_frustum(panel.global_transform * Vector3(spot.x * panel.size_m.x, spot.y * panel.size_m.y, 0.0)))
