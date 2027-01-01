# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Reef
extends Node3D
## Stones with coral, treasure chests, and what fell off the ships. A chest opens when you come near.

const COIN := 0.021
## Metres for the whole picture that says how dark the sand is.
const SHADE_WIDE := 64.0
const SHADE_SIZE := 768
const OPEN_AT := 4.2
const CLOSE_AT := 6.5
const WIDE_OPEN := 1.95
const LID_SPEED := 0.55
## Coral with a lot of spikes only grows closer than this, further you do not see them and they are heavy to draw.
const SPIKES_UNTIL := 9.0
const NEAR_KINDS: Array[String] = ["table", "staghorn", "brain", "finger", "staghorn", "table"]
const FAR_KINDS: Array[String] = ["brain", "finger", "finger"]
## Inside of a chest, half of it.
const INSIDE := Vector2(0.43, 0.215)
const FULL_TO := 0.335

## Angle from straight ahead, how far, how wide. Between the wrecks, not in front of them.
const STONES: Array[Vector3] = [
	Vector3(-0.62, 4.6, 1.15), Vector3(0.66, 6.4, 1.4), Vector3(1.75, 4.9, 1.2), Vector3(-1.80, 5.6, 1.5), Vector3(2.95, 5.2, 1.3),
	Vector3(-2.75, 8.2, 1.6), Vector3(0.62, 13.0, 2.0), Vector3(-0.60, 12.5, 2.0), Vector3(1.78, 12.5, 2.0), Vector3(-1.75, 13.0, 2.0),
	Vector3(2.90, 17.5, 2.4), Vector3(-2.95, 18.5, 2.4), Vector3(0.10, 25.5, 2.6), Vector3(1.20, 27.0, 2.6), Vector3(-1.20, 27.0, 2.6),
]
## The same, and z is how far it is turned away from you.
const CHESTS: Array[Vector3] = [Vector3(0.36, 3.0, -0.35), Vector3(-1.38, 4.4, 0.5), Vector3(2.45, 4.6, -0.5), Vector3(-2.98, 10.6, 0.3), Vector3(0.48, 16.0, 0.2)]
const CANNONS: Array[Vector3] = [Vector3(-0.22, 6.0, 1.0), Vector3(1.35, 6.3, 2.5), Vector3(-2.2, 6.6, 0.4), Vector3(0.575, 10.0, 0.3)]
const BARRELS: Array[Vector3] = [Vector3(0.62, 4.1, 0.4), Vector3(0.74, 4.5, 2.0), Vector3(-1.1, 6.0, 1.2), Vector3(2.15, 5.6, 0.2), Vector3(-2.35, 5.0, 2.4), Vector3(0.1, 14.5, 1.0)]

## Coral in the colours that it has when it lives: the old parts, the young tips, and how fast it goes over.
const LIVING: Array[Array] = [
	[Color(0.62, 0.40, 0.20), Color(0.96, 0.86, 0.62)],
	[Color(0.45, 0.30, 0.48), Color(0.86, 0.70, 0.92)],
	[Color(0.52, 0.48, 0.20), Color(0.84, 0.86, 0.52)],
	[Color(0.66, 0.33, 0.27), Color(0.98, 0.72, 0.58)],
	[Color(0.30, 0.42, 0.40), Color(0.62, 0.86, 0.80)],
]


class Chest:
	var node := Node3D.new()
	var lid := Node3D.new()
	var wanted := false
	## 0 is closed, 1 is open.
	var part := 0.0


var chests: Array[Chest] = []

var _look: Callable
var _ground: Callable
var _dice: RandomNumberGenerator
var _taken: Array[Vector3] = []
var _dark: Image
var _blobs: Dictionary[String, Image] = {}
var _looks: Dictionary[String, ShaderMaterial] = {}
var _meshes: Dictionary[String, Array] = {}


