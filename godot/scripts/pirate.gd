# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Pirate
extends Node3D
## One man of the crew. He chooses himself what he does next and for how long, so you never see the same thing twice.

const STEP := 1.0 / 30.0
const WALK_SPEED := 1.1
const TURN_SPEED := 2.2
const GRIP_DEEP := 0.03

## What he can do, and how much he likes it. The names are movements in his own file.
var likes: Dictionary[String, float] = {}
## He walks between these two places, when they are not the same.
var walk_from := Vector3.ZERO
var walk_to := Vector3.ZERO
## Where he looks when he stands still, in radians.
var facing := 0.0
var doing := ""
var look: ShaderMaterial
var bones: Skeleton3D
## Where his head goes extra, left-right and up-down.
var gaze := Vector2.ZERO
## Where his shoulders have to stay, for who works at one place. Seen from his own feet.
var anchor := Vector2.INF
## So far he may go away from it.
var leash := 0.0
## How much he keeps his head up. The ones who were filmed looked often at the floor.
var proud := 0.75
## The time of the last step.
var passed := 0.0

var _player: AnimationPlayer
var _dice := RandomNumberGenerator.new()
var _left := 0.0
var _since := 0.0
var _goal := Vector3.ZERO
var _aim_at := Vector2.ZERO
var _gaze_time := 0.0
var _head := -1
var _rig := Transform3D()
var _neck := -1


func start(model: PackedScene, skin: Texture2D, seed_value: int) -> void:
	_dice.seed = seed_value
	var body := model.instantiate() as Node3D
	add_child(body)
	bones = body.find_children("*", "Skeleton3D", true, false)[0]
	_rig = body.transform * (bones.transform if bones != body else Transform3D())
	_head = bones.find_bone("Head")
	_neck = bones.find_bone("Neck1")
	_player = body.find_children("*", "AnimationPlayer", true, false)[0]
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	look = ShaderMaterial.new()
	look.shader = preload("res://shaders/pirate.gdshader")
	look.set_shader_parameter("skin", skin)
	look.render_priority = -90
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		part.material_override = look
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.extra_cull_margin = 1.0
	if _player.has_animation("walk"):
		_player.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
	_goal = walk_to
	position = walk_from
	rotation.y = facing
	# not all seven at the same picture, that is work for nothing
	_since = _dice.randf() * STEP
	_next()
	_player.advance(_dice.randf() * 3.0)


## Gives true when he moved. Thirty times per second is enough for somebody that far away.
func live(delta: float) -> bool:
	_since += delta
	if _since < STEP:
		return false
	var time := minf(_since, 0.2)
	passed = time
	_since = 0.0
	_left -= time
	if _left <= 0.0 or (doing != "walk" and _rest() < 0.9):
		_next()
	_player.advance(time)
	if doing == "walk":
		_walk(time)
	else:
		rotation.y = rotate_toward(rotation.y, facing, TURN_SPEED * 0.5 * time)
	if anchor != Vector2.INF:
		_stay(time)
	_look_around(time)
	return true


## From his own space to that of the ship.
func on_ship() -> Transform3D:
	return transform * _rig


func bone_at(title: String) -> Vector3:
	return bones.get_bone_global_pose(bones.find_bone(title)).origin


## The middle of a closed hand. Its y goes up through the fist, out at the thumb.
func grip(side: String) -> Transform3D:
	var hand := bones.get_bone_global_pose(bones.find_bone(side + "Hand")).origin
	var fingers := bones.get_bone_global_pose(bones.find_bone(side + "FingerBase")).origin
	var tips := bones.get_bone_global_pose(bones.find_bone(side + "HandFinger1")).origin
	var thumb := bones.get_bone_global_pose(bones.find_bone(("L" if side == "Left" else "R") + "Thumb")).origin
	var ahead := (tips - hand).normalized()
	var up := (thumb - hand) - ahead * (thumb - hand).dot(ahead)
	up = up.normalized() if up.length() > 0.001 else Vector3.UP
	var palm := ahead.cross(up) * (1.0 if side == "Left" else -1.0)
	return Transform3D(Basis(ahead, up, ahead.cross(up)), fingers + palm * GRIP_DEEP)


func _rest() -> float:
	return (_player.current_animation_length - _player.current_animation_position) / maxf(_player.speed_scale, 0.1)


func _next() -> void:
	var choice := _choose()
	var long := _player.get_animation(choice).length
	var blend := _dice.randf_range(0.7, 1.2)
	# nobody does the same thing twice in the same time
	_player.speed_scale = _dice.randf_range(0.90, 1.06)
	_player.play(choice, blend)
	doing = choice
	if choice == "walk":
		_left = 60.0
		return
	var begin := 0.0 if long < 12.0 else _dice.randf_range(0.0, long - 9.0)
	_player.seek(begin, false)
	_left = minf(_dice.randf_range(7.0, 26.0), (long - begin) / _player.speed_scale - 0.9)


