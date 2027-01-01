# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Panel3D
extends MeshInstance3D
## A normal 2D interface on a sheet of light. It is only drawn again when something changed.

## The upper edge, where you can take a movable panel with the trigger or the mouse. In pixels.
const BAR := 92.0
const NEAREST := 0.35
const FURTHEST := 3.0

var movable := false
## You put it somewhere yourself, so it stays there.
var moved := false
var kept := Transform3D()
var _holder: Node3D
var _hold := Vector3.ZERO
var view := SubViewport.new()
var size_m: Vector2
var content: Control
var _material := ShaderMaterial.new()
var _last := Vector2(-1.0, -1.0)
var _down := false
var _open: Tween


func _ready() -> void:
	set_process(false)


## Something holds the panel now: a hand, or the line you point with.
func take(by: Node3D) -> bool:
	if not movable or not is_visible_in_tree() or _holder:
		return false
	_holder = by
	# it can be small because it stood in front of a tower
	scale = Vector3.ONE
	_hold = by.global_transform.affine_inverse() * global_position
	set_process(true)
	return true


func is_held_by(who: Node3D) -> bool:
	return _holder == who


## Only the one that holds it can put it down.
func put_down(by: Node3D) -> void:
	if _holder == by:
		_drop()


func _drop() -> void:
	_holder = null
	set_process(false)


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if not is_instance_valid(_holder) or not visible or eye == null:
		_drop()
		return
	var from := eye.global_position
	var way := _holder.global_transform * _hold - from
	# right above or below you there is no good way to turn it
	if way.length() < 0.01 or absf(way.normalized().y) > 0.95:
		return
	moved = true
	look_at_from_position(from + way.normalized() * clampf(way.length(), NEAREST, FURTHEST), from, Vector3.UP, true)
	kept = global_transform


## A panel that you put somewhere yourself goes back there, as long as you can see that place from here.
func keeps_place() -> bool:
	if not moved:
		return false
	var eye := get_viewport().get_camera_3d()
	var way := kept.origin - eye.global_position
	if way.length() > FURTHEST + 0.5 or way.normalized().dot(-eye.global_basis.z) < 0.4:
		return false
	global_transform = kept
	return true


func is_bar(pixel: Vector2) -> bool:
	if not movable or pixel.y > BAR:
		return false
	var close := content.find_child("Close", true, false) as Control
	return close == null or not close.get_global_rect().has_point(pixel)


## Is this place in the room on the sheet, or just in front or behind it?
func is_near(point: Vector3, spare: float) -> bool:
	if not is_visible_in_tree():
		return false
	var at := global_transform.affine_inverse() * point
	return absf(at.z) < spare and absf(at.x) < size_m.x * 0.5 + spare and absf(at.y) < size_m.y * 0.5 + spare


func setup(control: Control, pixels: Vector2i, width_m: float, layer: int = 10) -> void:
	content = control
	size_m = Vector2(width_m, width_m * pixels.y / pixels.x)
	view.size = pixels
	view.transparent_bg = true
	view.disable_3d = true
	view.gui_embed_subwindows = true
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	view.msaa_2d = Viewport.MSAA_DISABLED
	add_child(view)
	view.add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var quad := QuadMesh.new()
	quad.size = size_m
	mesh = quad
	_material.shader = preload("res://shaders/panel.gdshader")
	_material.set_shader_parameter("screen", view.get_texture())
	_material.render_priority = layer
	material_override = _material


func redraw() -> void:
	if visible:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_open(open: bool) -> void:
	if open == visible and _open == null:
		return
	if not open:
		_drop()
	if _open:
		_open.kill()
	visible = true
	redraw()
	_open = create_tween()
	_open.tween_method(_set_show, 0.0 if open else 1.0, 1.0 if open else 0.0, 0.18)
	_open.tween_callback(_finish_open.bind(open))


func _finish_open(open: bool) -> void:
	visible = open
	_open = null


func _set_show(value: float) -> void:
	_material.set_shader_parameter("show", value)


## Distance along the line in world space, or INF.
func hit(origin: Vector3, direction: Vector3) -> Dictionary:
	if not is_visible_in_tree():
		return {}
	var back := global_transform.affine_inverse()
	var from := back * origin
	var along := back.basis * direction
	# from behind the picture is mirrored, there "No" would press "Yes"
	if from.z <= 0.0 or absf(along.z) < 0.00001:
		return {}
	var reach := -from.z / along.z
	var at := from + along * reach
	if reach <= 0.0 or absf(at.x) > size_m.x * 0.5 or absf(at.y) > size_m.y * 0.5:
		return {}
	var point := global_transform * at
	var uv := Vector2(at.x / size_m.x + 0.5, 0.5 - at.y / size_m.y)
	return { "point": point, "distance": origin.distance_to(point), "pixel": uv * Vector2(view.size) }


func point_at(pixel: Vector2) -> void:
	if pixel.distance_squared_to(_last) < 2.0:
		return
	var event := InputEventMouseMotion.new()
	event.position = pixel
	event.global_position = pixel
	event.relative = pixel - _last
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0 as MouseButtonMask
	_last = pixel
	view.push_input(event, true)
	redraw()


func press(down: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = _last
	event.global_position = _last
	event.button_index = button
	event.pressed = down
	if button == MOUSE_BUTTON_LEFT:
		_down = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0 as MouseButtonMask
	view.push_input(event, true)
	redraw()


func leave() -> void:
	if _last.x < 0.0:
		return
	# first away and then up: letting go outside a button is not a click
	point_at(Vector2(-50.0, -50.0))
	if _down:
		press(false)


func type_key(event: InputEventKey) -> void:
	view.push_input(event, true)
	redraw()
