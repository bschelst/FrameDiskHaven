# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Garden
extends Node3D
## Everything that grows on the bottom of the sea and moves with the water.
## The plants are built here leaf by leaf, leaf.gdshader lets them move.

## Columns in the picture with the leaves.
enum Leaf { KELP, SUGAR, GRASS, PLAIN }

const TUFTS := 600
const BLADES := 13
## x is the angle from straight ahead, y how far, z how wide the group is. Not in front of a wreck or its name.
const FORESTS: Array[Vector3] = [
	Vector3(PI, 8.5, 2.6), Vector3(2.85, 13.5, 3.2), Vector3(-2.80, 14.0, 3.2), Vector3(0.80, 8.2, 0.9), Vector3(-0.82, 7.8, 0.9),
	Vector3(0.27, 17.5, 1.6), Vector3(-0.24, 18.0, 1.6), Vector3(1.38, 17.0, 1.8), Vector3(-1.36, 17.5, 1.8),
	Vector3(2.02, 16.0, 1.8), Vector3(-2.04, 15.5, 1.8), Vector3(0.85, 25.0, 2.6), Vector3(-0.90, 26.0, 2.6), Vector3(PI, 22.0, 5.0),
]
const DETAIL_UNTIL := 11.5
## How many times the red weed splits.
const FORKS := 5


## Collects the points of one plant.
class Plant:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var places := PackedVector2Array()
	var fixed := PackedVector2Array()
	var looks := PackedColorArray()
	var index := PackedInt32Array()

	func point(at: Vector3, out_way: Vector3, side: Vector3, uv: Vector2, hold: Vector2, look: Color) -> void:
		spots.append(at)
		normals.append(out_way)
		tangents.append_array([side.x, side.y, side.z, 1.0])
		places.append(uv)
		fixed.append(hold)
		looks.append(look)

	## Two triangles between the last rows of points.
	func join(first: int, columns: int, rows: int) -> void:
		for row in rows:
			for column in columns:
				var a := first + row * (columns + 1) + column
				var b := a + columns + 1
				index.append_array([a, b, a + 1, a + 1, b, b + 1])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = spots
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = places
		arrays[Mesh.ARRAY_TEX_UV2] = fixed
		arrays[Mesh.ARRAY_COLOR] = looks
		arrays[Mesh.ARRAY_INDEX] = index
		var made := ArrayMesh.new()
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return made


## The shape of one leaf.
class Blade:
	var kind := Leaf.KELP
	var long := 0.5
	var wide := 0.05
	var columns := 2
	var rows := 5
	## Where it is the widest: under 1 is near the foot.
	var belly := 0.7
	## The edges go up and down like a curtain.
	var ruffle := 0.0
	var folds := 30.0
	## Radians that it bends over from foot to tip.
	var droop := 0.6
	## The two halves stand up a bit from the middle.
	var gutter := 0.0
	var fixed_at := 0.0
	var beat := 0.0
	var shade := 1.0


## Gives back the material for a shader, so Deep can move its clock.
var _look: Callable
var _reef: Reef
var _dice: RandomNumberGenerator


func build(look: Callable, reef: Reef, dice: RandomNumberGenerator) -> void:
	_look = look
	_reef = reef
	_dice = dice
	_plant_kelp()
	_plant_sugar()
	_plant_grass()
	_plant_red()
	_plant_anemones()


func _material(settings: Dictionary) -> ShaderMaterial:
	var made: ShaderMaterial = _look.call(preload("res://shaders/leaf.gdshader"))
	made.set_shader_parameter("skin", preload("res://reef/leaves.png"))
	made.set_shader_parameter("bumps", preload("res://reef/leaves_bumps.png"))
	for key: String in settings:
		made.set_shader_parameter(key, settings[key])
	return made


## places: x and z of the plant, and y is how big.
func _many(mesh: Mesh, places: Array[Vector3], tall: float, look: ShaderMaterial, lean: float = 0.0) -> void:
	# in four parts, then only the ones in front of you are drawn
	for quarter in 4:
		var mine: Array[Vector3] = []
		for at in places:
			if (1 if at.x > 0.0 else 0) + (2 if at.z > 0.0 else 0) == quarter:
				mine.append(at)
		if not mine.is_empty():
			_add_group(mesh, mine, tall, look, lean)


