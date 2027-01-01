# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name OpenBlock
extends Node3D
## One file block that can open: hollow, a lid on a hinge, and what is in it floats out.

const LID_ANGLE := 2.05
const LID_THICK := 0.09
const NOTHING_KNOWN := 6.0
const FILM_BIGGER := 2.0

var id := -1
var folder := -1
var index := -1
## 0 is closed, 1 is open.
var amount := 0.0

var _shell := MultiMeshInstance3D.new()
var _inside := MeshInstance3D.new()
var _lid := MeshInstance3D.new()
var _content := MeshInstance3D.new()
var _look := ShaderMaterial.new()
var _content_look := ShaderMaterial.new()
var _wide := 0.1
var _high := 0.1
var _shape := Vector2.ONE
var _texture: ImageTexture
# a film may be bigger than a photo
var _bigger := 1.0
var _motion: Tween
# somebody has the content in the hand now
var _lent := false


## `data` is what the block has in the big mesh: class and icon, new, height.
func setup(wide: float, high: float, data: Color, sides: Mesh, material: Material, away: Vector3) -> void:
	_wide = maxf(wide, 0.001)
	_high = maxf(high, 0.001)
	var kinds := roundi(data.r)
	var tint := Palette.shader_colours()[clampi(kinds % 16, 0, 8)]
	var icon := float(kinds >> 4)
	# the same outside as all the others, only without a top
	var one := MultiMesh.new()
	one.transform_format = MultiMesh.TRANSFORM_3D
	one.use_custom_data = true
	one.mesh = sides
	one.instance_count = 1
	one.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(_wide, _high, _wide)), Vector3.ZERO))
	one.set_instance_custom_data(0, Color(data.r, 0.0, data.b, 1.0))
	_shell.multimesh = one
	_shell.material_override = material
	add_child(_shell)

	_look.shader = preload("res://shaders/open_block.gdshader")
	_look.set_shader_parameter("tint", tint)
	_look.set_shader_parameter("icon", icon)
	_look.set_shader_parameter("icons", preload("res://textures/icons.png"))
	# the hinge is on the side away from you
	var turn := 0.0
	if absf(away.x) > absf(away.z):
		turn = -signf(away.x) * PI * 0.5
	elif away.z > 0.0:
		turn = PI
	var frame := Node3D.new()
	frame.rotation.y = turn
	add_child(frame)
	_inside.mesh = _make_inside(minf(_high * 0.92, _wide * 1.3))
	_inside.material_override = _look
	frame.add_child(_inside)
	_lid.mesh = _make_lid()
	_lid.material_override = _look
	_lid.position = Vector3(0.0, _high, -_wide * 0.5)
	frame.add_child(_lid)

	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_content.mesh = quad
	_content.extra_cull_margin = _wide * 3.0
	_content_look.shader = preload("res://shaders/content.gdshader")
	_content_look.render_priority = 4
	_content_look.set_shader_parameter("tint", tint)
	_content_look.set_shader_parameter("icon", icon if icon > 0.5 else NOTHING_KNOWN)
	_content_look.set_shader_parameter("icons", preload("res://textures/icons.png"))
	_content.material_override = _content_look
	add_child(_content)
	set_amount(0.0)


## A picture file shows itself instead of an icon.
func show_picture(picture: Image) -> void:
	if picture == null or picture.is_empty():
		return
	_texture = ImageTexture.create_from_image(picture)
	_content_look.set_shader_parameter("picture", _texture)
	_content_look.set_shader_parameter("has_picture", 1.0)
	var ratio := float(picture.get_width()) / picture.get_height()
	_shape = Vector2(1.7, 1.7 / ratio) if ratio > 1.0 else Vector2(1.7 * ratio, 1.7)
	set_amount(amount)


## The next picture of a video. Twenty times a second, so the texture is used again.
func show_frame(picture: Image) -> void:
	if _texture and Vector2i(_texture.get_size()) == picture.get_size() and _texture.get_format() == picture.get_format():
		_texture.update(picture)
	else:
		show_picture(picture)
	if _bigger != FILM_BIGGER:
		_bigger = FILM_BIGGER
		set_amount(amount)


