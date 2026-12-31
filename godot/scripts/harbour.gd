# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Harbour
extends Node3D
## Everything far behind the folders: sky, clouds, moon, stars, a sea with waves, a pirate ship and sometimes a fish.
## Only the sea moves well visible. A background that turns makes people sick in VR.

signal thunder(place: Vector3)

const BOATS := 9
# so far is the water below the floor
const SEA_DEEP := 5.0
const SEA_RINGS := 76
const SEA_PARTS := 136
const SEA_NEAR := 1.2
const SEA_FAR := 700.0
const MOON_FAR := 68.0
const MOON_SIZE := 5.8
# so that the side we know looks at you
const MOON_TURN := PI

var _clock := 0.0
var _ships: MultiMeshInstance3D
var _ship_look := _look(preload("res://shaders/ships.gdshader"))
var _star_look := _look(preload("res://shaders/stars.gdshader"))
var _sky_look := _look(preload("res://shaders/sky.gdshader"))
var _moon_look := _look(preload("res://shaders/moon.gdshader"))
var _sea_look := _look(preload("res://shaders/sea.gdshader"))
var _moon := MeshInstance3D.new()
var _pirates := PirateShip.new()
var _fish := Fish.new()
var _lightning := Lightning.new()
var _lit := false
var _moon_way := Vector3.UP


func _ready() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	add_child(_make_sky())
	_make_moon()
	add_child(_moon)
	add_child(_make_stars(dice))
	var noise := _make_noise()
	for look: ShaderMaterial in [_sky_look, _moon_look, _star_look, _sea_look]:
		look.set_shader_parameter("cloud_noise", noise)
	_pirates.sea_level = -SEA_DEEP
	_fish.sea_level = -SEA_DEEP
	add_child(_pirates)
	_pirates.add_child(_lightning)
	_lightning.struck.connect(thunder.emit)
	add_child(_fish)
	_move_moon()
	_move_ship()
	add_child(_make_sea())
	_ships = _make_ships(dice)
	add_child(_ships)


func _process(delta: float) -> void:
	_clock += delta
	for look: ShaderMaterial in [_sky_look, _moon_look, _star_look, _sea_look, _ship_look]:
		look.set_shader_parameter("clock", _clock)
	_move_moon()
	_move_ship()
	_fish.swim(delta, _clock, _moon_way)
	_lightning.advance(delta)
	_light_up()


func _move_ship() -> void:
	_pirates.sail(_clock, _moon_way)
	_sea_look.set_shader_parameter("lantern_back", _pirates.transform * PirateShip.LAMPS[0])
	_sea_look.set_shader_parameter("lantern_front", _pirates.transform * PirateShip.LAMPS[3])


## The light of the lightning on the clouds, the water and the ship.
func _light_up() -> void:
	var flash := _lightning.flash
	if flash <= 0.0 and not _lit:
		return
	_lit = flash > 0.0
	var places := _lightning.light_places()
	for look: ShaderMaterial in [_sky_look, _sea_look]:
		look.set_shader_parameter("flash", flash)
		look.set_shader_parameter("flash_low", places[0])
		look.set_shader_parameter("flash_high", places[1])
	_pirates.light_up(flash, places[0].lerp(places[1], 0.25))


## The boats are there when wanted, and time stands still when nobody looks.
func run(wanted: bool, asleep: bool, storm: bool) -> void:
	_lightning.enabled = storm
	if _lightning.is_striking() and not (wanted and storm and not asleep):
		# else the flash stays on while the time stands still
		_lightning.calm()
		_light_up()
	_ships.visible = wanted
	_fish.visible = wanted
	set_process(wanted and not asleep)


## Swings a few degrees in ten minutes and rocks a bit, like the real one does in a month.
func _move_moon() -> void:
	var side := 0.52 + 0.10 * sin(_clock * TAU / 600.0)
	var up := 0.40 + 0.04 * sin(_clock * TAU / 430.0)
	var way := Vector3(sin(side) * cos(up), sin(up), -cos(side) * cos(up))
	_moon_way = way
	var facing := Basis.looking_at(way, Vector3.UP)
	var rock := Basis(Vector3.UP, MOON_TURN + 0.14 * sin(_clock * TAU / 240.0)) * Basis(Vector3.RIGHT, 0.08 * sin(_clock * TAU / 310.0))
	_moon.transform = Transform3D(facing * rock, way * MOON_FAR)
	_sky_look.set_shader_parameter("moon_way", way)
	_sea_look.set_shader_parameter("moon_way", way)
	# from the left, a bit from above and behind you: three quarters is lit
	_moon_look.set_shader_parameter("sun", facing * Vector3(-0.80, 0.30, 0.52).normalized())