func _add_group(mesh: Mesh, places: Array[Vector3], tall: float, look: ShaderMaterial, lean: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = places.size()
	for n in places.size():
		var at := places[n]
		var up := Vector3.UP.lerp(_reef.slope(at.x, at.z), lean).normalized()
		var turn := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, _dice.randf() * TAU)
		many.set_instance_transform(n, Transform3D(turn.scaled(Vector3.ONE * at.y), Vector3(at.x, _reef.ground(at.x, at.z) - 0.02, at.z)))
		many.set_instance_custom_data(n, Color(_dice.randf(), tall, _dice.randf(), _dice.randf()))
	# the shader moves them, so the engine needs some room around it
	many.custom_aabb = many.get_aabb().grow(2.8)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


static func add_blade(plant: Plant, leaf: Blade, from: Vector3, grow: Vector3, side: Vector3) -> void:
	var first := plant.spots.size()
	var at := from
	for row in leaf.rows + 1:
		var part := float(row) / leaf.rows
		var way := grow.rotated(side, -leaf.droop * part)
		var face := side.cross(way).normalized()
		if row > 0:
			at += way * leaf.long / leaf.rows
		var wide := leaf.wide * pow(maxf(sin(PI * pow(lerpf(0.04, 1.0, part), leaf.belly)), 0.0), 0.75)
		for column in leaf.columns + 1:
			var across := column * 2.0 / leaf.columns - 1.0
			var edge := across * across
			var wave := leaf.ruffle * edge * sin(part * leaf.folds + signf(across) * 1.1 + leaf.beat * TAU) * smoothstep(0.0, 0.15, part)
			var spot := at + side * across * wide + face * (wave + leaf.gutter * edge * wide)
			var turned := (face - side * across * leaf.gutter - way * wave * 6.0).normalized()
			var uv := Vector2((leaf.kind + 0.5 + across * 0.46) / 4.0, 1.0 - clampf(part, 0.01, 0.99))
			# the foot of a leaf is between the others, there it is darker
			var look := Color(leaf.beat, leaf.shade * lerpf(0.55, 1.0, minf(part * 2.5, 1.0)), 0.0, minf(leaf.long * 0.5, 1.0))
			plant.point(spot, turned, side, uv, Vector2(leaf.fixed_at, part), look)
	plant.join(first, leaf.columns, leaf.rows)


## A round stem through these points. kind is the column of its colour.
static func add_tube(plant: Plant, line: PackedVector3Array, thick: PackedFloat32Array, hold: PackedVector2Array, kind: Leaf, look: Color, sides: int = 3) -> void:
	var first := plant.spots.size()
	for n in line.size():
		var way := (line[mini(n + 1, line.size() - 1)] - line[maxi(n - 1, 0)]).normalized()
		var side := way.cross(Vector3(0.31, 0.11, 0.94)).normalized()
		for corner in sides + 1:
			var out := side.rotated(way, TAU * corner / sides)
			var uv := Vector2((kind + 0.1 + 0.8 * corner / sides) / 4.0, 1.0 - fposmod(n * 0.21, 0.9) - 0.05)
			plant.point(line[n] + out * thick[n], out, out.cross(way), uv, hold[n], look)
	plant.join(first, sides, line.size() - 1)


