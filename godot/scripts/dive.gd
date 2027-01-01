# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Dive
extends Node
## Takes you under the sea and up again. The sea comes up to you, your room stays where it is.

## Your eyes go through the water now, one way or the other.
signal changed(under: bool)

const SECONDS := 3.6
## The moment in the movement where the water closes above you.
const SWITCH := 0.42
const SINK := 5.0
const JUMP_SECONDS := 0.3
const FASTER := 1.5
const FURTHEST := 36.0
const HEAD_ROOM := 0.9

var world: Node3D
var harbour: Harbour
var deep: Deep
## XrRig or DesktopRig, both have the same names for this.
var rig: Node3D
var active := false

var _home := Transform3D.IDENTITY
var _motion: Tween
var _veil := MeshInstance3D.new()
var _veil_look := ShaderMaterial.new()


func setup(camera: Camera3D) -> void:
	var quad := QuadMesh.new()
	quad.custom_aabb = AABB(Vector3.ONE * -50.0, Vector3.ONE * 100.0)
	_veil.mesh = quad
	_veil_look.shader = preload("res://shaders/veil.gdshader")
	_veil_look.render_priority = 110
	_veil.material_override = _veil_look
	_veil.visible = false
	camera.add_child(_veil)


func is_moving() -> bool:
	return _motion != null and _motion.is_running()


## home is where the city has to be when you come up again.
func go_down(home: Transform3D, smooth: bool) -> bool:
	if active or is_moving():
		return false
	_home = home
	_start(smooth, true)
	return true


func come_up(smooth: bool) -> bool:
	if not smooth and is_moving():
		_motion.kill()
		if not active:
			_finish(false)
			return true
	if not active or is_moving():
		return false
	_start(smooth, false)
	return true


func _start(smooth: bool, down: bool) -> void:
	if not smooth:
		_switch(down)
		_finish(down)
		return
	var from := 0.0 if down else 1.0
	_motion = create_tween()
	# the offset of the world when it begins, so a city that you pulled up does not jump
	var begin := world.global_position.y - _home.origin.y if down else 0.0
	_motion.tween_method(_move.bind(down, begin, deep.position.y), from, 1.0 - from, SECONDS)
	_motion.finished.connect(_finish.bind(down))


## To another place under water. You see nothing for a moment, so nobody gets sick of it.
func jump(to: Transform3D) -> void:
	if not active or is_moving():
		return
	_motion = create_tween()
	_motion.tween_method(_show_veil, 0.0, 1.0, JUMP_SECONDS)
	_motion.tween_callback(func() -> void: deep.transform = to)
	_motion.tween_method(_show_veil, 1.0, 0.0, JUMP_SECONDS)


## 0 is above the water, 1 is on the bottom.
func _move(part: float, down: bool, begin: float, from_deep: float) -> void:
	if part < SWITCH:
		if not down and active:
			_switch(false)
		var eye := rig.get_viewport().get_camera_3d().global_position.y
		var way := smoothstep(0.0, SWITCH, part)
		harbour.lift(way * way * (eye + Harbour.SEA_DEEP - 0.8))
		world.global_transform = _home.translated(Vector3.UP * maxf(harbour.position.y, begin * (1.0 - way)))
	else:
		if down and not active:
			_switch(true)
		var sunk := (part - SWITCH) / (1.0 - SWITCH)
		sunk = 1.0 - pow(1.0 - sunk, 3.0)
		# going up is always up, also when you swam nearly to the surface yourself
		var top := -SINK if down else minf(-SINK, from_deep - 1.0)
		deep.position.y = lerpf(top, 0.0 if down else from_deep, sunk)
	_show_veil(smoothstep(0.20, SWITCH - 0.02, part) * (1.0 - smoothstep(SWITCH + 0.03, SWITCH + 0.26, part)))


func _switch(under: bool) -> void:
	active = under
	world.visible = not under
	harbour.visible = not under
	if under:
		deep.transform = Transform3D.IDENTITY
		deep.open()
	else:
		deep.close()
	rig.world = deep if under else world
	rig.may_stretch = not under
	rig.faster = FASTER if under else 1.0
	changed.emit(under)


func _finish(under: bool) -> void:
	_show_veil(0.0)
	harbour.lift(0.0)
	world.global_transform = _home
	if under:
		deep.position.y = 0.0


func _show_veil(amount: float) -> void:
	_veil.visible = amount > 0.0
	_veil_look.set_shader_parameter("amount", amount)


## Call it each frame. Keeps you above the sand and not too far from the wrecks.
## Gives true when you swam up to the surface yourself.
func watch(eye: Vector3) -> bool:
	if not active or is_moving():
		return false
	var at := deep.global_transform.affine_inverse() * eye
	var flat := Vector3(at.x, 0.0, at.z)
	if flat.length() > FURTHEST:
		deep.global_position += deep.global_basis * (flat - flat.limit_length(FURTHEST))
		flat = flat.limit_length(FURTHEST)
	deep.global_position.y = minf(deep.global_position.y, -deep.ground(flat.x, flat.z))
	return at.y > Deep.HIGH - HEAD_ROOM
