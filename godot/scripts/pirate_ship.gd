# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name PirateShip
extends Node3D
## The big ship. It sails very slow around you and rolls on the waves.

const AWAY := 36.0
const START := 0.12
# a round in about half an hour
const SPEED := 0.0035
const DRAUGHT := 0.35
## Where the hull feels the water, from the middle of the ship.
const HALF_LONG := 9.0
const HALF_WIDE := 3.0
# she is heavy, so she leans less than the water beside her
const ROLL_PART := 0.6
## Places of the lanterns on the ship itself: above the stern, at both masts and on the bow.
const LAMPS: Array[Vector3] = [Vector3(-13.2, 10.6, 0.0), Vector3(-0.2, 7.0, 0.0), Vector3(9.7, 7.2, 0.0), Vector3(16.9, 6.6, 0.0)]
const FLAG_AT := Vector3(-0.95, 28.7, 0.0)

var sea_level := -5.0
var crew := Crew.new()
var _looks: Array[ShaderMaterial] = []


func _ready() -> void:
	var model := preload("res://ship/ship.gltf").instantiate() as Node3D
	add_child(model)
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		part.material_override = _paint(part.name)
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cloth := PlaneMesh.new()
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.size = Vector2(3.9, 2.6)
	cloth.subdivide_width = 18
	cloth.subdivide_depth = 4
	cloth.center_offset = Vector3(1.95, 0.0, 0.0)
	var flag := MeshInstance3D.new()
	flag.mesh = cloth
	flag.position = FLAG_AT
	flag.material_override = _look(preload("res://shaders/flag.gdshader"))
	(flag.material_override as ShaderMaterial).set_shader_parameter("skin", preload("res://ship/flag.png"))
	add_child(flag)
	var glow := QuadMesh.new()
	glow.size = Vector2(5.0, 5.0)
	var shine := _look(preload("res://shaders/lantern.gdshader"))
	for at in LAMPS:
		var lantern := MeshInstance3D.new()
		lantern.mesh = glow
		lantern.position = at
		lantern.material_override = shine
		add_child(lantern)
	add_child(crew)
	_looks.append_array(crew.looks())


func _paint(part: String) -> ShaderMaterial:
	var look := _look(preload("res://shaders/ship.gdshader"))
	look.set_shader_parameter("lamps", PackedVector3Array(LAMPS))
	look.set_shader_parameter("sea_level", sea_level)
	if part.contains("sails"):
		look.set_shader_parameter("skin", preload("res://ship/sails.png"))
		look.set_shader_parameter("cloth", 1.0)
	elif part.contains("rigging"):
		look.set_shader_parameter("skin", preload("res://ship/rigging.jpg"))
	else:
		look.set_shader_parameter("skin", preload("res://ship/hull.jpg"))
		look.set_shader_parameter("bumps", preload("res://ship/hull_bumps.jpg"))
		look.set_shader_parameter("bumpy", 0.9)
	return look


func _look(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	made.render_priority = -90
	_looks.append(made)
	return made


## The height of the sea in the world. Only for the line where the hull goes into it.
func water_at(high: float) -> void:
	for look in _looks:
		look.set_shader_parameter("sea_level", high)


func feel_weather(storm: float) -> void:
	for look in _looks:
		look.set_shader_parameter("storm", storm)


func light_up(flash: float, from: Vector3) -> void:
	for look in _looks:
		look.set_shader_parameter("flash", flash)
		look.set_shader_parameter("flash_from", from)


func sail(clock: float, moon_way: Vector3) -> void:
	var angle := START + clock * SPEED
	var out := Vector3(sin(angle), 0.0, -cos(angle))
	var ahead := Vector3(cos(angle), 0.0, sin(angle))
	# turned a bit to you, a ship exactly from the side looks flat
	var course := Basis(ahead, Vector3.UP, ahead.cross(Vector3.UP)) * Basis(Vector3.UP, -0.42)
	# the water under the bow, the stern and both sides lifts her and tilts her
	var place := out * AWAY
	var bow := Waves.height(place + course.x * HALF_LONG, clock)
	var stern := Waves.height(place - course.x * HALF_LONG, clock)
	var one_side := Waves.height(place + course.z * HALF_WIDE, clock)
	var other_side := Waves.height(place - course.z * HALF_WIDE, clock)
	var heave := (bow + stern + one_side + other_side) * 0.25
	var pitch := atan2(bow - stern, 2.0 * HALF_LONG)
	var roll := -atan2(one_side - other_side, 2.0 * HALF_WIDE) * ROLL_PART
	transform = Transform3D(course * Basis(Vector3.BACK, pitch) * Basis(Vector3.RIGHT, roll), place + Vector3.UP * (sea_level - DRAUGHT + heave))
	for look in _looks:
		look.set_shader_parameter("clock", clock)
		look.set_shader_parameter("moon_way", moon_way)
	var lit := PackedVector3Array()
	for at in LAMPS:
		lit.append(global_transform * at if is_inside_tree() else transform * at)
	for look in crew.looks():
		look.set_shader_parameter("lamps", lit)