func build(look: Callable, ground_at: Callable, dice: RandomNumberGenerator) -> void:
	_look = look
	_ground = ground_at
	_dice = dice
	_dark = Image.create(SHADE_SIZE, SHADE_SIZE, false, Image.FORMAT_RGBA8)
	_dark.fill(Color.WHITE)
	for spot in CHESTS:
		_taken.append(_circle(spot, 0.65))
	for spot in CANNONS:
		_taken.append(_circle(spot, 0.9))
	for spot in BARRELS:
		_taken.append(_circle(spot, 0.45))
	_taken.append(_circle(Vector3(TrashNet.SPOT.x, TrashNet.SPOT.y, 0.0), TrashNet.WIDE + 0.1))
	_add_stones()
	_add_cannons()
	_add_barrels()
	_add_chests()
	var net := around(TrashNet.SPOT.x, TrashNet.SPOT.y)
	darken(net.x, net.z, 1.9, Color(0.03, 0.05, 0.05, 0.7))
	_add_small_things()
	_meshes.clear()


## A place seen from the middle. 0 is straight ahead.
static func around(angle: float, away: float) -> Vector3:
	return Vector3(sin(angle), 0.0, -cos(angle)) * away


static func _circle(spot: Vector3, wide: float) -> Vector3:
	var at := around(spot.x, spot.y)
	return Vector3(at.x, wide, at.z)


func ground(x: float, z: float) -> float:
	return _ground.call(x, z)


## Which way is up for the sand here.
func slope(x: float, z: float) -> Vector3:
	return Vector3(ground(x - 0.2, z) - ground(x + 0.2, z), 0.4, ground(x, z - 0.2) - ground(x, z + 0.2)).normalized()


## True when a stone, a chest or a wreck is there already.
func is_taken(x: float, z: float, room: float) -> bool:
	for circle in _taken:
		if Vector2(x - circle.x, z - circle.z).length() < circle.y + room:
			return true
	return is_in_wreck(x, z, room)


## True when a ship can lie here. Each one lies a bit turned, so there is room for that too.
static func is_in_wreck(x: float, z: float, room: float) -> bool:
	for spot in Deep.SPOTS:
		var at := around(spot.x, spot.y)
		var from := Vector2(x - at.x, z - at.z).rotated(-spot.x)
		var big := 1.0 if spot.y == Deep.NEAR else 1.25
		if absf(from.x) < 5.0 * big + room and absf(from.y) < 2.2 * big + room:
			return true
	return false


## True when something high here hides the name of a wreck, for who stands in the middle.
static func hides_name(x: float, z: float, room: float) -> bool:
	var away := Vector2(x, z).length()
	for spot in Deep.SPOTS:
		var near := spot.y == Deep.NEAR
		var side := absf(angle_difference(atan2(x, -z), spot.x)) * away
		if away < spot.y and side < (0.22 if near else 0.13) * away + room:
			return true
	return false


## A place next to one of the stones, for plants that hold on to them.
func beside_stone(dice: RandomNumberGenerator) -> Vector3:
	var stone := STONES[dice.randi() % STONES.size()]
	return around(stone.x, stone.y) + around(dice.randf() * TAU, stone.z * dice.randf_range(0.55, 1.35))


## Makes the sand darker around something that lies on it.
func darken(x: float, z: float, wide: float, colour: Color) -> void:
	var size := int(wide * 2.0 * SHADE_SIZE / SHADE_WIDE)
	if size < 2:
		return
	var spot := _soft_blob(size, colour)
	var middle := Vector2i(int((x / SHADE_WIDE + 0.5) * SHADE_SIZE), int((z / SHADE_WIDE + 0.5) * SHADE_SIZE))
	_dark.blend_rect(spot, Rect2i(Vector2i.ZERO, spot.get_size()), middle - spot.get_size() / 2)


## Call it when everything lies and grows where it has to be.
func shade_picture() -> ImageTexture:
	_dark.generate_mipmaps()
	var made := ImageTexture.create_from_image(_dark)
	_dark = null
	_blobs.clear()
	return made


## The same size and colour comes back hundreds of times, so they are kept.
func _soft_blob(size: int, colour: Color) -> Image:
	var key := "%d %s" % [size, colour.to_html()]
	if not _blobs.has(key):
		var made := Image.create(size, size, false, Image.FORMAT_RGBA8)
		var half := size * 0.5
		for y in size:
			for x in size:
				var away := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
				made.set_pixel(x, y, Color(colour, colour.a * (1.0 - smoothstep(0.25, 1.0, away))))
		_blobs[key] = made
	return _blobs[key]


