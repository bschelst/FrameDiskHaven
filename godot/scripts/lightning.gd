# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Lightning
extends Node3D
## Very now and then a lightning strike in the main mast. A child of the ship, so it stays on the mast when she rolls.

signal struck(place: Vector3)

const TOP := PirateShip.FLAG_AT + Vector3(0.0, 1.5, 0.0)
const FIRST_WAIT := Vector2(45.0, 90.0)
const WAIT := Vector2(120.0, 300.0)
const STORM_WAIT := Vector2(25.0, 70.0)
## So long it waits until you look at the ship, else you miss nearly all of them.
const PATIENCE := 60.0
# first a weak thread comes down, then the big flash, and one softer flash after it.
# never more than two: three in a second is dangerous for some people
const LEADER := 0.11
const AGAIN := 0.33
const LASTS := 2.2
const SPARKS := 26
const TWIGS := 10

var enabled := true:
	set(value):
		if value and not enabled:
			_wait = maxf(_wait, 5.0)
		enabled = value
## How bad the weather is, 0 to 1. With a storm it comes more often.
var storm := 0.0
## How much light there is now, 0 is a normal night.
var flash := 0.0
var _dice := RandomNumberGenerator.new()
var _wait := 0.0
var _age := -1.0
var _origin := Vector3.ZERO
var _bolt := MeshInstance3D.new()
var _hit := MeshInstance3D.new()
var _sparks := MultiMeshInstance3D.new()
var _bolt_look := _look(preload("res://shaders/bolt.gdshader"))
var _hit_look := _look(preload("res://shaders/lantern.gdshader"))
var _spark_look := _look(preload("res://shaders/sparks.gdshader"))


func _ready() -> void:
	_dice.randomize()
	_wait = _dice.randf_range(FIRST_WAIT.x, FIRST_WAIT.y)
	_bolt.material_override = _bolt_look
	var glow := QuadMesh.new()
	glow.size = Vector2(16.0, 16.0)
	_hit.mesh = glow
	_hit.position = TOP
	_hit.material_override = _hit_look
	_sparks.position = TOP
	_sparks.material_override = _spark_look
	for part: Node3D in [_bolt, _hit, _sparks]:
		add_child(part)
	calm()


func advance(delta: float) -> void:
	if _age < 0.0:
		if not enabled:
			return
		_wait -= delta
		if _wait <= 0.0 and (_wait < -PATIENCE or _is_seen()):
			strike()
		return
	_age += delta
	if _age >= LASTS:
		calm()
		return
	_show()


func strike() -> void:
	_age = 0.0
	_show()
	for part: Node3D in [_bolt, _hit, _sparks]:
		part.visible = true
	struck.emit(global_transform * TOP)


## Dark again, and the next one gets ready now, because making it takes a bit of time.
func calm() -> void:
	_age = -1.0
	flash = 0.0
	if _wait <= 0.0:
		var wait := WAIT.lerp(STORM_WAIT, storm)
		_wait = _dice.randf_range(wait.x, wait.y)
	for part: Node3D in [_bolt, _hit, _sparks]:
		part.visible = false
	_origin = TOP + Vector3(_dice.randf_range(8.0, 20.0) * (1.0 if _dice.randf() < 0.5 else -1.0), _dice.randf_range(40.0, 48.0), _dice.randf_range(-8.0, 8.0))
	_bolt.mesh = _make_bolt()
	_sparks.multimesh = _make_sparks()


func is_striking() -> bool:
	return _age >= 0.0


## Where the light comes from, in the world: a point low in the bolt and the place in the clouds.
func light_places() -> Array[Vector3]:
	return [global_transform * TOP, global_transform * _origin]


func _is_seen() -> bool:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return false
	return (-eye.global_basis.z).dot(eye.global_position.direction_to(global_transform * TOP)) > 0.75


func _show() -> void:
	var stem := 0.16
	var twigs := 0.16
	flash = 0.03
	if _age >= LEADER:
		var first := exp(-(_age - LEADER) / 0.085)
		var second := 0.62 * exp(-(_age - AGAIN) / 0.16) if _age >= AGAIN else 0.0
		stem = maxf(first, second)
		# only the first flash goes through the side branches
		twigs = first
		flash = stem
	if _age > LASTS * 0.75:
		flash = 0.0
	_bolt_look.set_shader_parameter("grown", _age / LEADER)
	_bolt_look.set_shader_parameter("stem", stem)
	_bolt_look.set_shader_parameter("twigs", twigs)
	var heat := maxf(0.0, _age - LEADER)
	var hot := Color(0.75, 0.86, 1.0) * flash + Color(1.0, 0.45, 0.12) * 0.30 * exp(-heat / 0.5) * minf(heat * 20.0, 1.0)
	_hit_look.set_shader_parameter("lamp", hot)
	_spark_look.set_shader_parameter("age", heat)