## One giant kelp: a few stems around each other, and on each stem leaf after leaf with its own ball of air.
func _kelp(tall: float, stems: int, fine: bool) -> ArrayMesh:
	var plant := Plant.new()
	for stem in stems:
		var turn := TAU * stem / stems + _dice.randf()
		var top := tall * (1.0 if stem == 0 else _dice.randf_range(0.55, 0.92))
		var line := PackedVector3Array()
		var thick := PackedFloat32Array()
		var hold := PackedVector2Array()
		var steps := int(top / (0.35 if fine else 0.9)) + 1
		for n in steps + 1:
			var high := top * n / steps
			line.append(_on_stem(turn, high))
			thick.append(lerpf(0.011, 0.005, high / top) * (1.0 if fine else 1.5))
			hold.append(Vector2(high, 0.0))
		add_tube(plant, line, thick, hold, Leaf.KELP, Color(0.0, 0.75, 0.0, 0.0))
		var gap := 0.17 if fine else 0.36
		var high := 0.35
		var count := 0
		while high < top:
			var part := high / top
			# each next leaf is on the other side
			var way := Vector3.RIGHT.rotated(Vector3.UP, turn + count * 2.6 + _dice.randf_range(-0.5, 0.5))
			_kelp_leaf(plant, _on_stem(turn, high), way, high, part, fine)
			# close together at the top, where the light is
			high += gap * lerpf(1.25, 0.55, part) * _dice.randf_range(0.8, 1.2)
			count += 1
	return plant.mesh()


static func _on_stem(turn: float, high: float) -> Vector3:
	var out := 0.05 + 0.16 * smoothstep(0.0, 2.5, high)
	return Vector3(cos(turn + high * 0.7) * out, high, sin(turn + high * 0.7) * out)


func _kelp_leaf(plant: Plant, at: Vector3, way: Vector3, high: float, part: float, fine: bool) -> void:
	var leaf := Blade.new()
	leaf.long = lerpf(0.34, 0.62, sin(PI * minf(part + 0.15, 1.0))) * _dice.randf_range(0.8, 1.2)
	leaf.wide = leaf.long * _dice.randf_range(0.085, 0.12) * (1.0 if fine else 1.6)
	leaf.rows = 4 if fine else 3
	leaf.belly = 0.62
	leaf.ruffle = 0.012
	leaf.folds = 26.0
	leaf.droop = _dice.randf_range(0.5, 1.5)
	leaf.gutter = 0.35
	leaf.fixed_at = high
	leaf.beat = _dice.randf()
	leaf.shade = lerpf(0.60, 1.0, part)
	var grow := (way + Vector3.UP * _dice.randf_range(0.35, 1.1)).normalized()
	var side := grow.cross(Vector3.UP).normalized().rotated(grow, _dice.randf_range(-0.7, 0.7))
	var from := at
	if fine:
		var line := PackedVector3Array([at, at + grow * 0.035, at + grow * 0.075])
		var hold := PackedVector2Array([Vector2(high, 0.0), Vector2(high, 0.0), Vector2(high, 0.0)])
		add_tube(plant, line, PackedFloat32Array([0.003, 0.0135, 0.003]), hold, Leaf.SUGAR, Color(0.0, leaf.shade, 0.0, 0.0), 4)
		from = line[2]
	add_blade(plant, leaf, from, grow, side)


func _plant_kelp() -> void:
	var near: Array[Vector3] = []
	var far: Array[Vector3] = []
	for forest in FORESTS:
		var middle := Reef.around(forest.x, forest.y)
		for n in int(3.0 + forest.z * 3.2):
			var away := Vector2(_dice.randfn(), _dice.randfn()) * forest.z * 0.62
			var at := Vector3(middle.x + away.x, _dice.randf_range(0.72, 1.12), middle.z + away.y)
			if _reef.is_taken(at.x, at.z, 0.35) or Reef.hides_name(at.x, at.z, 0.9) or Vector2(at.x, at.z).length() < 5.0:
				continue
			(near if Vector2(at.x, at.z).length() < DETAIL_UNTIL else far).append(at)
			_reef.darken(at.x, at.z, 0.9, Color(0.10, 0.16, 0.12, 0.40))
	var look := _material({ "limp": 0.24, "beats": 0.10 })
	# two different ones, so a forest is not a row of copies
	for kind in 2:
		var tall: float = [7.4, 5.2][kind]
		var mine := func(_at: Vector3, n: int) -> bool: return n % 2 == kind
		_many(_kelp(tall, 3, true), _pick(near, mine), tall, look)
		_many(_kelp(tall, 3, false), _pick(far, mine), tall, look)


static func _pick(places: Array[Vector3], good: Callable) -> Array[Vector3]:
	var picked: Array[Vector3] = []
	for n in places.size():
		if good.call(places[n], n):
			picked.append(places[n])
	return picked


