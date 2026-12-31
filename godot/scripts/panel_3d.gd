# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Panel3D
extends MeshInstance3D
## A normal 2D interface on a sheet of light. It is only drawn again when something changed.

var view := SubViewport.new()
var size_m: Vector2
var content: Control
var _material := ShaderMaterial.new()
var _last := Vector2(-1.0, -1.0)
var _down := false
var _open: Tween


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