func _choose() -> String:
	var all := 0.0
	for one in likes:
		all += likes[one] if one != doing else 0.0
	var draw := _dice.randf() * all
	for one in likes:
		if one == doing:
			continue
		draw -= likes[one]
		if draw <= 0.0:
			return one
	return likes.keys()[0]


func _walk(time: float) -> void:
	var way := _goal - position
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() < 0.12:
		_goal = walk_from if _goal == walk_to else walk_to
		facing = rotation.y + _dice.randf_range(-1.3, 1.3)
		_left = 0.0
		return
	var turn := atan2(flat.x, flat.z)
	rotation.y = rotate_toward(rotation.y, turn, TURN_SPEED * time)
	# first he turns, then he goes
	var ready := maxf(0.0, cos(angle_difference(rotation.y, turn)))
	position += way.normalized() * minf(WALK_SPEED * _player.speed_scale * ready * ready * time, way.length())


## Steps back to his place, so slow that you do not see his feet go.
func _stay(time: float) -> void:
	var body := on_ship() * ((bone_at("LeftArm") + bone_at("RightArm")) * 0.5)
	var home := walk_from + Basis(Vector3.UP, facing) * Vector3(anchor.x, 0.0, anchor.y)
	var step := Vector3(home.x - body.x, 0.0, home.z - body.z)
	position += (step - step.limit_length(leash)) * (1.0 - exp(-time * 2.5))


## On top of the movement his head goes its own way.
func _look_around(time: float) -> void:
	_gaze_time -= time
	if _gaze_time <= 0.0:
		_gaze_time = _dice.randf_range(0.8, 5.0)
		_aim_at = Vector2(_dice.randfn(0.0, 0.28), _dice.randfn(0.0, 0.10)).clamp(Vector2(-0.6, -0.2), Vector2(0.6, 0.2))
	gaze = gaze.lerp(_aim_at, 1.0 - exp(-time * 4.5))
	var head := bones.get_bone_global_pose(_head).basis * bones.get_bone_global_rest(_head).basis.inverse()
	var down := asin(clampf(-(head * Vector3.BACK).normalized().y, -1.0, 1.0))
	var lift := maxf(down - 0.06, 0.0) * proud
	var right := head.x.normalized()
	for bone: int in [_neck, _head]:
		if bone < 0:
			continue
		var pose := bones.get_bone_global_pose(bone)
		var turned := Basis(Vector3.UP, gaze.x * 0.5) * Basis(right, -gaze.y * 0.5 - lift * 0.5) * pose.basis
		var above := bones.get_bone_global_pose(bones.get_bone_parent(bone)).basis
		bones.set_bone_pose_rotation(bone, (above.inverse() * turned).get_rotation_quaternion())


## Brings the closed hand to a place, seen from his skeleton. amount 0 leaves the arm as it is.
func reach(side: String, goal: Vector3, amount: float, elbow: Vector3) -> void:
	if amount <= 0.0:
		return
	var target := grip(side).origin.lerp(goal, amount)
	# two times, the fist turns with the arm
	for n in 2:
		var wrist := bones.get_bone_global_pose(bones.find_bone(side + "Hand")).origin
		_bend(side, wrist + target - grip(side).origin, amount, elbow)


func _bend(side: String, target: Vector3, amount: float, elbow: Vector3) -> void:
	var upper := bones.find_bone(side + "Arm")
	var lower := bones.find_bone(side + "ForeArm")
	var hand := bones.find_bone(side + "Hand")
	var from := bones.get_bone_global_pose(upper).origin
	var mid := bones.get_bone_global_pose(lower).origin
	var long := from.distance_to(mid)
	var fore := mid.distance_to(bones.get_bone_global_pose(hand).origin)
	var way := target - from
	var far := clampf(way.length(), absf(long - fore) + 0.01, long + fore - 0.005)
	way = way.normalized()
	# the elbow stays where it was, and goes to the good side as far as he reaches
	var was := mid - from
	var side_way := was.normalized().lerp(elbow.normalized(), amount)
	side_way = (side_way - way * side_way.dot(way)).normalized()
	var along := (long * long - fore * fore + far * far) / (2.0 * far)
	var bend := way * along + side_way * sqrt(maxf(long * long - along * along, 0.0))
	_aim(upper, was, bend)
	mid = bones.get_bone_global_pose(lower).origin
	_aim(lower, bones.get_bone_global_pose(hand).origin - mid, from + way * far - mid)


func _aim(bone: int, now: Vector3, wanted: Vector3) -> void:
	if now.length() < 0.001 or wanted.length() < 0.001:
		return
	var turned := Basis(Quaternion(now.normalized(), wanted.normalized())) * bones.get_bone_global_pose(bone).basis
	var above := bones.get_bone_global_pose(bones.get_bone_parent(bone)).basis
	bones.set_bone_pose_rotation(bone, (above.inverse() * turned).get_rotation_quaternion())
