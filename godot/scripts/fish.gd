# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Fish
extends Node3D
## A few fish that swim just under the water in front of you. Their back comes above it
## sometimes, and now and then one jumps.

const GRAVITY := 9.81
const MOST := 5
const NEAR := 6.5
const FAR := 15.0
## How far to the left and right of where you look, in radians.
const ASIDE := 0.9
const TURN_MOST := 0.75
const DEEP := 0.30
const JUMP_DEEP := 1.3
const JUMP_PUSH := 13.0
const JUMP_SPEED := 5.4
const REST_MIN := 5.0
const REST_MAX := 14.0
## One in so many times it is a real jump.
const JUMP_ONE_IN := 4

enum Mood { SWIM, SURFACE, DIVE, JUMP }

## The same waves as in waves.gdshaderinc.
const WAVES: Array[Vector4] = [
	Vector4(0.34, 0.94, 31.0, 0.36), Vector4(0.67, 0.74, 21.7, 0.23), Vector4(-0.12, 0.99, 15.1, 0.17),
	Vector4(0.83, 0.56, 11.3, 0.105), Vector4(-0.42, 0.91, 8.3, 0.075), Vector4(0.50, 0.87, 5.9, 0.050),
	Vector4(0.09, 1.00, 4.1, 0.030)
]


class Swimmer:
	var node: MeshInstance3D
	var drops: CPUParticles3D
	var goal := Vector3.ZERO
	var heading := 0.0
	var turning := 0.0
	var speed := 1.0
	var rise := 0.0
	var pitch := 0.0
	var phase := 0.0
	var size := 1.0
	var mood := Mood.SWIM
	var left := 0.0
	var wet := true


var sea_level := -5.0
var _dice := RandomNumberGenerator.new()
var _look := ShaderMaterial.new()
var _school: Array[Swimmer] = []


func _ready() -> void:
	_look.shader = preload("res://shaders/fish.gdshader")
	_look.set_shader_parameter("sea_level", sea_level)
	_look.set_shader_parameter("skin", preload("res://fish/skin.jpg"))
	_look.set_shader_parameter("bumps", preload("res://fish/bumps.jpg"))
	# about a metre long, head to +Z
	var model := (preload("res://fish/fish.gltf") as PackedScene).instantiate()
	var body := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	for n in MOST:
		var one := Swimmer.new()
		one.node = MeshInstance3D.new()
		one.node.mesh = body
		one.node.material_override = _look
		one.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		one.size = _dice.randf_range(1.2, 1.9)
		one.phase = _dice.randf_range(0.0, TAU)
		one.heading = _dice.randf_range(-PI, PI)
		one.left = _dice.randf_range(1.0, REST_MAX)
		add_child(one.node)
		one.drops = _make_drops()
		one.goal = _somewhere()
		one.node.position = _somewhere() + Vector3.DOWN * DEEP
		_school.append(one)


func swim(delta: float, clock: float, moon_way: Vector3) -> void:
	_look.set_shader_parameter("clock", clock)
	_look.set_shader_parameter("moon_way", moon_way)
	# after a hiccup they must not shoot away
	var step := minf(delta, 0.05)
	for one in _school:
		_think(one, step)
		_move(one, step, clock)


## Let the first fish that has nothing to do jump out of the water.
func jump() -> void:
	for one in _school:
		if one.mood == Mood.SWIM:
			one.mood = Mood.DIVE
			one.left = 1.6
			return


static func water_height(at: Vector3, clock: float) -> float:
	var sum := 0.0
	for wave in WAVES:
		var k := TAU / wave.z
		sum += cos(k * (wave.x * at.x + wave.y * at.z) - sqrt(9.81 * k) * clock) * wave.w
	return sum


## A place on the water, about where you look.
func _somewhere() -> Vector3:
	var eye := get_viewport().get_camera_3d()
	var ahead := -eye.global_basis.z if eye else Vector3.FORWARD
	var angle := atan2(ahead.x, -ahead.z) + _dice.randf_range(-ASIDE, ASIDE)
	var away := _dice.randf_range(NEAR, FAR)
	return Vector3(sin(angle) * away, sea_level, -cos(angle) * away)


