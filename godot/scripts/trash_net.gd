# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name TrashNet
extends Node3D
## The trash, as a fishing net full of chests. Always at the same place, with a cold light so you do not
## take it for a wreck. Wrecks are old files that are still where they were, this is what you threw away.

## Angle from straight ahead and how far, between the wrecks.
const SPOT := Vector2(-0.76, 7.5)
const WIDE := 1.35
const MOST := 9
## What you point at has a number. These are below zero, so they are never the number of a file.
const FIRST_ID := -10
const ROPE_TOP := 9.0
const CELLS := 24
## How far the net reaches from the middle, and how high that is.
const SHAPE: Array[Vector2] = [
	Vector2(1.42, 0.0), Vector2(1.34, 0.22), Vector2(1.18, 0.55), Vector2(0.90, 0.90), Vector2(0.55, 1.22),
	Vector2(0.24, 1.48), Vector2(0.07, 1.66), Vector2(0.10, 1.74),
]
## One in the middle, six around it and two on top.
const PLACES: Array[Vector3] = [
	Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.76), Vector3(0.66, 0.0, 0.38), Vector3(-0.66, 0.0, 0.38),
	Vector3(0.66, 0.0, -0.38), Vector3(-0.66, 0.0, -0.38), Vector3(0.0, 0.0, -0.76),
	Vector3(0.22, 0.36, 0.20), Vector3(-0.24, 0.36, -0.16),
]
const CHEST := AABB(Vector3(-0.48, 0.0, -0.28), Vector3(0.96, 0.62, 0.56))
const COLD := Color(0.62, 0.90, 1.0)
const BRIGHT := Color(1.7, 2.6, 2.9)


class Kept:
	var item: Dictionary
	var node := Node3D.new()
	var parts: Array[MeshInstance3D] = []


var haven: Node
var kept: Array[Kept] = []

var _reef: Reef
var _sign: Label3D
var _name: Label3D
var _hovered := 0
var _selected := 0
var _seen: Array = []


func build(look: Callable, label: Callable, reef: Reef, lamp: ShaderMaterial) -> void:
	_reef = reef
	var at := Reef.around(SPOT.x, SPOT.y)
	at.y = reef.ground(at.x, at.z) - 0.05
	transform = Transform3D(Basis(Vector3.UP, -SPOT.x), at)
	var net := MeshInstance3D.new()
	net.mesh = _make_net()
	net.material_override = look.call(preload("res://shaders/net.gdshader"))
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	net.extra_cull_margin = 0.6
	add_child(net)
	for high: float in [1.95, 5.0]:
		var glow := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * (0.7 if high < 3.0 else 1.1)
		glow.mesh = quad
		glow.material_override = lamp
		glow.position.y = high
		glow.extra_cull_margin = 2.0
		add_child(glow)
	_sign = label.call(0.0034)
	_sign.modulate = Palette.ACCENT
	_sign.position.y = 2.55
	_sign.text = "Trash"
	add_child(_sign)
	_name = label.call(0.0026)
	_name.render_priority = 2
	_name.outline_render_priority = 1
	_name.no_depth_test = true
	_name.visible = false
	add_child(_name)
	haven.trash_listed.connect(show_items)


func ask() -> void:
	haven.ask_trash_list(MOST)


func show_items(items: Array, count: int, size: int, complete: bool) -> void:
	_sign.text = _sign_text(items.size(), count, size, complete)
	var files := items.map(func(item: Dictionary) -> PackedByteArray: return item.file)
	if files == _seen and kept.size() == items.size():
		for n in items.size():
			kept[n].item = items[n]
		return
	_seen = files
	for old in kept:
		old.node.queue_free()
	kept.clear()
	_hovered = 0
	_selected = 0
	for item: Dictionary in items.slice(0, PLACES.size()):
		_add(item)
	_paint()


func _sign_text(shown: int, count: int, size: int, complete: bool) -> String:
	if count == 0:
		return "Trash\nempty"
	var text := "Trash\n%s%s %s, %s" % ["" if complete else "at least ", UiKit.number(count), "item" if count == 1 else "items", haven.size_text(size)]
	return text if count <= shown else text + "\nhere are the %d biggest" % shown


func _add(item: Dictionary) -> void:
	var one := Kept.new()
	one.item = item
	var place := PLACES[kept.size()]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(item.file)
	var turn := Basis(Vector3.UP, dice.randf_range(-0.45, 0.45)) * Basis(Vector3.BACK, dice.randf_range(-0.09, 0.09))
	one.node.transform = Transform3D(turn.scaled(Vector3.ONE * chest_size(item.size)), place)
	add_child(one.node)
	one.parts = _reef.add_closed_chest(one.node)
	kept.append(one)