func set_amount(value: float) -> void:
	amount = clampf(value, 0.0, 1.0)
	# the lid goes first, then the inside comes up
	_lid.rotation.x = -amount * LID_ANGLE
	var out := smoothstep(0.25, 1.0, amount)
	var size := _shape * _bigger * _wide * lerpf(0.35, 0.95, out)
	_content.visible = out > 0.01 and not _lent
	_content.scale = Vector3(maxf(size.x, 0.0001), maxf(size.y, 0.0001), 1.0)
	_content.position = Vector3.UP * (_high + lerpf(-0.5 * _wide, size.y * 0.5 + 0.35 * _wide, out))
	_content_look.set_shader_parameter("shown", out)
	_look.set_shader_parameter("open", amount)


## Does this point touch the lid itself, where it is now? World space, `spare` in the size of the block.
func is_at_lid(point: Vector3, spare: float) -> bool:
	var at := _lid.global_transform.affine_inverse() * point
	return absf(at.x) < _wide * 0.5 + spare and at.y > -spare and at.y < _wide * LID_THICK + spare and at.z > -spare and at.z < _wide + spare


## Is this point on what floats above the block? World space, `spare` in the size of the block.
func is_at_content(point: Vector3, spare: float) -> bool:
	var eye := get_viewport().get_camera_3d()
	if eye == null or _lent or not _content.visible:
		return false
	# it always looks at you, so it is flat in that direction
	var back := global_transform.affine_inverse()
	var away := back * point - _content.position
	var to_eye := back * eye.global_position - _content.position
	to_eye = Vector3(to_eye.x, 0.0, to_eye.z).normalized()
	var aside := absf(away.dot(to_eye.cross(Vector3.UP)))
	return absf(away.dot(to_eye)) < spare and aside < _content.scale.x * 0.5 + spare and absf(away.y) < _content.scale.y * 0.5 + spare


func lend_content(out: bool) -> MeshInstance3D:
	_lent = out
	set_amount(amount)
	return _content


func content_place() -> Vector3:
	return _content.global_position


## From the hinge to you, the way an open lid falls.
func lid_way() -> Vector3:
	return (_lid.get_parent_node_3d().global_basis.z).normalized()


## Goes on from where it is. Gives the tween, so you can wait for it.
func move_to(goal: float) -> Tween:
	stop()
	_motion = create_tween()
	var easing := Tween.EASE_OUT if goal > 0.5 else Tween.EASE_IN_OUT
	_motion.tween_method(set_amount, amount, goal, 0.15 + 0.5 * absf(goal - amount)).set_trans(Tween.TRANS_CUBIC).set_ease(easing)
	return _motion


func stop() -> void:
	if _motion:
		_motion.kill()
	_motion = null


## uv2.x tells the shader which part it is: 0 inner wall, 1 floor, 2 rim or lid, 3 top of the lid, 4 under the lid.
func _face(tool: SurfaceTool, corners: Array[Vector3], part: float) -> void:
	var spots: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		tool.set_uv(spots[k])
		tool.set_uv2(Vector2(part, 0.0))
		tool.add_vertex(corners[k])


func _make_inside(deep: float) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer := _wide * 0.5
	var inner := _wide * 0.43
	var floor_at := _high - deep
	var round_trip: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for k in 4:
		var a := round_trip[k]
		var b := round_trip[(k + 1) % 4]
		var top_a := Vector3(a.x * inner, _high, a.y * inner)
		var top_b := Vector3(b.x * inner, _high, b.y * inner)
		_face(tool, [top_a, top_b, Vector3(top_b.x, floor_at, top_b.z), Vector3(top_a.x, floor_at, top_a.z)], 0.0)
		_face(tool, [Vector3(a.x * outer, _high, a.y * outer), Vector3(b.x * outer, _high, b.y * outer), top_b, top_a], 2.0)
	_face(tool, [Vector3(-inner, floor_at, -inner), Vector3(inner, floor_at, -inner), Vector3(inner, floor_at, inner), Vector3(-inner, floor_at, inner)], 1.0)
	return tool.commit()


## The hinge is at zero, the lid lies to +Z.
func _make_lid() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := _wide * 0.5
	var thick := _wide * LID_THICK
	var low: Array[Vector3] = [Vector3(-half, 0, 0), Vector3(half, 0, 0), Vector3(half, 0, _wide), Vector3(-half, 0, _wide)]
	var high: Array[Vector3] = []
	for corner in low:
		high.append(corner + Vector3.UP * thick)
	_face(tool, high, 3.0)
	_face(tool, low, 4.0)
	for k in 4:
		var next := (k + 1) % 4
		_face(tool, [high[k], high[next], low[next], low[k]], 2.0)
	return tool.commit()