func _make_sky() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _ball(120.0, 32)
	node.material_override = _sky_look
	return node


func _make_moon() -> void:
	_moon.mesh = _ball(MOON_SIZE, 48)
	# map and heights: NASA's Scientific Visualization Studio, from the Lunar Reconnaissance Orbiter
	_moon_look.set_shader_parameter("surface", preload("res://textures/moon.jpg"))
	_moon_look.set_shader_parameter("height", preload("res://textures/moon_height.jpg"))
	_moon.material_override = _moon_look


static func _ball(radius: float, parts: int) -> SphereMesh:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	ball.radial_segments = parts
	ball.rings = parts / 2
	return ball


static func _make_noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.009
	noise.fractal_octaves = 5
	var picture := NoiseTexture2D.new()
	picture.width = 512
	picture.height = 512
	picture.seamless = true
	picture.noise = noise
	return picture


static func _look(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	# before all the other see-through things, else it shines over the panels
	made.render_priority = -100
	return made


## Rings around you that get wider when they are further away, so near waves are round and far ones are cheap.
func _make_sea() -> MeshInstance3D:
	var points := PackedVector3Array()
	var corners := PackedInt32Array()
	for ring in SEA_RINGS + 1:
		var far := SEA_NEAR * pow(SEA_FAR / SEA_NEAR, float(ring) / SEA_RINGS)
		for part in SEA_PARTS:
			var angle := TAU * part / SEA_PARTS
			points.append(Vector3(cos(angle) * far, 0.0, sin(angle) * far))
	for ring in SEA_RINGS:
		for part in SEA_PARTS:
			var a := ring * SEA_PARTS + part
			var b := ring * SEA_PARTS + (part + 1) % SEA_PARTS
			corners.append_array([a, a + SEA_PARTS, b, b, a + SEA_PARTS, b + SEA_PARTS])
	var parts := []
	parts.resize(Mesh.ARRAY_MAX)
	parts[Mesh.ARRAY_VERTEX] = points
	parts[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	mesh.custom_aabb = AABB(Vector3(-SEA_FAR, -2.0, -SEA_FAR), Vector3(SEA_FAR * 2.0, 4.0, SEA_FAR * 2.0))
	_sea_look.set_shader_parameter("waves", preload("res://textures/sea.png"))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _sea_look
	node.position.y = -SEA_DEEP
	return node


func _make_ships(dice: RandomNumberGenerator) -> MultiMeshInstance3D:
	var card := QuadMesh.new()
	card.size = Vector2(5.0, 5.0)
	var fleet := MultiMesh.new()
	fleet.transform_format = MultiMesh.TRANSFORM_3D
	fleet.use_colors = true
	fleet.use_custom_data = true
	fleet.mesh = card
	fleet.instance_count = BOATS
	for n in BOATS:
		var place := (n + dice.randf_range(-0.35, 0.35)) / BOATS
		var speed := dice.randf_range(0.0006, 0.0016) * (1.0 if n % 2 == 0 else -1.0)
		fleet.set_instance_transform(n, Transform3D(Basis(), Vector3(0.0, 0.0, 0.0)))
		fleet.set_instance_color(n, Palette.ACCENT if n == 4 else Palette.BRAND)
		fleet.set_instance_custom_data(n, Color(place, speed, dice.randf(), dice.randf_range(0.45, 1.0)))
	# the shader puts them somewhere else, so the engine cannot know the size itself
	fleet.custom_aabb = AABB(Vector3.ONE * -100.0, Vector3.ONE * 200.0)
	var node := MultiMeshInstance3D.new()
	node.multimesh = fleet
	node.material_override = _ship_look
	return node


func _make_stars(dice: RandomNumberGenerator) -> MultiMeshInstance3D:
	var dot := QuadMesh.new()
	dot.size = Vector2(0.16, 0.16)
	var stars := MultiMesh.new()
	stars.transform_format = MultiMesh.TRANSFORM_3D
	stars.use_colors = true
	stars.mesh = dot
	stars.instance_count = 500
	for n in stars.instance_count:
		var way := Vector3(dice.randfn(), dice.randfn(), dice.randfn() + 0.001).normalized()
		var up := Vector3.RIGHT if absf(way.y) > 0.95 else Vector3.UP
		var place := Transform3D(Basis.looking_at(way, up).scaled(Vector3.ONE * dice.randf_range(0.5, 1.5)), way * 95.0)
		stars.set_instance_transform(n, place)
		stars.set_instance_color(n, Color("cfe0dd") * dice.randf_range(0.2, 0.9))
	var node := MultiMeshInstance3D.new()
	node.multimesh = stars
	node.material_override = _star_look
	return node
