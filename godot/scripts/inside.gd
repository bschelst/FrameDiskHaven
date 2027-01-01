# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Inside
extends Node
## Makes you so small that you stand in the street between the blocks, and brings you back.

signal changed(inside: bool)

## So far is the nearest wall, in metres of your room.
const STREET := 2.6
const SMALLEST := 20.0
const LARGEST := 75.0
const SECONDS := 2.6
## The city first slides under your feet, then it grows. So no wall ever comes through your head.
const SLIDE_UNTIL := 0.42
const GROW_FROM := 0.30
## Smaller than this by your own hands is the same as stepping out.
const LEFT_BELOW := 9.0
const FASTER := 2.2
const TOO_CLOSE := 0.6

var world: Node3D
var city: City
## XrRig or DesktopRig, both have the same names for this.
var rig: Node3D
var active := false

var _before := Transform3D.IDENTITY
var _motion: Tween


func is_moving() -> bool:
	return _motion != null and _motion.is_running()


## Gives false when there is no block to stand beside.
func step_in(eye: Transform3D, smooth: bool) -> bool:
	if active or is_moving() or city.focus < 0 or city.is_entering():
		return false
	var street: Vector3 = city.haven.street_place(city.focus)
	if street.y <= 0.0:
		return false
	var size := clampf(STREET / street.y, SMALLEST, LARGEST)
	var spot := Vector3(street.x, 0.015, street.z)
	_before = world.global_transform
	var feet := Vector3(eye.origin.x, 0.0, eye.origin.z)
	active = true
	rig.most_scale = LARGEST * 1.2
	rig.faster = FASTER
	changed.emit(true)
	if not smooth:
		_place(1.0, spot, feet, _before, size)
		_arrive()
		return true
	_motion = create_tween()
	_motion.tween_method(_place.bind(spot, feet, _before, size), 0.0, 1.0, SECONDS)
	_motion.finished.connect(_arrive)
	return true


func _arrive() -> void:
	city.show_streets(1.0, true)
	# the blocks can have moved on the way
	make_room()


## From your head to the nearest wall, in metres of your room. Less than nothing is in a block.
func room() -> float:
	var eye := rig.get_viewport().get_camera_3d().global_position
	var at := city.global_transform.affine_inverse() * eye
	var nearest := INF
	for n: int in city.haven.tower_ids(city.focus).size():
		var place: Vector3 = city.haven.tower_place(city.focus, n)
		var half: float = city.haven.tower_width(city.focus, n) * 0.5
		nearest = minf(nearest, maxf(absf(place.x - at.x), absf(place.z - at.z)) - half)
	return nearest * city.global_basis.get_scale().x


## New files move all the blocks. When one comes too close you get another place, in one step.
func make_room() -> void:
	if not active or is_moving() or room() > TOO_CLOSE:
		return
	var street: Vector3 = city.haven.street_place(city.focus)
	if street.y <= 0.0:
		step_out(false)
		return
	var eye := rig.get_viewport().get_camera_3d().global_position
	var size := clampf(STREET / street.y, SMALLEST, LARGEST)
	_place(1.0, Vector3(street.x, 0.015, street.z), Vector3(eye.x, 0.0, eye.z), world.global_transform, size)
	city.show_streets(1.0, true)


## It never turns: a world that turns around you by itself makes you sick.
func _place(part: float, spot: Vector3, feet: Vector3, from: Transform3D, size: float) -> void:
	var slide := smoothstep(0.0, SLIDE_UNTIL, part)
	var grow := smoothstep(GROW_FROM, 1.0, part)
	var begin := from.basis.get_scale().x
	# every part of a second it grows the same number of times, that feels like one even movement
	var now := begin * pow(size / begin, grow)
	var pivot := (from * spot).lerp(feet, slide)
	var basis := from.basis.orthonormalized().scaled(Vector3.ONE * now)
	world.global_transform = Transform3D(basis, pivot - basis * spot)
	city.show_streets(smoothstep(0.55, 1.0, grow))
	city.fade_names(grow * 8.0)


## Back to how it was before. The same way, only faster.
func step_out(smooth: bool) -> void:
	if not active:
		# still on the way back, but there is no time to wait for it
		if is_moving() and not smooth:
			_motion.kill()
			world.global_transform = _before
			city.fade_names(0.0)
		return
	_stop()
	if not smooth:
		world.global_transform = _before
		return
	city.fade_names(1.0)
	var from := world.global_transform
	_before = _turned_with_you(_before, from)
	_motion = create_tween()
	_motion.tween_method(_return.bind(from, _before), 0.0, 1.0, SECONDS * 0.55)


## Did you turn in there, then the old place turns around you the same way. So nothing turns on the way back.
func _turned_with_you(place: Transform3D, now: Transform3D) -> Transform3D:
	var turn := now.basis.orthonormalized() * place.basis.orthonormalized().inverse()
	if turn.is_equal_approx(Basis.IDENTITY):
		return place
	var eye := rig.get_viewport().get_camera_3d().global_position
	return Transform3D(turn * place.basis, eye + turn * (place.origin - eye))


## The point that is under your feet now stays there as long as the city is big.
func _return(part: float, from: Transform3D, to: Transform3D) -> void:
	var eye := rig.get_viewport().get_camera_3d().global_position
	var feet := Vector3(eye.x, 0.0, eye.z)
	var spot := from.affine_inverse() * feet
	var shrink := smoothstep(0.0, 1.0 - GROW_FROM, part)
	var slide := smoothstep(1.0 - SLIDE_UNTIL, 1.0, part)
	var size := from.basis.get_scale().x * pow(to.basis.get_scale().x / from.basis.get_scale().x, shrink)
	var basis := from.basis.orthonormalized().scaled(Vector3.ONE * size)
	world.global_transform = Transform3D(basis, feet.lerp(to * spot, slide) - basis * spot)
	city.fade_names((1.0 - shrink) * 8.0)


## Something else places the world now, we only forget that we were in there.
func forget() -> void:
	if is_moving():
		_motion.kill()
	city.fade_names(0.0)
	if active:
		_stop()


func _stop() -> void:
	if is_moving():
		_motion.kill()
	active = false
	rig.most_scale = XrRig.MAX_SCALE
	rig.faster = 1.0
	city.show_streets(0.0)
	city.fade_names(0.0)
	changed.emit(false)


## Call it each frame: two hands can make the city small again, then you are out.
func watch() -> void:
	if active and not is_moving() and world.global_basis.get_scale().x < LEFT_BELOW:
		_stop()