static func _look(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	made.render_priority = -80
	return made


func _make_bolt() -> ArrayMesh:
	var made := Ribbons.new()
	var stem := _wander(_origin, TOP, 7, 0.17)
	# the wide shine follows a smoother line, a wide ribbon on the sharp one gets folds
	var smooth_line := PackedVector3Array()
	var last := stem.size() - 1
	for n in range(0, stem.size(), 4):
		var sum := Vector3.ZERO
		for k in range(-24, 25, 4):
			sum += stem[clampi(n + k, 0, last)]
		smooth_line.append(sum / 13.0)
	made.add(smooth_line, 0.0, 1.0, 6.5, Color(1.0, 1.0, 1.0))
	made.add(stem, 0.0, 1.0, 0.42, Color(1.0, 0.0, 1.0))
	for n in TWIGS:
		_branch(made, stem, Vector2(0.0, 1.0), (n + _dice.randf()) / TWIGS, 0.55, 2)
	return made.finish()


## A side branch goes down and away from its parent, and can have branches itself. Place: 0 is the start of the parent.
func _branch(made: Ribbons, parent: PackedVector3Array, time: Vector2, place: float, power: float, deep: int) -> void:
	var at := int(parent.size() * lerpf(0.08, 0.80, place))
	var start := parent[at]
	var whole := parent[0].distance_to(parent[parent.size() - 1])
	var way := parent[0].direction_to(parent[parent.size() - 1])
	var aside := Vector3(_dice.randfn(), _dice.randfn() * 0.35, _dice.randfn() * 0.7).normalized()
	var far := whole * _dice.randf_range(0.12, 0.40)
	var end := start + (way + aside * _dice.randf_range(0.4, 0.9)).normalized() * far
	var line := _wander(start, end, 4, 0.21)
	var begin := lerpf(time.x, time.y, float(at) / parent.size())
	var finish := begin + (time.y - time.x) * far / whole
	made.add(line, begin, finish, 0.30, Color(power, 0.0, 0.0))
	if deep > 1:
		for n in _dice.randi_range(1, 3):
			_branch(made, line, Vector2(begin, finish), _dice.randf(), power * 0.6, deep - 1)


## Breaks a line in half again and again, each time a bit beside the middle.
func _wander(from: Vector3, to: Vector3, times: int, wild: float) -> PackedVector3Array:
	var line := PackedVector3Array([from, to])
	for time in times:
		var finer := PackedVector3Array()
		for n in line.size() - 1:
			var step := line[n].distance_to(line[n + 1]) * wild
			finer.append(line[n])
			finer.append((line[n] + line[n + 1]) * 0.5 + Vector3(_dice.randfn(), _dice.randfn() * 0.5, _dice.randfn()) * step * 0.6)
		finer.append(line[line.size() - 1])
		line = finer
	return line


func _make_sparks() -> MultiMesh:
	var dot := QuadMesh.new()
	dot.size = Vector2(0.34, 0.34)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = dot
	many.instance_count = SPARKS
	for n in SPARKS:
		var way := Vector3(_dice.randfn() * 3.2, _dice.randf_range(-1.0, 6.0), _dice.randfn() * 3.2)
		many.set_instance_transform(n, Transform3D.IDENTITY)
		many.set_instance_custom_data(n, Color(way.x, way.y, way.z, _dice.randf_range(0.6, 1.9)))
	many.custom_aabb = AABB(Vector3.ONE * -25.0, Vector3.ONE * 50.0)
	return many


## All the ribbons of one bolt in one mesh. With an index, that is three times less points to make.
class Ribbons:
	# the shader makes them wider than the lines
	const WIDEST := 7.0
	var _points := PackedVector3Array()
	var _ways := PackedVector3Array()
	var _places := PackedVector2Array()
	var _sizes := PackedVector2Array()
	var _kinds := PackedColorArray()
	var _corners := PackedInt32Array()

	## The shader turns the ribbon to each eye. Kind: power, is it the wide shine, is it the stem.
	func add(line: PackedVector3Array, from: float, to: float, wide: float, kind: Color) -> void:
		var last := line.size() - 1
		var first := _points.size()
		for k in line.size():
			var part := float(k) / last
			var thin := 1.0 if kind.b > 0.5 else 1.0 - 0.75 * part
			var way := line[maxi(k - 1, 0)].direction_to(line[mini(k + 1, last)])
			for side: float in [-1.0, 1.0]:
				_points.append(line[k])
				_ways.append(way)
				_places.append(Vector2(side, lerpf(from, to, part)))
				_sizes.append(Vector2(wide * thin, 0.0))
				_kinds.append(Color(kind.r * thin, kind.g, kind.b))
			if k < last:
				var a := first + k * 2
				_corners.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])

	func finish() -> ArrayMesh:
		var parts := []
		parts.resize(Mesh.ARRAY_MAX)
		parts[Mesh.ARRAY_VERTEX] = _points
		parts[Mesh.ARRAY_NORMAL] = _ways
		parts[Mesh.ARRAY_TEX_UV] = _places
		parts[Mesh.ARRAY_TEX_UV2] = _sizes
		parts[Mesh.ARRAY_COLOR] = _kinds
		parts[Mesh.ARRAY_INDEX] = _corners
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
		mesh.custom_aabb = mesh.get_aabb().grow(WIDEST)
		return mesh
