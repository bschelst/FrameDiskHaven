# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Deep
extends Node3D
## The bottom of the sea. Every wreck is a big file that nobody changed for a year, and the net is the trash.

const HIGH := 11.0
const WIDE := 62.0
const RINGS := 40
const PARTS := 72
## Nobody misses a small file, and it makes no wreck.
const SMALLEST := 100_000
const NEAR := 11.0
const FAR := 21.5
## Radians from straight ahead, the biggest one first.
const SPOTS: Array[Vector2] = [
	Vector2(0.0, NEAR), Vector2(1.15, NEAR), Vector2(-1.15, NEAR), Vector2(2.35, NEAR), Vector2(-2.35, NEAR),
	Vector2(0.52, FAR), Vector2(-0.52, FAR), Vector2(1.65, FAR), Vector2(-1.65, FAR),
]
const FISH := 30
const SPECKS := 260


class Wreck:
	var id := -1
	var path := PackedByteArray()
	var node := Node3D.new()
	var parts: Array[MeshInstance3D] = []
	var label: Label3D
	var box := AABB()


var haven: Node
## False: the water stands still, for who does not want a moving background.
var moves := true:
	set(value):
		moves = value
		_run()
## Nobody has the headset on. Then it stops too, but everything stays as it is.
var asleep := false:
	set(value):
		asleep = value
		_run()
var wrecks: Array[Wreck] = []
var reef := Reef.new()
var garden := Garden.new()
var net := TrashNet.new()

var _clock := 0.0
var _looks: Array[ShaderMaterial] = []
var _speck_look: ShaderMaterial
var _bubbles := 0.0
var _hovered := -1
var _selected := -1
var _nothing: Label3D
var _hull: Mesh
var _masts: Mesh
var _hull_look: ShaderMaterial
var _mast_look: ShaderMaterial
var _glow_look: ShaderMaterial
var _built := false
var _hills := FastNoiseLite.new()