## All the parts of a model: mesh, name and where it sits.
func _parts(model: String) -> Array:
	if not _meshes.has(model):
		var scene := (load("res://reef/%s.gltf" % model) as PackedScene).instantiate()
		var found := []
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var points: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if model == "rocks" else PackedVector3Array()
			found.append({ "points": points, "mesh": part.mesh, "name": str(part.name), "at": part.transform })
		scene.free()
		_meshes[model] = found
	return _meshes[model]


func _skin(model: String, settings: Dictionary = {}) -> ShaderMaterial:
	if not _looks.has(model):
		var made: ShaderMaterial = _look.call(preload("res://shaders/reef.gdshader"))
		made.set_shader_parameter("skin", load("res://reef/%s.jpg" % model))
		made.set_shader_parameter("bumps", load("res://reef/%s_bumps.jpg" % model))
		for key: String in settings:
			made.set_shader_parameter(key, settings[key])
		_looks[model] = made
	return _looks[model]


## foot: how deep its own zero is under the sand.
func _add(mesh: Mesh, look: ShaderMaterial, at: Transform3D, foot: float, parent: Node3D = self, colours: Array = []) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = look
	part.transform = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# far away in the mist nobody counts the spikes
	part.lod_bias = 0.6 if Vector2(at.origin.x, at.origin.z).length() < SPIKES_UNTIL else 0.25
	parent.add_child(part)
	part.set_instance_shader_parameter("foot", foot)
	if not colours.is_empty():
		part.set_instance_shader_parameter("tint", colours[0])
		part.set_instance_shader_parameter("tip", colours[1])
	return part


func _add_stones() -> void:
	var look := _skin("rocks", { "grown": 0.6 })
	for stone in STONES:
		var middle := around(stone.x, stone.y)
		_taken.append(Vector3(middle.x, stone.z * 0.62, middle.z))
		darken(middle.x, middle.z, stone.z * 1.35, Color(0.03, 0.05, 0.05, 0.75))
		for n in 3:
			var away := around(_dice.randf() * TAU, 0.0 if n == 0 else stone.z * _dice.randf_range(0.45, 0.75))
			var size := stone.z * (0.42 if n == 0 else _dice.randf_range(0.17, 0.28))
			var at := middle + away
			at.y = ground(at.x, at.z) + size * 0.12
			var turn := Basis.from_euler(Vector3(_dice.randf_range(-0.25, 0.25), _dice.randf() * TAU, _dice.randf_range(-0.25, 0.25)))
			var part: Dictionary = _parts("rocks")[_dice.randi() % _parts("rocks").size()]
			_add(part.mesh, look, Transform3D(turn.scaled(Vector3.ONE * size), at), ground(at.x, at.z) - at.y)
			_grow_coral(part.points, turn, size, at, 2 if n == 0 else 1)


## Puts coral on top of a stone. It looks for the highest points of the stone itself, so nothing floats.
func _grow_coral(points: PackedVector3Array, turn: Basis, size: float, at: Vector3, count: int) -> void:
	var placed: Array[Vector3] = []
	for n in count:
		var best := Vector3.DOWN * INF
		for tries in 90:
			var spot := turn * points[_dice.randi() % points.size()] * size
			var free := placed.all(func(other: Vector3) -> bool: return Vector2(other.x - spot.x, other.z - spot.z).length() > size * 0.95)
			if free and spot.y > best.y:
				best = spot
		if best.y == -INF:
			return
		placed.append(best)
		var near := Vector2(at.x, at.z).length() < SPIKES_UNTIL
		var kinds := NEAR_KINDS if near else FAR_KINDS
		var kind := kinds[_dice.randi() % kinds.size()]
		var big: float = { "table": 0.72, "staghorn": 0.80, "brain": 0.46, "finger": 0.70 }[kind] * clampf(size * 1.9, 0.45, 1.0) * _dice.randf_range(0.8, 1.2)
		var colours: Array = LIVING[_dice.randi() % LIVING.size()]
		var lean := Basis.from_euler(Vector3(_dice.randf_range(-0.15, 0.15), _dice.randf() * TAU, _dice.randf_range(-0.15, 0.15)))
		var place := Transform3D(lean.scaled(Vector3.ONE * big), at + best - Vector3.UP * big * 0.07)
		_add(_parts(kind)[0].mesh, _skin(kind, { "alive": 1.0 }), place, -1.0, self, colours)


