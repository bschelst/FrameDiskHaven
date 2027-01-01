# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Panel3D
extends MeshInstance3D
## A normal 2D interface on a sheet of light. It is only drawn again when something changed.

## You let go and it has another size now.
signal resized

## The upper edge, where you can take a movable panel with the trigger or the mouse. In pixels.
const BAR := 92.0
const NEAREST := 0.35
const FURTHEST := 3.0
## How small and how big you can make it, and how much bigger it gets in a second.
const LEAST := 0.5
const MOST := 2.5
const PER_SECOND := 2.0
const STEP := 1.15
## Lower than this it is not a card any more. In pixels.
const LOWEST := 240

var movable := false
## The size that you chose yourself, 1 is how it was made.
var grow := 1.0:
	set(value):
		grow = clampf(value, LEAST, MOST) if is_finite(value) else 1.0
		scale = Vector3.ONE * grow
## You put it somewhere yourself, so it stays there.
var moved := false
var kept := Transform3D()
var _holder: Node3D
var _grow_before := 1.0
var _hold := Vector3.ZERO
var view := SubViewport.new()
var size_m: Vector2
## So big the interface thinks it is. The picture itself can have more.
var pixels: Vector2i
## The most that it can be.
var most_pixels: Vector2i
var content: Control
## The higher one is drawn over the other, also when it is further away.
var layer := 0
var _in_front := false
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
	scale = Vector3.ONE * grow
	_grow_before = grow
	_hold = by.global_transform.affine_inverse() * global_position
	set_process(true)
	return true


func is_held() -> bool:
	return _holder != null


func is_held_by(who: Node3D) -> bool:
	return _holder == who


## Only the one that holds it can put it down.
func put_down(by: Node3D) -> void:
	if _holder == by:
		_drop()


func _drop() -> void:
	if _holder and not is_equal_approx(grow, _grow_before):
		sharpen()
		resized.emit()
	_holder = null
	set_process(false)


## Only while something holds it, so it never happens by accident.
func resize(factor: float) -> void:
	if _holder and factor > 0.0:
		grow = _in_view(grow * factor)


## So big it can be at this distance before its buttons leave a flat screen. In a headset you just turn your head.
func most_at(away: float) -> float:
	if not _in_front:
		return MOST
	var eye := get_viewport().get_camera_3d()
	var room := get_viewport().get_visible_rect().size
	var high := 2.0 * tan(deg_to_rad(eye.fov * 0.5)) * away * 0.95
	var wide := high * room.x / maxf(room.y, 1.0)
	return clampf(minf(high * most_pixels.x / most_pixels.y, wide) / size_m.x, LEAST, MOST)


## Moves a place, as the camera sees it, so far that its edges stay on a flat screen.
func on_screen(at: Vector3, size: float) -> Vector3:
	if not _in_front:
		return at
	var eye := get_viewport().get_camera_3d()
	var room := get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(eye.fov * 0.5)) * absf(at.z) * 0.92
	var side := maxf(half * room.x / maxf(room.y, 1.0) - size_m.x * size * 0.5, 0.0)
	var up := maxf(half - size_m.x * most_pixels.y / most_pixels.x * size * 0.5, 0.0)
	return Vector3(clampf(at.x, -side, side), clampf(at.y, -up, up), at.z)


## All corners on the flat screen. In the headset you just turn your head.
func fits_screen() -> bool:
	var eye := get_viewport().get_camera_3d()
	return not _in_front or [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)].all(func(spot: Vector2) -> bool:
		return eye.is_position_in_frustum(global_transform * Vector3(spot.x * size_m.x, spot.y * size_m.y, 0.0)))


func _in_view(wanted: float) -> float:
	if wanted <= grow:
		return wanted
	return maxf(grow, minf(wanted, most_at(global_position.distance_to(get_viewport().get_camera_3d().global_position))))


## As high as what is on it, up to how it was made. Then it has to scroll.
func fit(height: int) -> void:
	height = clampi(height, LOWEST, most_pixels.y)
	if height == pixels.y:
		return
	pixels.y = height
	size_m.y = size_m.x * pixels.y / pixels.x
	(mesh as QuadMesh).size = size_m
	view.size_2d_override = pixels
	sharpen()


## One press on a button. The button stays under your finger, so you can press again.
func step(up: bool) -> void:
	if _holder:
		return
	var at := Vector3((_last.x / pixels.x - 0.5) * size_m.x, (0.5 - _last.y / pixels.y) * size_m.y, 0.0)
	var spot := global_transform * at
	# it can be smaller for now because it stands in front of a tower
	var part := scale.x / grow
	grow = _in_view(grow * (STEP if up else 1.0 / STEP))
	scale *= part
	global_position += spot - global_transform * at
	kept = global_transform
	sharpen()
	resized.emit()


func listen_to_sizer() -> void:
	var smaller := content.find_child("Smaller", true, false) as Button
	var bigger := content.find_child("Bigger", true, false) as Button
	# later, the panel is still busy with the press itself
	smaller.pressed.connect(step.bind(false), CONNECT_DEFERRED)
	bigger.pressed.connect(step.bind(true), CONNECT_DEFERRED)


## A bigger panel gets more pixels, else the letters become soft.
func sharpen() -> void:
	view.size = Vector2i(Vector2(pixels) * clampf(grow, 1.0, 2.0))
	redraw()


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
	return not content.find_children("*", "BaseButton", true, false).any(func(one: Control) -> bool:
		return one.is_visible_in_tree() and one.get_global_rect().has_point(pixel))


## Is this place in the room on the sheet, or just in front or behind it?
func is_near(point: Vector3, spare: float) -> bool:
	if not is_visible_in_tree():
		return false
	var at := global_transform.affine_inverse() * point
	return absf(at.z) < spare and absf(at.x) < size_m.x * 0.5 + spare and absf(at.y) < size_m.y * 0.5 + spare


func setup(control: Control, resolution: Vector2i, width_m: float, on_layer: int = 10) -> void:
	layer = on_layer
	content = control
	pixels = resolution
	most_pixels = resolution
	size_m = Vector2(width_m, width_m * pixels.y / pixels.x)
	view.size = pixels
	view.size_2d_override = pixels
	view.size_2d_override_stretch = true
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


## On a flat screen nothing in the world may stand before a panel. In a headset that hurts your eyes.
func stay_in_front() -> void:
	_in_front = true
	var shader := Shader.new()
	shader.code = _material.shader.code.replace("depth_draw_never", "depth_draw_never, depth_test_disabled")
	_material.shader = shader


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
	return { "point": point, "distance": origin.distance_to(point), "pixel": uv * Vector2(pixels) }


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