## 1 MB is a small one, 100 GB the biggest that fits.
static func chest_size(bytes: int) -> float:
	return lerpf(0.42, 0.66, clampf(log(maxf(bytes, 1.0) / 1.0e6) / log(1.0e5), 0.0, 1.0))


static func is_mine(id: int) -> bool:
	return id <= FIRST_ID


func item_of(id: int) -> Dictionary:
	var n := FIRST_ID - id
	return kept[n].item if n >= 0 and n < kept.size() else {}


## The place for a card.
func anchor_of(id: int) -> Vector3:
	var n := FIRST_ID - id
	if n < 0 or n >= kept.size():
		return to_global(Vector3.UP)
	return kept[n].node.global_transform * CHEST.get_center()


## Same answer as City.pick.
func pick(origin: Vector3, direction: Vector3) -> Dictionary:
	var best := {}
	var nearest := INF
	for n in kept.size():
		var node := kept[n].node
		var back := node.global_transform.affine_inverse()
		var hit: Variant = CHEST.intersects_ray(back * origin, (back.basis * direction).normalized())
		if hit == null:
			continue
		var point: Vector3 = node.global_transform * (hit as Vector3)
		var away := origin.distance_to(point)
		if away < nearest:
			nearest = away
			best = { "id": FIRST_ID - n, "is_dir": false, "point": point, "distance": away }
	return best


func hover(id: int) -> void:
	if id != _hovered:
		_hovered = id
		_paint()


func select(id: int) -> void:
	if id != _selected:
		_selected = id
		_paint()


func _paint() -> void:
	for n in kept.size():
		var id := FIRST_ID - n
		var lit := 1.0 if id == _selected else (0.6 if id == _hovered else 0.0)
		for part in kept[n].parts:
			part.set_instance_shader_parameter("tint", COLD.lerp(BRIGHT, lit))
	var over := item_of(_hovered)
	_name.visible = not over.is_empty()
	if not over.is_empty():
		_name.text = "%s\n%s" % [City.short_name(over.name, 30), over.size_text]
		_name.position = kept[FIRST_ID - _hovered].node.position + Vector3.UP * 0.62


## Where the sea has to be, so you stand in front of it. `eye` is how you look now.
func view_from(eye: Transform3D) -> Transform3D:
	var ahead := Vector3(-eye.basis.z.x, 0.0, -eye.basis.z.z)
	ahead = ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	# you come from the middle, there nothing stands in between
	var turn := Basis(Vector3.UP, atan2(-ahead.x, -ahead.z) + SPOT.x)
	var goal := eye.origin + ahead * 2.7
	var at := goal - turn * position
	return Transform3D(turn, Vector3(at.x, 0.0, at.z))


static func _make_net() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var along := 0.0
	for n in SHAPE.size() - 1:
		var step := SHAPE[n].distance_to(SHAPE[n + 1]) / (TAU * WIDE / CELLS)
		_ring(tool, SHAPE[n], SHAPE[n + 1], 36, Vector2(along, along + step), Color.BLACK)
		along += step
	# the rope goes up to the surface, in pieces because it bends
	for n in 12:
		var low := lerpf(1.60, ROPE_TOP, n / 12.0)
		_ring(tool, Vector2(0.022, low), Vector2(0.022, lerpf(1.60, ROPE_TOP, (n + 1) / 12.0)), 6, Vector2.ZERO, Color.WHITE)
	return tool.commit()


## low and high: how wide, and where.
static func _ring(tool: SurfaceTool, low: Vector2, high: Vector2, sides: int, v: Vector2, colour: Color) -> void:
	var slope := (high - low).normalized()
	for n in sides:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var part := float(n + corner.x) / sides
			var ring := high if corner.y else low
			var way := Vector3(sin(part * TAU), 0.0, cos(part * TAU))
			# the net hangs a bit in between, it is no glass
			var loose := 1.0 + 0.035 * sin(part * TAU * 6.0) * float(ring.x > 0.3)
			tool.set_color(colour)
			tool.set_uv(Vector2(part * CELLS, v.y if corner.y else v.x))
			tool.set_normal((way * slope.y + Vector3.UP * -slope.x).normalized())
			tool.add_vertex(way * ring.x * loose + Vector3.UP * ring.y)
