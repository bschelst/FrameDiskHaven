# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
extends Node
## Tests the normal controller on the flat screen, with made up buttons. Starts with --padtest=/folder/to/look/at.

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


func _frames(count: int = 3) -> void:
	for n in count:
		await get_tree().process_frame


func _button(which: JoyButton, down: bool, device: int = 0) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = which
	event.pressed = down
	Input.parse_input_event(event)
	await _frames()


func _tap(which: JoyButton) -> void:
	await _button(which, true)
	await _button(which, false)


func _axis(which: JoyAxis, value: float, device: int = 0) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)
	await _frames()


## Turns the camera until this point is in the middle of the screen.
func _aim_at(point: Vector3) -> void:
	var rig: DesktopRig = main.desktop_rig
	var way := (point - rig.camera.global_position).normalized()
	rig.look(asin(way.y), atan2(-way.x, -way.z))
	await _frames()


func _run() -> void:
	_check("scan finishes", await _until(func() -> bool: return main.haven.has_tree() and not main.haven.is_scanning()))
	await _until(func() -> bool: return main.city.focus == 0 and not main.city.is_entering())
	await _test_sticks()
	await _test_zoom()
	await _test_choose()
	await _test_buttons()
	await _test_panel()
	await _test_help()
	await _test_lost()
	print("SELFTEST %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
	get_tree().quit(1 if _failed else 0)


func _test_sticks() -> void:
	var rig: DesktopRig = main.desktop_rig
	var world: Node3D = main.world
	_check("without a controller there is no cross", not rig.pad.in_use and not rig.pad.help.visible)
	var place := world.global_position
	await _axis(JOY_AXIS_LEFT_Y, -0.1)
	_check("a stick that lies still does nothing", world.global_position == place and not rig.pad.in_use)
	rig.look(0.0, 0.0)
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	_check("left stick up goes ahead", world.global_position.z > place.z + 0.001 and rig.pad.in_use and rig.pad.help.visible)
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	place = world.global_position
	await _axis(JOY_AXIS_LEFT_X, 1.0)
	_check("left stick right goes right", world.global_position.x < place.x - 0.001)
	await _axis(JOY_AXIS_LEFT_X, 0.0)
	place = world.global_position
	await _frames()
	_check("and it stops", world.global_position == place)
	await _button(JOY_BUTTON_RIGHT_SHOULDER, true)
	_check("R1 goes up", world.global_position.y < place.y)
	await _button(JOY_BUTTON_RIGHT_SHOULDER, false)
	place = world.global_position
	await _button(JOY_BUTTON_LEFT_SHOULDER, true)
	_check("L1 goes down", world.global_position.y > place.y)
	await _button(JOY_BUTTON_LEFT_SHOULDER, false)
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	_check("right stick right turns right", rig.camera.rotation.y < -0.001)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	var pitch := rig.camera.rotation.x
	await _axis(JOY_AXIS_RIGHT_Y, -1.0)
	_check("right stick up looks up", rig.camera.rotation.x > pitch)
	await _axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _axis(JOY_AXIS_RIGHT_X, -1.0, 1)
	var yaw := rig.camera.rotation.y
	await _frames()
	_check("a second controller works too", rig.camera.rotation.y > yaw)
	await _axis(JOY_AXIS_RIGHT_X, 0.0, 1)
	place = world.global_position
	await _tap(JOY_BUTTON_RIGHT_STICK)
	_check("right stick pressed puts everything back", world.global_position == main.WORLD_HOME and is_equal_approx(rig.camera.rotation.x, DesktopRig.PITCH) and is_zero_approx(rig.camera.rotation.y))


func _test_zoom() -> void:
	var world: Node3D = main.world
	await _aim_at(main.desktop_rig.camera.global_position + Vector3(0.0, 1.0, 1.0))
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_check("R2 makes it bigger", world.scale.x > 1.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var size := world.scale.x
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_check("L2 makes it smaller", world.scale.x < size)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _tap(JOY_BUTTON_RIGHT_STICK)


func _test_choose() -> void:
	var docs: int = main.haven.find(folder.path_join("docs").to_utf8_buffer())
	main._enter(docs)
	await _until(func() -> bool: return main.city.focus == docs and not main.city.is_entering())
	var file: int = main.haven.find(folder.path_join("docs/new.iso").to_utf8_buffer())
	await _aim_at(main.city.anchor_of(file) + Vector3.DOWN * 0.01)
	_check("the cross is on a block", main._pointer._hit.get("id", -1) == file)
	await _tap(JOY_BUTTON_A)
	_check("A opens it", main.info.visible and main.info_view.id == file)
	await _tap(JOY_BUTTON_B)
	_check("B closes the card", await _until(func() -> bool: return not main.info.visible) and main.city.focus == docs)
	await _tap(JOY_BUTTON_B)
	_check("B again goes to the parent folder", main.city.focus == 0)
	await _until(func() -> bool: return not main.city.is_entering())
	await _tap(JOY_BUTTON_DPAD_LEFT)
	_check("D-pad left goes back", main.city.focus == docs)
	await _until(func() -> bool: return not main.city.is_entering())


func _test_buttons() -> void:
	main.desktop_rig.look(1.2, 2.5)
	await _frames()
	var open: bool = main.wall_view.open
	await _tap(JOY_BUTTON_X)
	_check("X switches the wall", main.wall_view.open != open)
	await _tap(JOY_BUTTON_X)
	_check("and back", main.wall_view.open == open)
	var saved: bool = main.settings.bookmarks.has(main._focus_path)
	await _tap(JOY_BUTTON_BACK)
	_check("View makes a bookmark", main.settings.bookmarks.has(main._focus_path) != saved)
	await _tap(JOY_BUTTON_BACK)
	var pictures: bool = main.settings.gallery
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	_check("D-pad right switches the pictures", main.settings.gallery != pictures)
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_Y)
	_check("Y steps inside", main.inside.active)
	await _until(func() -> bool: return not main.inside.is_moving())
	await _tap(JOY_BUTTON_B)
	_check("B steps out", not main.inside.active)
	await _until(func() -> bool: return not main.inside.is_moving())
	await _tap(JOY_BUTTON_DPAD_UP)
	_check("D-pad up dives", await _until(func() -> bool: return main.dive.active and not main.dive.is_moving()))
	await _tap(JOY_BUTTON_B)
	_check("B comes up", await _until(func() -> bool: return not main.dive.active and not main.dive.is_moving()))
	main.desktop_rig.look(1.2, 2.5)
	await _frames()
	await _tap(JOY_BUTTON_DPAD_DOWN)
	_check("D-pad down goes to the start folder", main.city.focus == 0)
	await _until(func() -> bool: return not main.city.is_entering())


func _test_panel() -> void:
	var wall: Panel3D = main.wall
	if not main.wall_view.open:
		await _tap(JOY_BUTTON_X)
	await _until(func() -> bool: return wall.visible and wall._open == null)
	await _aim_at(wall.global_position)
	_check("the cross is on the wall", main._pointer.panel_ahead() == wall)
	var size: float = main.world.scale.x
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check("there R2 scrolls and does not zoom", main.world.scale.x == size)
	await _tap(JOY_BUTTON_DPAD_UP)
	_check("and D-pad up does not dive", not main.dive.active and not main.dive.is_moving())
	var button := _find_button(main.wall_view, "Files")
	if button == null:
		_check("there is a button for the files", false)
		return
	var at := button.get_global_rect().get_center() / Vector2(wall.view.size) - Vector2(0.5, 0.5)
	await _aim_at(wall.global_transform * Vector3(at.x * wall.size_m.x, -at.y * wall.size_m.y, 0.0))
	await _tap(JOY_BUTTON_A)
	_check("A presses a button on it", main.wall_view.tab == WallView.Tab.FILES)


func _find_button(from: Node, text: String) -> Button:
	for one: Node in from.find_children("*", "Button", true, false):
		if (one as Button).text == text:
			return one
	return null


func _test_help() -> void:
	var help: PadHelp = main.desktop_rig.pad.help
	await _tap(JOY_BUTTON_START)
	_check("Menu shows the list", help.open and help._sheet.visible)
	var open: bool = main.wall_view.open
	var yaw: float = main.desktop_rig.camera.rotation.y
	await _tap(JOY_BUTTON_X)
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	_check("nothing happens behind it", main.wall_view.open == open and main.desktop_rig.camera.rotation.y == yaw)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _tap(JOY_BUTTON_B)
	_check("B closes it", not help.open)
	_check("other names for a PlayStation controller", PadHelp._is_sony("PS5 Controller") and not PadHelp._is_sony("Xbox Controller"))


func _test_lost() -> void:
	var rig: DesktopRig = main.desktop_rig
	await _axis(JOY_AXIS_LEFT_Y, -1.0)
	Input.joy_connection_changed.emit(0, false)
	var place: Vector3 = main.world.global_position
	await _frames()
	_check("a controller that is gone does not keep flying", main.world.global_position == place)
	await _tap(JOY_BUTTON_LEFT_STICK)
	_check("it comes back with the first button", rig.pad.in_use)
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(1.0, 0.0)
	Input.parse_input_event(mouse)
	await _frames()
	_check("a mouse that trembles does not count", rig.pad.in_use)
	rig.look(1.2, 2.5)
	await _frames()
	await _button(JOY_BUTTON_A, true)
	await _slide(30.0)
	_check("not while you hold A", rig.pad.in_use)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var clicks := [0]
	var count := func(_hit: Dictionary) -> void: clicks[0] += 1
	main._pointer.selected.connect(count)
	Input.parse_input_event(click)
	await _frames()
	main._pointer.selected.disconnect(count)
	_check("and a click does nothing then", rig.pad.in_use and clicks[0] == 0)
	await _button(JOY_BUTTON_A, false)
	await _axis(JOY_AXIS_LEFT_Y, -0.25)
	for n in 4:
		await _slide(2.0)
	_check("a slow mouse takes over again", not rig.pad.in_use and not rig.pad.help.visible)
	await _axis(JOY_AXIS_LEFT_Y, -0.3)
	place = main.world.global_position
	await _frames()
	_check("a stick that drifts does nothing while you use the mouse", main.world.global_position == place)
	await _axis(JOY_AXIS_LEFT_Y, 0.0)
	var presses := [0]
	main._pointer.selected.connect(func(_hit: Dictionary) -> void: presses[0] += 1)
	rig.look(1.2, 2.5)
	await _tap(JOY_BUTTON_A)
	_check("the first A only shows the cross", rig.pad.in_use and presses[0] == 0)
	await _tap(JOY_BUTTON_A)
	_check("the next one counts", presses[0] == 1)


func _slide(way: float) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(way, 0.0)
	Input.parse_input_event(mouse)
	await _frames()