func _ready() -> void:
	visible = false
	set_process(false)
	set_notify_transform(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and visible:
		_place_light()


## Tells the shaders where the sea is now. Also needed when nothing moves but you swim.
func _place_light() -> void:
	var back := global_transform.affine_inverse()
	var turn := global_basis.orthonormalized()
	for look in _looks:
		look.set_shader_parameter("to_sea", back)
		look.set_shader_parameter("sea_turn", turn)


func _run() -> void:
	if _built and not moves:
		reef.stand_open()
	set_process(visible and moves and not asleep)


## Call it when the app starts, then diving itself goes without a hiccup.
func build() -> void:
	if _built:
		return
	_built = true
	_hills.seed = 12
	_hills.frequency = 0.045
	var dice := RandomNumberGenerator.new()
	dice.seed = 31
	add_child(_make_dome())
	add_child(_make_top())
	var sand := _make_floor()
	add_child(sand)
	add_child(reef)
	reef.build(_look, ground, dice)
	add_child(garden)
	garden.build(_look, reef, dice)
	(sand.material_override as ShaderMaterial).set_shader_parameter("shadows", reef.shade_picture())
	_make_schools(dice)
	add_child(_make_rays(dice))
	add_child(_make_specks(dice))
	var model := preload("res://ship/ship.gltf").instantiate() as Node3D
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.name.contains("hull"):
			_hull = part.mesh
		elif part.name.contains("rigging"):
			_masts = part.mesh
	model.free()
	_hull_look = _look(preload("res://shaders/wreck.gdshader"))
	_hull_look.set_shader_parameter("skin", preload("res://ship/hull.jpg"))
	_mast_look = _look(preload("res://shaders/wreck.gdshader"))
	_mast_look.set_shader_parameter("skin", preload("res://ship/rigging.jpg"))
	# the top half of the masts broke off
	_mast_look.set_shader_parameter("broken_at", 15.0)
	_glow_look = _look(preload("res://shaders/wreck_lamp.gdshader"))
	var cold := _look(preload("res://shaders/wreck_lamp.gdshader"))
	cold.set_shader_parameter("glass", Vector3(0.34, 0.86, 1.0))
	net.haven = haven
	add_child(net)
	net.build(_look, _make_label, reef, cold)
	_nothing = _make_label(0.0045)
	_nothing.position = Vector3(0.0, 1.9, -5.0)
	_nothing.text = "Nothing forgotten here\nNo big file is older than a year"
	_nothing.visible = false
	add_child(_nothing)


func _look(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	made.set_shader_parameter("ripples", preload("res://textures/sea.png"))
	made.set_shader_parameter("sunlight", preload("res://reef/caustics.png"))
	_looks.append(made)
	return made


func _process(delta: float) -> void:
	_clock += delta
	for look in _looks:
		look.set_shader_parameter("clock", _clock)
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		reef.watch(global_transform.affine_inverse() * camera.global_position, delta)
	if _bubbles > 0.0:
		_bubbles = maxf(0.0, _bubbles - delta / 6.0)
		_speck_look.set_shader_parameter("bubbles", minf(_bubbles * 2.0, 1.0))


func open() -> void:
	build()
	visible = true
	_place_light()
	_run()
	_bubbles = 1.0
	_hovered = -1


func close() -> void:
	visible = false
	set_process(false)


## How high the sand is here, in our own space.
func ground(x: float, z: float) -> float:
	var away := Vector2(x, z).length()
	# flat where you stand, and slowly up far away so the end is not a line
	return _hills.get_noise_2d(x, z) * 1.5 * smoothstep(2.0, 9.0, away) + 0.0016 * away * away * smoothstep(20.0, 50.0, away)


## The ids of the biggest old files. Empty is a good sign.
func show_files(ids: PackedInt64Array) -> void:
	if not _built:
		return
	var good: Array[int] = []
	for id in ids:
		if good.size() < SPOTS.size() and haven.info(id).get("size", 0) >= SMALLEST:
			good.append(id)
	var paths := good.map(func(id: int) -> PackedByteArray: return haven.path_of(id))
	if not wrecks.is_empty() and paths == wrecks.map(func(wreck: Wreck) -> PackedByteArray: return wreck.path):
		# the same files with other numbers, then nothing has to move
		for n in good.size():
			wrecks[n].id = good[n]
		_paint()
		return
	for wreck in wrecks:
		wreck.node.queue_free()
		wreck.label.queue_free()
	wrecks.clear()
	_hovered = -1
	for id in good:
		_add_wreck(id, haven.info(id))
	_nothing.visible = wrecks.is_empty()
	_paint()


## A new tree: the numbers are different now. Call it at once, the new ranking comes later.
func forget_ids() -> void:
	_hovered = -1
	_selected = -1
	for wreck in wrecks:
		wreck.id = haven.find(wreck.path)


func _add_wreck(id: int, info: Dictionary) -> void:
	var n := wrecks.size()
	var wreck := Wreck.new()
	wreck.id = id
	wreck.path = haven.path_of(id)
	# the place, the size and the way it lies only depend on the file, so it is the same wreck next time
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(wreck.path)
	var spot := SPOTS[n]
	var size := ship_size(info.size) * (1.0 if spot.y == NEAR else 1.25)
	var at := Vector3(sin(spot.x), 0.0, -cos(spot.x)) * spot.y
	at.y = ground(at.x, at.z) - 0.4 * size
	# from the side you see that it is a ship
	var side := PI if dice.randf() < 0.5 else 0.0
	var turn := Basis(Vector3.UP, -spot.x + side + dice.randf_range(-0.55, 0.55))
	var lean := Basis(Vector3.RIGHT, dice.randf_range(0.20, 0.50) * (1.0 if dice.randf() < 0.5 else -1.0))
	var nose := Basis(Vector3.BACK, dice.randf_range(-0.14, 0.14))
	wreck.node.transform = Transform3D((turn * lean * nose).scaled(Vector3.ONE * size), at)
	_add_part(wreck, _hull, _hull_look, dice.randf())
	# ropes and masts are heavy to draw, so only for the biggest
	if n == 0:
		_add_part(wreck, _masts, _mast_look, dice.randf())
	var glow := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	glow.mesh = quad
	glow.position = PirateShip.LAMPS[0]
	glow.material_override = _glow_look
	glow.extra_cull_margin = 2.0
	wreck.node.add_child(glow)
	add_child(wreck.node)
	wreck.box = _hull.get_aabb()
	wreck.label = _make_label(0.0052 if spot.y == NEAR else 0.0098)
	wreck.label.text = "%s\n%s,  last changed %s" % [City.short_name(info.name, 30), info.size_text, haven.date_text(info.mtime).left(10)]
	add_child(wreck.label)
	# a bit to you and high enough, so no mast or plant hangs in front of it
	wreck.label.position = Vector3(at.x, 0.0, at.z) * (1.0 - (5.5 if n == 0 else 3.2) / spot.y)
	wreck.label.position.y = maxf(at.y + size * 11.5 + 0.7, 3.9 if spot.y == NEAR else 4.6)
	wrecks.append(wreck)


## A file of 1 MB is a small boat, one of 100 GB is as big as a house.
static func ship_size(bytes: int) -> float:
	var steps := log(maxf(bytes, 1.0) / 1.0e6) / log(1.0e5)
	return lerpf(0.13, 0.36, clampf(steps, 0.0, 1.0))


func _add_part(wreck: Wreck, mesh: Mesh, look: ShaderMaterial, seed_value: float) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = look
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a wreck in the mist does not need all its nails
	part.lod_bias = 0.3
	wreck.node.add_child(part)
	part.set_instance_shader_parameter("seed", seed_value)
	wreck.parts.append(part)


func _make_label(pixel: float) -> Label3D:
	var label := Label3D.new()
	label.font = preload("res://fonts/SairaSemiCondensed-Medium.ttf")
	label.font_size = 56
	label.outline_size = 14
	label.outline_modulate = Color("021014")
	label.modulate = Palette.TEXT
	label.pixel_size = pixel
	label.line_spacing = -8.0
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	return label


## Same answer as City.pick.
func pick(origin: Vector3, direction: Vector3) -> Dictionary:
	if not is_visible_in_tree():
		return {}
	var best := net.pick(origin, direction)
	var nearest: float = best.get("distance", INF)
	for wreck in wrecks:
		var back := wreck.node.global_transform.affine_inverse()
		var hit: Variant = wreck.box.intersects_ray(back * origin, (back.basis * direction).normalized())
		if hit == null or wreck.id < 0:
			continue
		var point: Vector3 = wreck.node.global_transform * (hit as Vector3)
		var away := origin.distance_to(point)
		if away < nearest:
			nearest = away
			best = { "id": wreck.id, "is_dir": false, "point": point, "distance": away }
	return best


func hover(id: int) -> void:
	net.hover(id)
	if id != _hovered:
		_hovered = id
		_paint()


func select(id: int) -> void:
	net.select(id)
	_selected = id
	_paint()


func _paint() -> void:
	for wreck in wrecks:
		var lit := 0.0
		if wreck.id >= 0:
			lit = 1.0 if wreck.id == _selected else (0.5 if wreck.id == _hovered else 0.0)
		for part in wreck.parts:
			part.set_instance_shader_parameter("lit", lit)
		wreck.label.modulate = Palette.ACCENT if lit > 0.0 else Palette.TEXT


func has_wreck(id: int) -> bool:
	return wrecks.any(func(wreck: Wreck) -> bool: return wreck.id == id)


func anchor_of(id: int) -> Vector3:
	if TrashNet.is_mine(id):
		return net.anchor_of(id)
	for wreck in wrecks:
		if wreck.id == id:
			return wreck.node.global_transform * wreck.box.get_center()
	return global_position + Vector3(0.0, 1.5, -3.0)


func _make_dome() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 20.0
	ball.height = 40.0
	ball.radial_segments = 24
	ball.rings = 12
	node.mesh = ball
	node.material_override = _look(preload("res://shaders/water_dome.gdshader"))
	node.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	return node


func _make_top() -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * 240.0
	node.mesh = sheet
	node.material_override = _look(preload("res://shaders/water_top.gdshader"))
	node.position.y = HIGH
	return node


func _make_floor() -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.add_vertex(Vector3(0.0, ground(0.0, 0.0), 0.0))
	for ring in range(1, RINGS + 1):
		var away := WIDE * pow(float(ring) / RINGS, 1.5)
		for part in PARTS:
			var angle := TAU * part / PARTS
			var x := cos(angle) * away
			var z := sin(angle) * away
			tool.add_vertex(Vector3(x, ground(x, z), z))
	for part in PARTS:
		var next := (part + 1) % PARTS
		for corner: int in [0, 1 + part, 1 + next]:
			tool.add_index(corner)
		for ring in RINGS - 1:
			var a := 1 + ring * PARTS + part
			var b := 1 + ring * PARTS + next
			for corner: int in [a, a + PARTS, b, b, a + PARTS, b + PARTS]:
				tool.add_index(corner)
	tool.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = _look(preload("res://shaders/sea_floor.gdshader"))
	return node


func _make_many(mesh: Mesh, count: int, look: ShaderMaterial, colours: bool = false) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.use_colors = colours
	many.mesh = mesh
	many.instance_count = count
	# the shaders move them, so the engine cannot know where they are
	many.custom_aabb = AABB(Vector3(-WIDE, -5.0, -WIDE), Vector3(WIDE * 2.0, HIGH + 10.0, WIDE * 2.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = look
	return node


func _make_schools(dice: RandomNumberGenerator) -> void:
	var model := (preload("res://fish/fish.gltf") as PackedScene).instantiate()
	var body := (model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	model.free()
	var look := _look(preload("res://shaders/school.gdshader"))
	look.set_shader_parameter("skin", preload("res://fish/skin.jpg"))
	var node := _make_many(body, FISH, look, true)
	for n in FISH:
		var school := n % 3
		var spot := SPOTS[school]
		var at := Vector3(sin(spot.x), 0.0, -cos(spot.x)) * spot.y * 0.92
		at.y = 2.6 + school * 1.1 + dice.randf_range(-0.8, 0.8)
		node.multimesh.set_instance_transform(n, Transform3D(Basis.IDENTITY, at))
		var speed := (0.16 + 0.05 * school) * (1.0 if school % 2 == 0 else -1.0)
		# close together on the round, like a real school
		node.multimesh.set_instance_custom_data(n, Color(school * 0.31 + dice.randf() * 0.24, dice.randf_range(3.0, 4.6), speed, dice.randf_range(0.30, 0.62)))
		node.multimesh.set_instance_color(n, Color(1.0, 1.0, 1.0, dice.randf_range(0.15, 0.5)))
	add_child(node)


func _make_rays(dice: RandomNumberGenerator) -> MultiMeshInstance3D:
	var node := _make_many(QuadMesh.new(), 9, _look(preload("res://shaders/rays.gdshader")))
	for n in node.multimesh.instance_count:
		var at := Vector2.from_angle(n * 2.4 + 0.9) * dice.randf_range(6.0, 19.0)
		node.multimesh.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(at.x, 0.0, at.y)))
		node.multimesh.set_instance_custom_data(n, Color(dice.randf(), HIGH / 0.92, dice.randf_range(1.2, 3.4)))
	return node


func _make_specks(dice: RandomNumberGenerator) -> MultiMeshInstance3D:
	_speck_look = _look(preload("res://shaders/specks.gdshader"))
	var node := _make_many(QuadMesh.new(), SPECKS, _speck_look)
	node.multimesh.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	for n in SPECKS:
		node.multimesh.set_instance_transform(n, Transform3D.IDENTITY)
		node.multimesh.set_instance_custom_data(n, Color(dice.randf(), dice.randf(), dice.randf(), 1.0 if n % 4 == 0 else 0.0))
	return node