func _think(one: Swimmer, delta: float) -> void:
	one.left -= delta
	if one.left > 0.0:
		return
	match one.mood:
		Mood.SWIM:
			if _dice.randi_range(1, JUMP_ONE_IN) == 1:
				one.mood = Mood.DIVE
				one.left = 1.6
			else:
				one.mood = Mood.SURFACE
				one.left = _dice.randf_range(2.5, 4.5)
		Mood.DIVE:
			one.mood = Mood.JUMP
			one.left = 3.0
		_:
			one.mood = Mood.SWIM
			one.left = _dice.randf_range(REST_MIN, REST_MAX)


func _move(one: Swimmer, delta: float, clock: float) -> void:
	var at := one.node.position
	var way := one.goal - at
	if Vector2(way.x, way.z).length() < 1.2:
		one.goal = _somewhere()
	var water := sea_level + water_height(at, clock)
	var wet := at.y < water
	# steer slow, that makes the nice wide bends
	var wish := clampf(angle_difference(one.heading, atan2(way.x, way.z)), -TURN_MOST, TURN_MOST) if wet else 0.0
	one.turning = lerpf(one.turning, wish, 1.0 - exp(-delta * 1.6))
	one.heading = wrapf(one.heading + one.turning * delta, -PI, PI)
	var fast := one.mood == Mood.JUMP or not wet
	one.speed = lerpf(one.speed, 2.9 if fast else 1.0, 1.0 - exp(-delta * (3.0 if fast else 0.8)))

	if not wet:
		one.rise -= GRAVITY * delta
	elif one.mood == Mood.JUMP:
		one.rise = minf(one.rise + JUMP_PUSH * delta, JUMP_SPEED)
	else:
		var deep := JUMP_DEEP if one.mood == Mood.DIVE else DEEP
		# with the back and the fin out of the water, not more
		var level := water - (0.09 * one.size if one.mood == Mood.SURFACE else deep * one.size)
		one.rise += ((level - at.y) * 7.0 - one.rise * 4.6) * delta
	at += Vector3(sin(one.heading), 0.0, cos(one.heading)) * one.speed * delta + Vector3.UP * one.rise * delta
	if wet != one.wet:
		one.wet = wet
		if absf(one.rise) > 1.5:
			one.drops.position = Vector3(at.x, water + 0.05, at.z)
			one.drops.restart()
		if wet and one.mood == Mood.JUMP:
			one.mood = Mood.SWIM
			one.left = _dice.randf_range(REST_MIN, REST_MAX)
	one.pitch = lerp_angle(one.pitch, atan2(one.rise, one.speed), 1.0 - exp(-delta * 7.0))
	one.phase = fposmod(one.phase + delta * (3.2 + 3.4 * one.speed), TAU)
	one.node.transform = Transform3D(
		Basis(Vector3.UP, one.heading) * Basis(Vector3.RIGHT, -one.pitch) * Basis(Vector3.BACK, -one.turning * 0.35) * Basis.from_scale(Vector3.ONE * one.size), at)
	one.node.set_instance_shader_parameter("phase", one.phase)
	one.node.set_instance_shader_parameter("bend", one.turning)


func _make_drops() -> CPUParticles3D:
	var drops := CPUParticles3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.009
	ball.height = 0.026
	ball.radial_segments = 6
	ball.rings = 3
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color("9fb4b8")
	ball.material = white
	drops.mesh = ball
	drops.amount = 80
	drops.one_shot = true
	drops.emitting = false
	drops.explosiveness = 0.92
	drops.lifetime = 0.75
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.18
	drops.direction = Vector3.UP
	drops.spread = 38.0
	drops.initial_velocity_min = 1.0
	drops.initial_velocity_max = 3.6
	drops.gravity = Vector3.DOWN * GRAVITY
	drops.scale_amount_min = 0.4
	drops.scale_amount_max = 1.5
	add_child(drops)
	return drops
