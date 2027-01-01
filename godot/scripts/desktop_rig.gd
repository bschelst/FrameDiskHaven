# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name DesktopRig
extends Node3D
## Mouse, keyboard and a normal controller, for a flat screen. Uses the same world, panels and pointer as VR.

signal go_up
signal go_back
signal go_start
signal toggle_wall
signal reset_view
signal step_in
signal dive
## Close what is open, and with nothing open go one folder up.
signal cancel
## The same, but with nothing open it quits.
signal escape
signal bookmark
signal pictures
signal typed(event: InputEventKey)

const SPEED := 2.4
const PITCH := -0.20
## The text and the cross on the glass are made for this size, and grow with the window.
const DRAWN_FOR := Vector2i(1440, 900)

var world: Node3D
var pointer := Pointer.new()
var camera := Camera3D.new()
var pad := Pad.new()
var typing := false
var most_scale := XrRig.MAX_SCALE
var faster := 1.0
var may_stretch := true
## How many lines high the world is drawn. Less is easier for a small computer.
var sharpness := 2160:
	set(value):
		sharpness = value
		_fit()

var _yaw := 0.0
var _pitch := PITCH
var _looking := false
var _last_ratio := 0.0
var _game_mode := OS.get_environment("XDG_CURRENT_DESKTOP") == "gamescope"
var _since_look := 0.0


func _ready() -> void:
	add_child(camera)
	camera.position.y = 1.65
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 900.0
	camera.current = true
	camera.rotation = Vector3(_pitch, _yaw, 0.0)
	camera.add_child(pointer)
	pointer.show_line = false
	pad.rig = self
	add_child(pad)
	var window := get_window()
	window.content_scale_size = DRAWN_FOR
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.size_changed.connect(_fit)
	_fill_screen()
	_fit()


func look(pitch: float, yaw: float) -> void:
	_pitch = pitch
	_yaw = yaw
	camera.rotation = Vector3(_pitch, _yaw, 0.0)


## In the game mode of Steam there is nothing else on the screen, and a small window only gets stretched.
## Nobody there tells us when you plug in a television, so look now and then.
func _fill_screen() -> void:
	_since_look = 0.0
	if not _game_mode:
		return
	var window := get_window()
	var room := DisplayServer.screen_get_size()
	if room.x > 0 and room.y > 0 and window.size != room:
		window.borderless = true
		window.position = Vector2i.ZERO
		window.size = room


func _fit() -> void:
	if is_inside_tree():
		get_viewport().scaling_3d_scale = scale_for(get_window().size.y, sharpness)


static func scale_for(window_lines: int, wanted: int) -> float:
	return clampf(float(wanted) / maxf(window_lines, 1.0), 0.25, 1.0)


## Right and down are positive, like a mouse.
func turn(way: Vector2) -> void:
	look(clampf(_pitch - way.y, -1.5, 1.5), _yaw - way.x)


func update(delta: float) -> void:
	if not typing:
		_fly_with_keys(delta)
	_since_look += delta
	if _since_look > 1.0:
		_fill_screen()
	pad.update(delta)
	aim()
	pointer.update()


## At the mouse, or with a controller at the middle of the screen.
func aim() -> void:
	if pad.in_use:
		pointer.global_basis = camera.global_basis
		return
	var along := camera.project_ray_normal(get_viewport().get_mouse_position())
	if absf(along.dot(Vector3.UP)) < 0.999:
		pointer.global_basis = Basis.looking_at(along)


## Puts a panel in the bottom right corner of the window, whatever its shape is.
func dock(panel: Panel3D) -> void:
	var room := get_viewport().get_visible_rect().size
	var ratio := room.x / maxf(room.y, 1.0)
	if is_equal_approx(ratio, _last_ratio):
		return
	_last_ratio = ratio
	var half := tan(deg_to_rad(camera.fov * 0.5))
	var size := panel.size_m * panel.scale.x * 0.5
	panel.position = Vector3(half * ratio - size.x - 0.03, -half + size.y + 0.03, -1.0)


## The arrows are asked as keys: the ui_ actions listen to a controller too, and that one has its own way.
func _fly_with_keys(delta: float) -> void:
	var ahead := _keys(KEY_W, KEY_UP) - _keys(KEY_S, KEY_DOWN)
	var side := _keys(KEY_D, KEY_RIGHT) - _keys(KEY_A, KEY_LEFT)
	var lift := _keys(KEY_E, KEY_E) - _keys(KEY_Q, KEY_Q)
	fly(side, ahead, lift, Input.is_key_pressed(KEY_SHIFT), delta)


func _keys(one: Key, other: Key) -> float:
	return float(Input.is_physical_key_pressed(one) or Input.is_physical_key_pressed(other))


func fly(side: float, ahead: float, lift: float, fast: bool, delta: float) -> void:
	if side == 0.0 and ahead == 0.0 and lift == 0.0:
		return
	var way := camera.global_basis * Vector3(side, 0.0, -ahead) + Vector3.UP * lift
	world.global_position -= way.limit_length(1.0) * SPEED * faster * (3.0 if fast else 1.0) * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_on_mouse(event as InputEventMouseButton)
	elif event is InputEventMouseMotion and _looking:
		# real pixels of the mouse, else a big screen turns slower
		turn((event as InputEventMouseMotion).screen_relative * 0.0035)
	elif event is InputEventKey and (event as InputEventKey).pressed:
		_on_key(event as InputEventKey)


func _on_mouse(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if event.pressed:
				pointer.press()
			else:
				pointer.release()
		MOUSE_BUTTON_RIGHT:
			_looking = event.pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var up := event.button_index == MOUSE_BUTTON_WHEEL_UP
			if event.pressed and not pointer.wheel(up):
				zoom(1.1 if up else 1.0 / 1.1)


func zoom(factor: float) -> void:
	if not may_stretch:
		return
	var size := world.scale.x
	factor = clampf(size * factor, XrRig.MIN_SCALE, maxf(most_scale, size)) / size
	var middle := camera.global_position + Vector3(0.0, -0.9, 0.0) - camera.global_basis.z * 2.0
	world.global_position = middle + (world.global_position - middle) * factor
	world.scale *= factor


func _on_key(event: InputEventKey) -> void:
	if event.keycode == KEY_TAB:
		if not event.echo:
			toggle_wall.emit()
	elif event.keycode == KEY_F11:
		if not event.echo and not _game_mode:
			var full := get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN
	elif typing:
		typed.emit(event)
	elif not event.echo:
		match event.keycode:
			KEY_BACKSPACE:
				go_up.emit()
			KEY_B:
				go_back.emit()
			KEY_HOME:
				go_start.emit()
			KEY_R:
				reset_view.emit()
			KEY_F:
				step_in.emit()
			KEY_V:
				dive.emit()
			KEY_ESCAPE:
				escape.emit()
