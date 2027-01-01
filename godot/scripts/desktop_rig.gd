# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name DesktopRig
extends Node3D
## Mouse and keyboard, for a normal screen. Uses the same world, panels and pointer as VR.

signal go_up
signal go_back
signal go_start
signal toggle_wall
signal reset_view
signal step_in
signal dive
signal typed(event: InputEventKey)

const SPEED := 2.4

var world: Node3D
var pointer := Pointer.new()
var camera := Camera3D.new()
var typing := false
var most_scale := XrRig.MAX_SCALE
var faster := 1.0
var may_stretch := true

var _yaw := 0.0
var _pitch := -0.20
var _looking := false
var _last_ratio := 0.0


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


func look(pitch: float, yaw: float) -> void:
	_pitch = pitch
	_yaw = yaw
	camera.rotation = Vector3(_pitch, _yaw, 0.0)


func update(delta: float) -> void:
	if not typing:
		_fly(delta)
	var along := camera.project_ray_normal(get_viewport().get_mouse_position())
	if absf(along.dot(Vector3.UP)) < 0.999:
		pointer.global_basis = Basis.looking_at(along)
	pointer.update()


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


func _fly(delta: float) -> void:
	var ahead := Input.get_axis(&"ui_down", &"ui_up") + float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var side := Input.get_axis(&"ui_left", &"ui_right") + float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var lift := float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	if ahead == 0.0 and side == 0.0 and lift == 0.0:
		return
	var fast := 3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	var way := camera.global_basis * Vector3(side, 0.0, -ahead) + Vector3.UP * lift
	world.global_position -= way.limit_length(1.0) * SPEED * faster * fast * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_on_mouse(event as InputEventMouseButton)
	elif event is InputEventMouseMotion and _looking:
		var move := (event as InputEventMouseMotion).relative * 0.0035
		look(clampf(_pitch - move.y, -1.5, 1.5), _yaw - move.x)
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
				_zoom(1.1 if up else 1.0 / 1.1)


func _zoom(factor: float) -> void:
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
				get_tree().quit()