func _add_cannons() -> void:
	var look := _skin("cannon", { "grown": 0.7, "gloss": 0.25 })
	for n in CANNONS.size():
		var spot := CANNONS[n]
		var at := around(spot.x, spot.y)
		darken(at.x, at.z, 1.3, Color(0.03, 0.05, 0.05, 0.7))
		var up := Basis(Quaternion(Vector3.UP, slope(at.x, at.z)))
		if n % 2 == 1:
			# this one still has its wheels, and fell over to one side
			at.y = ground(at.x, at.z) - 0.10
			var place := Transform3D(up * Basis(Vector3.UP, spot.z) * Basis(Vector3.BACK, 0.22), at)
			for part: Dictionary in _parts("cannon"):
				_add(part.mesh, look, place * part.at, 0.10)
			continue
		for part: Dictionary in _parts("cannon"):
			if part.name.contains("barrel"):
				var box: AABB = part.mesh.get_aabb()
				at.y = ground(at.x, at.z) + 0.03
				var place := Transform3D(up * Basis(Vector3.UP, spot.z) * Basis(Vector3.RIGHT, -0.10), at)
				_add(part.mesh, look, place.translated_local(-box.get_center()), ground(at.x, at.z) - (place * -box.get_center()).y)


func _add_barrels() -> void:
	var look := _skin("barrel", { "grown": 0.8 })
	for n in BARRELS.size():
		var spot := BARRELS[n]
		var at := around(spot.x, spot.y)
		darken(at.x, at.z, 0.75, Color(0.03, 0.05, 0.05, 0.75))
		var level := ground(at.x, at.z)
		var place := Transform3D(Basis(Vector3.UP, spot.z) * Basis(Vector3.RIGHT, 0.20), at + Vector3.UP * (level - 0.16))
		if n % 3 != 1:
			# on its side, half in the sand
			place = Transform3D(Basis(Vector3.UP, spot.z) * Basis(Vector3.RIGHT, PI * 0.5 + 0.12), at + Vector3.UP * (level + 0.20))
		_add(_parts("barrel")[0].mesh, look, place * (_parts("barrel")[0].at as Transform3D), level - place.origin.y)


func _add_chests() -> void:
	var look := _skin("chest", { "grown": 0.45, "gloss": 0.2 })
	var pile: ShaderMaterial = _look.call(preload("res://shaders/gold.gdshader"))
	pile.set_shader_parameter("relief", preload("res://reef/coins.png"))
	var heap := _make_heap()
	var coins: Array[Transform3D] = []
	for spot in CHESTS:
		var chest := Chest.new()
		var at := around(spot.x, spot.y)
		darken(at.x, at.z, 1.0, Color(0.03, 0.05, 0.05, 0.8))
		at.y = ground(at.x, at.z) - 0.07
		var up := Basis(Quaternion(Vector3.UP, slope(at.x, at.z).lerp(Vector3.UP, 0.3).normalized()))
		# the lock looks at you, and it sank a bit deeper on one side
		var turn := up * Basis(Vector3.UP, -spot.x + spot.z) * Basis(Vector3.BACK, _dice.randf_range(-0.10, 0.10))
		chest.node.transform = Transform3D(turn, at)
		add_child(chest.node)
		chest.node.add_child(chest.lid)
		for part: Dictionary in _parts("chest"):
			if part.name.contains("lid"):
				chest.lid.position = (part.at as Transform3D).origin
		for part: Dictionary in _parts("chest"):
			var on_lid: bool = part.name.contains("lid") or part.name.contains("lock")
			var place: Transform3D = part.at
			if on_lid:
				place.origin -= chest.lid.position
			_add(part.mesh, look, place, 0.07 if not on_lid else -1.0, chest.lid if on_lid else chest.node)
		var gold := _add(heap, pile, Transform3D.IDENTITY, 0.0, chest.node)
		gold.position.y = FULL_TO
		for n in 46:
			var spread := Vector2(_dice.randf_range(-0.9, 0.9), _dice.randf_range(-0.85, 0.85))
			var on_heap := Vector3(spread.x * INSIDE.x, FULL_TO + _heap(spread) + 0.006, spread.y * INSIDE.y)
			coins.append(chest.node.transform * Transform3D(_lying(0.45), on_heap))
		_spill(chest.node.transform, coins)
		_add_goblets(chest.node)
		chests.append(chest)
	_add_coins(coins)