## Sugar kelp: a bunch of long crinkled leaves with edges like a curtain.
func _plant_sugar() -> void:
	var look := _material({ "beats": 0.07, "gloss": 0.3 })
	for kind in 3:
		var plant := Plant.new()
		for n in 5 + kind:
			var leaf := Blade.new()
			leaf.kind = Leaf.SUGAR
			leaf.long = _dice.randf_range(0.7, 1.35)
			leaf.wide = _dice.randf_range(0.065, 0.10)
			leaf.columns = 4
			leaf.rows = 16
			leaf.belly = 0.55
			leaf.ruffle = 0.030
			leaf.folds = _dice.randf_range(15.0, 21.0)
			leaf.droop = _dice.randf_range(0.5, 1.5)
			leaf.beat = _dice.randf()
			var way := Vector3.RIGHT.rotated(Vector3.UP, n * 2.4 + _dice.randf())
			var grow := (way * _dice.randf_range(0.15, 0.55) + Vector3.UP).normalized()
			add_blade(plant, leaf, way * 0.03, grow, grow.cross(Vector3.UP).normalized())
		var places: Array[Vector3] = []
		for n in 17:
			var at := _reef.beside_stone(_dice) if n % 3 > 0 else Reef.around(_dice.randf() * TAU, _dice.randf_range(3.2, 17.0))
			if not _reef.is_taken(at.x, at.z, 0.05):
				places.append(Vector3(at.x, _dice.randf_range(0.65, 1.15), at.z))
				_reef.darken(at.x, at.z, 0.55, Color(0.10, 0.13, 0.08, 0.6))
		_many(plant.mesh(), places, 1.0, look, 0.5)


## Meadows of sea grass, with open sand between them.
func _plant_grass() -> void:
	var patches := FastNoiseLite.new()
	patches.seed = 5
	patches.frequency = 0.11
	var tufts: Array[Mesh] = []
	for kind in 2:
		var plant := Plant.new()
		for n in BLADES:
			var leaf := Blade.new()
			leaf.kind = Leaf.GRASS
			leaf.long = _dice.randf_range(0.28, 0.72)
			leaf.wide = _dice.randf_range(0.0055, 0.0085)
			leaf.columns = 1
			leaf.rows = 3
			leaf.belly = 0.5
			leaf.droop = _dice.randf_range(0.1, 0.9)
			leaf.beat = _dice.randf()
			leaf.shade = _dice.randf_range(0.7, 1.0)
			var way := Vector3.RIGHT.rotated(Vector3.UP, _dice.randf() * TAU)
			var grow := (way * _dice.randf_range(0.05, 0.35) + Vector3.UP).normalized()
			add_blade(plant, leaf, way * _dice.randf_range(0.0, 0.17), grow, grow.cross(way.rotated(Vector3.UP, 1.3)).normalized())
		tufts.append(plant.mesh())
	var places: Array[Vector3] = []
	for n in TUFTS * 8:
		if places.size() >= TUFTS:
			break
		var away := sqrt(_dice.randf()) * 19.0
		var at := Reef.around(_dice.randf() * TAU, away)
		var thick := patches.get_noise_2d(at.x, at.z) * 2.2 - 0.10 + _dice.randf_range(-0.22, 0.22)
		if thick < 0.0 or away < 2.1 or _reef.is_taken(at.x, at.z, 0.10):
			continue
		places.append(Vector3(at.x, lerpf(0.65, 1.25, clampf(thick, 0.0, 1.0)), at.z))
		_reef.darken(at.x, at.z, 0.62, Color(0.09, 0.15, 0.07, 0.38))
	var look := _material({ "beats": 0.05, "gone_at": 24.0, "gloss": 0.35 })
	for kind in 2:
		_many(tufts[kind], _pick(places, func(_at: Vector3, n: int) -> bool: return n % 2 == kind), 1.0, look, 0.6)


