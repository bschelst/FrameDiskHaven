# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name HandModel
extends Node3D
## A hand around the controller. The fingers follow what your real fingers do on the buttons.

const FINGERS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]
## Where the middle of the controller is inside the hand, for the right one. The left is mirrored.
const HOLD := Vector3(-0.028, 0.0, -0.075)
## From the aim point to there, for a controller that does not tell its grip.
const GRIP_GUESS := Vector3(0.0, -0.03, 0.08)
const CUFF := Vector3(0.0, 0.0, 0.048)
const FINGER_SPEED := 9.0
## So far is a hand closed that only holds the controller.
const HOLDING := 0.62

const MODELS: Dictionary[bool, PackedScene] = {
	true: preload("res://hands/left.gltf"),
	false: preload("res://hands/right.gltf"),
}
const POSES: Dictionary[bool, Array] = {
	true: [preload("res://hands/left_open.res"), preload("res://hands/left_fist.res"), preload("res://hands/left_point.res")],
	false: [preload("res://hands/right_open.res"), preload("res://hands/right_fist.res"), preload("res://hands/right_point.res")],
}

## The tip of the pointing finger, seen from the aim point. The line starts there.
var fingertip := Vector3.ZERO
## Inside the hand, where you hold things.
var palm := Vector3.ZERO

var _is_left := false
var _tip := Vector3.ZERO
var _skeleton: Skeleton3D
var _material := ShaderMaterial.new()
## For every bone that moves: its number, its finger, and how it is turned when open, closed and pointing.
var _bones: Array[Dictionary] = []
var _curl := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _goal := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _pointing := 0.0
var _pointing_goal := 0.0


func setup(is_left: bool) -> void:
	_is_left = is_left
	var model := MODELS[is_left].instantiate() as Node3D
	add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_material.shader = preload("res://shaders/hand.gdshader")
	_material.set_shader_parameter("detail", preload("res://hands/skin_detail.png"))
	set_dark(false)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_read_poses()
	feel(0.0, 0.0, false, false)
	_curl = _goal.duplicate()
	_pointing = _pointing_goal
	_bend()
	var last := _skeleton.find_bone("Index_Tip_L" if is_left else "Index_Tip_R")
	if last >= 0:
		_tip = _skeleton.get_bone_global_pose(last).origin
	place(Transform3D(), Transform3D(), false)
	add_child(_make_cuff())


## A dark sleeve, because the model just stops at the wrist.
func _make_cuff() -> Node3D:
	var cuff := Node3D.new()
	# a wrist is flatter then it is wide
	cuff.position = CUFF * Vector3(-1.0, 1.0, 1.0) if _is_left else CUFF
	cuff.scale = Vector3(0.86, 1.0, 1.0)
	cuff.add_child(_ring(0.0365, 0.039, 0.075, 0.0, Color("142023")))
	cuff.add_child(_ring(0.0373, 0.0375, 0.0025, -0.026, Palette.BRAND))
	return cuff


func _ring(front: float, back: float, length: float, along: float, colour: Color) -> MeshInstance3D:
	var tube := CylinderMesh.new()
	tube.top_radius = back
	tube.bottom_radius = front
	tube.height = length
	tube.radial_segments = 28
	tube.rings = 0
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = colour
	var ring := MeshInstance3D.new()
	ring.mesh = tube
	ring.material_override = material
	ring.rotation.x = PI * 0.5
	ring.position.z = along
	return ring


func set_dark(dark: bool) -> void:
	_material.set_shader_parameter("skin", preload("res://hands/skin_dark.jpg") if dark else preload("res://hands/skin_light.jpg"))
	_material.set_shader_parameter("strength", 1.0 if dark else 0.72)


## The hand sits at the grip but looks along the aim, then the finger points exactly like the line.
func place(aim: Transform3D, grip: Transform3D, grip_known: bool) -> void:
	var hold := HOLD * Vector3(-1.0, 1.0, 1.0) if _is_left else HOLD
	var at := aim.affine_inverse() * grip.origin if grip_known else GRIP_GUESS
	position = at - hold
	fingertip = position + _tip
	palm = position + hold


## What the real fingers do: trigger and squeeze from 0 to 1, and what is touched.
func feel(trigger: float, squeeze: float, on_trigger: bool, thumb_down: bool) -> void:
	trigger = clampf(trigger, 0.0, 1.0) if is_finite(trigger) else 0.0
	squeeze = clampf(squeeze, 0.0, 1.0) if is_finite(squeeze) else 0.0
	var closed := lerpf(HOLDING, 1.0, squeeze)
	_goal[0] = 0.85 if thumb_down else 0.45
	_goal[1] = lerpf(0.35, 0.85, trigger)
	_goal[2] = closed
	_goal[3] = closed
	_goal[4] = closed
	_pointing_goal = 0.0 if on_trigger or trigger > 0.05 else 1.0


## Gives true when a finger moved.
func update(delta: float) -> bool:
	var moved := not is_equal_approx(_pointing, _pointing_goal)
	_pointing = move_toward(_pointing, _pointing_goal, delta * FINGER_SPEED)
	for n in _curl.size():
		if not is_equal_approx(_curl[n], _goal[n]):
			_curl[n] = move_toward(_curl[n], _goal[n], delta * FINGER_SPEED)
			moved = true
	if moved:
		_bend()
	return moved


func _bend() -> void:
	for bone in _bones:
		var finger: int = bone.finger
		var turn := (bone.open as Quaternion).slerp(bone.fist as Quaternion, _curl[finger])
		if finger == 1:
			turn = turn.slerp(bone.point as Quaternion, _pointing)
		_skeleton.set_bone_pose_rotation(bone.id as int, turn)


func _read_poses() -> void:
	var turns: Array[Dictionary] = []
	for pose: Animation in POSES[_is_left]:
		turns.append(_turns_of(pose))
	for id in _skeleton.get_bone_count():
		var title := _skeleton.get_bone_name(id)
		var finger := FINGERS.find(title.get_slice("_", 0))
		if finger < 0:
			continue
		var rest := _skeleton.get_bone_rest(id).basis.get_rotation_quaternion()
		_bones.append({
			"id": id, "finger": finger,
			"open": turns[0].get(title, rest), "fist": turns[1].get(title, rest), "point": turns[2].get(title, rest),
		})


func _turns_of(pose: Animation) -> Dictionary:
	var found := {}
	for track in pose.get_track_count():
		if pose.track_get_type(track) == Animation.TYPE_ROTATION_3D and pose.track_get_key_count(track) > 0:
			found[str(pose.track_get_path(track).get_concatenated_subnames())] = pose.track_get_key_value(track, 0)
	return found