## One without gold that never opens, for the trash.
func add_closed_chest(parent: Node3D) -> Array[MeshInstance3D]:
	var look := _skin("chest")
	var made: Array[MeshInstance3D] = []
	for part: Dictionary in _parts("chest"):
		if not part.name.contains("handle"):
			made.append(_add(part.mesh, look, part.at, -1.0, parent))
	return made


func _lying(wild: float) -> Basis:
	return Basis.from_euler(Vector3(_dice.randfn() * wild, _dice.randf() * TAU, _dice.randfn() * wild))


## Gold that fell out, most of it just in front of the chest.
func _spill(chest: Transform3D, coins: Array[Transform3D]) -> void:
	for n in 44:
		var side := _dice.randfn() * 0.30
		var at := chest * Vector3(side, 0.0, 0.30 + absf(_dice.randfn()) * 0.30)
		at.y = ground(at.x, at.z) + 0.004
		var up := Basis(Quaternion(Vector3.UP, slope(at.x, at.z)))
		# a few stand straight up in the sand
		coins.append(Transform3D(up * _lying(1.1 if n % 9 == 0 else 0.20), at))


func _add_goblets(chest: Node3D) -> void:
	var look := _skin("goblet", { "gloss": 1.8, "alive": 1.0 })
	var mesh: Mesh = _parts("goblet")[0].mesh
	var shine := [Color(1.0, 0.72, 0.30), Color(1.0, 0.72, 0.30)]
	var in_chest := Transform3D(Basis.from_euler(Vector3(0.9, _dice.randf() * TAU, 0.5)), Vector3(_dice.randf_range(-0.25, 0.25), FULL_TO + 0.03, 0.02))
	_add(mesh, look, in_chest, -1.0, chest, shine)
	var at := chest.transform * Vector3(0.62, 0.0, 0.42)
	at.y = ground(at.x, at.z) + 0.045
	_add(mesh, look, Transform3D(Basis.from_euler(Vector3(PI * 0.5 + 0.1, _dice.randf() * TAU, 0.0)), at), -0.045, self, shine)


## How high the gold is, from the edge (-1) over the middle (0) to the other edge (1).
static func _heap(at: Vector2) -> float:
	return 0.115 * (1.0 - at.x * at.x) * (1.0 - at.y * at.y) + 0.012 * sin(at.x * 7.0 + 1.0) * cos(at.y * 4.0)


func _make_heap() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const WIDE := 14
	const DEEP := 8
	for z in DEEP + 1:
		for x in WIDE + 1:
			var at := Vector2(x * 2.0 / WIDE - 1.0, z * 2.0 / DEEP - 1.0)
			tool.set_uv(Vector2(at.x * INSIDE.x, at.y * INSIDE.y) / 0.72)
			tool.add_vertex(Vector3(at.x * INSIDE.x, _heap(at), at.y * INSIDE.y))
	for z in DEEP:
		for x in WIDE:
			var a := z * (WIDE + 1) + x
			for corner: int in [a, a + 1, a + WIDE + 1, a + 1, a + WIDE + 2, a + WIDE + 1]:
				tool.add_index(corner)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit()