## Red weed on and around the stones, it splits in two again and again.
func _plant_red() -> void:
	var plant := Plant.new()
	for n in 6:
		var way := Vector3.RIGHT.rotated(Vector3.UP, n * 2.4)
		_fork(plant, way * 0.012, (way * 0.5 + Vector3.UP).normalized(), 0.0, 0.062, _dice.randf(), FORKS, 0.003)
	var places: Array[Vector3] = []
	for n in 40:
		var at := _reef.beside_stone(_dice)
		if not _reef.is_taken(at.x, at.z, -0.15):
			places.append(Vector3(at.x, _dice.randf_range(0.7, 1.5), at.z))
	_many(plant.mesh(), places, 1.0, _material({ "beats": 0.05, "own": Color(0.62, 0.17, 0.19), "gone_at": 26.0 }), 0.7)


func _fork(plant: Plant, at: Vector3, grow: Vector3, done: float, long: float, beat: float, left: int, wide: float) -> void:
	var side := grow.cross(Vector3(0.2, 0.3, 0.9)).normalized().rotated(grow, beat * 5.0 + left)
	var end := at + grow * long
	var until := done + 1.0 / (FORKS + 1)
	var first := plant.spots.size()
	var face := side.cross(grow).normalized()
	for row in 2:
		var spot := at if row == 0 else end
		var half := wide if row == 0 else wide * 1.9
		for across: float in [-1.0, 1.0]:
			var uv := Vector2((Leaf.PLAIN + 0.5 + across * 0.2) / 4.0, 0.95 - (done if row == 0 else until) * 0.9)
			plant.point(spot + side * across * half, face, side, uv, Vector2(0.0, done if row == 0 else until), Color(beat, lerpf(0.5, 1.0, done), 0.0, 0.2))
	plant.join(first, 1, 1)
	if left > 0:
		for way: float in [-1.0, 1.0]:
			var turned := grow.rotated(face, way * _dice.randf_range(0.28, 0.55)).rotated(side, _dice.randf_range(-0.4, 0.4))
			# it starts inside of the old one, so you see no gap
			_fork(plant, end - turned * wide * 1.2, turned, until, long * _dice.randf_range(0.70, 0.95), beat, left - 1, wide * 1.15)


## A crown of soft fingers that wave.
func _plant_anemones() -> void:
	var plant := Plant.new()
	for ring in 3:
		var count: int = [7, 12, 17][ring]
		for n in count:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * n / count + ring * 0.4 + _dice.randf_range(-0.1, 0.1))
			var grow := (Vector3.UP + way * (0.20 + ring * 0.50)).normalized()
			var long := _dice.randf_range(0.065, 0.095)
			var from := way * (0.014 + ring * 0.022) + Vector3.UP * (0.085 - ring * 0.008)
			var line := PackedVector3Array()
			var thick := PackedFloat32Array()
			var hold := PackedVector2Array()
			for step in 5:
				var part := step / 4.0
				line.append(from + grow.rotated(way.cross(Vector3.UP).normalized(), part * 0.45) * long * part)
				thick.append([0.0085, 0.0080, 0.0074, 0.0078, 0.0030][step])
				hold.append(Vector2(0.0, part))
			add_tube(plant, line, thick, hold, Leaf.PLAIN, Color(_dice.randf(), _dice.randf_range(0.75, 1.0), 0.0, 0.08), 4)
	var body := PackedVector3Array([Vector3.ZERO, Vector3.UP * 0.02, Vector3.UP * 0.08, Vector3.UP * 0.09])
	var still := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	add_tube(plant, body, PackedFloat32Array([0.085, 0.06, 0.075, 0.01]), still, Leaf.PLAIN, Color(0.0, 0.5, 0.0, 0.0), 10)
	var places: Array[Vector3] = []
	for n in 16:
		var at := _reef.beside_stone(_dice)
		if not _reef.is_taken(at.x, at.z, -0.1):
			places.append(Vector3(at.x, _dice.randf_range(1.2, 2.2), at.z))
	_many(plant.mesh(), places, 1.0, _material({ "beats": 0.30, "own": Color(0.88, 0.62, 0.66), "gloss": 0.15, "rough": 0.15, "gone_at": 26.0 }), 1.0)