## One coin: the face, and a thin edge.
static func _make_coin() -> ArrayMesh:
	const SIDES := 12
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [1.0, -1.0]:
		tool.set_normal(Vector3.UP * face)
		tool.set_tangent(Plane(1.0, 0.0, 0.0, 1.0))
		for n in SIDES:
			var way := Vector2.from_angle(TAU * n / SIDES)
			tool.set_uv(way * 0.5 + Vector2.ONE * 0.5)
			tool.add_vertex(Vector3(way.x * COIN, 0.0016 * face, way.y * COIN))
	for n in range(1, SIDES - 1):
		for corner: int in [0, n, n + 1, SIDES, SIDES + n + 1, SIDES + n]:
			tool.add_index(corner)
	for n in SIDES + 1:
		var way := Vector2.from_angle(TAU * n / SIDES)
		tool.set_normal(Vector3(way.x, 0.0, way.y))
		tool.set_tangent(Plane(-way.y, 0.0, way.x, 1.0))
		tool.set_uv(Vector2.ONE * 0.5 + way * 0.46)
		for high: float in [0.0016, -0.0016]:
			tool.add_vertex(Vector3(way.x * COIN, high, way.y * COIN))
	for n in SIDES:
		var a := SIDES * 2 + n * 2
		for corner: int in [a, a + 1, a + 2, a + 2, a + 1, a + 3]:
			tool.add_index(corner)
	return tool.commit()


func _add_coins(places: Array[Transform3D]) -> void:
	var look: ShaderMaterial = _look.call(preload("res://shaders/gold.gdshader"))
	look.set_shader_parameter("relief", preload("res://reef/coin.png"))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _make_coin()
	many.instance_count = places.size()
	for n in places.size():
		many.set_instance_transform(n, places[n])
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = look
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Starfish, shells and loose stones.
func _add_small_things() -> void:
	var star := _skin("star", { "alive": 1.0 })
	for n in 16:
		var at := beside_stone(_dice) if n % 2 == 0 else around(_dice.randf() * TAU, _dice.randf_range(2.4, 9.0))
		_lay("star", star, at, _dice.randf_range(0.8, 1.5), 0.0, [[Color(0.85, 0.36, 0.14), Color(0.85, 0.36, 0.14)], [Color(0.24, 0.34, 0.72), Color(0.24, 0.34, 0.72)], [Color(0.72, 0.18, 0.20), Color(0.72, 0.18, 0.20)]][n % 3])
	var shell := _skin("shell", { "gloss": 0.5 })
	for n in 14:
		_lay("shell", shell, around(_dice.randf() * TAU, _dice.randf_range(2.2, 10.0)), _dice.randf_range(0.6, 1.3), 0.012, [Color.WHITE, Color.WHITE])
	var stone := _skin("rocks")
	for n in 34:
		var size := _dice.randf_range(0.025, 0.075)
		_lay("rocks", stone, beside_stone(_dice) if n % 3 > 0 else around(_dice.randf() * TAU, _dice.randf_range(2.2, 12.0)), size, -size * 0.1, [Color.WHITE, Color.WHITE])


func _lay(model: String, look: ShaderMaterial, at: Vector3, size: float, sunk: float, colours: Array) -> void:
	if is_taken(at.x, at.z, 0.02):
		return
	var place := Transform3D((Basis(Quaternion(Vector3.UP, slope(at.x, at.z))) * _lying(0.08)).scaled(Vector3.ONE * size), Vector3(at.x, ground(at.x, at.z) - sunk, at.z))
	_add(_parts(model)[_dice.randi() % _parts(model).size()].mesh, look, place, -0.06, self, colours)
	darken(at.x, at.z, 0.16, Color(0.03, 0.05, 0.05, 0.6))


## Call it each frame with your eyes in our own space. A chest opens for you, and closes when you go.
func watch(eye: Vector3, delta: float) -> void:
	for chest in chests:
		var away := chest.node.position.distance_to(eye)
		chest.wanted = away < (CLOSE_AT if chest.wanted else OPEN_AT)
		var goal := 1.0 if chest.wanted else 0.0
		if chest.part != goal:
			_turn_lid(chest, move_toward(chest.part, goal, delta * LID_SPEED))


## For who does not want moving things: all of them open, and they stay like that.
func stand_open() -> void:
	for chest in chests:
		_turn_lid(chest, 1.0)


static func _turn_lid(chest: Chest, part: float) -> void:
	chest.part = part
	chest.lid.rotation.x = -WIDE_OPEN * smoothstep(0.0, 1.0, part)
