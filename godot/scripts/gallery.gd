# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Gallery
extends Node3D
## The pictures of this folder come out of their blocks and float around you. Point at one to select the file.

const AWAY := 3.7
const SIDE := 0.78
const FLY_SECONDS := 1.1
## Degrees to the side and up. Nothing behind the wall, nothing in front of the way back up, and the front first.
const LOW := 13.0
const HIGH := 28.0
const SLOTS: Array[Vector2] = [
	Vector2(17, LOW), Vector2(15, HIGH), Vector2(-15, HIGH), Vector2(33, LOW), Vector2(32, HIGH), Vector2(-32, HIGH),
	Vector2(49, LOW), Vector2(49, HIGH), Vector2(-49, HIGH), Vector2(65, LOW), Vector2(-67, LOW), Vector2(66, HIGH),
	Vector2(-66, HIGH), Vector2(81, LOW), Vector2(-83, LOW), Vector2(83, HIGH), Vector2(-83, HIGH), Vector2(97, LOW),
	Vector2(-99, LOW), Vector2(100, HIGH), Vector2(-100, HIGH), Vector2(113, LOW), Vector2(-115, LOW),
]


class Photo:
	var id := -1
	var path := PackedByteArray()
	var mtime := 0
	var node: MeshInstance3D
	var look: ShaderMaterial
	var size := Vector2.ONE
	var goal := Transform3D.IDENTITY
	var from := Vector3.ZERO
	var age := 0.0
	var beat := 0.0


var haven: Node
var city: City
var enabled := true
## Stand still when the moving background is off.
var moves := true

var _photos: Array[Photo] = []
var _todo := PackedInt64Array()
var _waiting := -1
var _folder := PackedByteArray()
var _hovered := -1
var _clock := 0.0


## Another folder, or the same one with new numbers. Pictures that are still there stay where they are.
func show_folder(id: int) -> void:
	var path: PackedByteArray = haven.path_of(id)
	if path != _folder or not enabled:
		clear()
	_folder = path
	# the answer on an old question does not come any more after a change
	_waiting = -1
	_hovered = -1
	_todo.clear()
	if not enabled or id < 0:
		return
	var known := {}
	for photo in _photos:
		known[photo.path] = photo
	var stays: Array[Photo] = []
	for item: int in haven.pictures(id, SLOTS.size() * 2):
		var its_path: PackedByteArray = haven.path_of(item)
		var photo: Photo = known.get(its_path)
		if photo and photo.mtime == haven.info(item).get("mtime", 0):
			photo.id = item
			stays.append(photo)
		else:
			_todo.append(item)
	for photo in _photos:
		if not stays.has(photo):
			photo.node.queue_free()
	_photos = _photos.filter(func(photo: Photo) -> bool: return stays.has(photo))
	_ask_next()


func clear() -> void:
	for photo in _photos:
		photo.node.queue_free()
	_photos.clear()
	_todo.clear()
	_waiting = -1
	_folder = PackedByteArray()


## One at a time, so the card of a file that you select never waits on all the others.
func _ask_next() -> void:
	if _waiting >= 0 or _todo.is_empty() or _photos.size() >= SLOTS.size():
		return
	_waiting = _todo[0]
	_todo.remove_at(0)
	haven.ask_preview(_waiting)


func take(id: int, picture: Image) -> void:
	if id != _waiting:
		return
	_waiting = -1
	if picture != null and not picture.is_empty():
		_add(id, picture)
	_ask_next()


func _add(id: int, picture: Image) -> void:
	var photo := Photo.new()
	photo.id = id
	photo.path = haven.path_of(id)
	photo.mtime = haven.info(id).get("mtime", 0)
	picture.generate_mipmaps()
	var ratio := float(picture.get_width()) / picture.get_height()
	photo.size = (Vector2(SIDE, SIDE / ratio) if ratio > 1.0 else Vector2(SIDE * ratio, SIDE)).max(Vector2.ONE * 0.08)
	var sheet := QuadMesh.new()
	sheet.size = photo.size
	photo.look = ShaderMaterial.new()
	photo.look.shader = preload("res://shaders/picture.gdshader")
	photo.look.set_shader_parameter("picture", ImageTexture.create_from_image(picture))
	photo.look.set_shader_parameter("brand", Palette.BRAND)
	photo.look.set_shader_parameter("accent", Palette.ACCENT)
	photo.look.set_shader_parameter("size", photo.size)
	photo.node = MeshInstance3D.new()
	photo.node.mesh = sheet
	photo.node.material_override = photo.look
	var slot := _free_slot()
	photo.goal = _place_of(SLOTS[slot])
	photo.beat = slot * 1.7
	photo.node.set_meta(&"slot", slot)
	photo.from = global_transform.affine_inverse() * city.anchor_of(id)
	add_child(photo.node)
	_photos.append(photo)
	_move(photo, 0.0)


func _free_slot() -> int:
	var used := _photos.map(func(photo: Photo) -> int: return photo.node.get_meta(&"slot"))
	for n in SLOTS.size():
		if not used.has(n):
			return n
	return 0


func _place_of(slot: Vector2) -> Transform3D:
	var eye := get_viewport().get_camera_3d()
	var high := clampf(eye.global_position.y, 0.9, 2.2) if eye else 1.6
	var side := deg_to_rad(slot.x)
	var up := deg_to_rad(slot.y)
	var way := Vector3(sin(side) * cos(up), sin(up), -cos(side) * cos(up))
	var middle := Vector3(0.0, high, 0.0)
	# the front of a quad is +Z, so that side looks at you
	return Transform3D(Basis.looking_at(way, Vector3.UP), middle + way * AWAY)


func _process(delta: float) -> void:
	if _photos.is_empty() or not is_visible_in_tree():
		return
	_clock += delta
	for photo in _photos:
		if photo.age < FLY_SECONDS or moves:
			_move(photo, delta)


func _move(photo: Photo, delta: float) -> void:
	photo.age += delta
	var part := clampf(photo.age / FLY_SECONDS, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - part, 3.0)
	var at := photo.from.lerp(photo.goal.origin, eased)
	# a bit of an arc, it jumps out of its block
	at.y += sin(part * PI) * 0.35
	if moves:
		at.y += sin(_clock * 0.7 + photo.beat) * 0.022 * eased
	var size := lerpf(0.06, 1.0, eased) * (1.10 if photo.id == _hovered else 1.0)
	photo.node.transform = Transform3D(photo.goal.basis.scaled(Vector3.ONE * size), at)


## Same answer as City.pick, so the pointer does not see the difference.
func pick(origin: Vector3, direction: Vector3) -> Dictionary:
	if not is_visible_in_tree():
		return {}
	var best := {}
	var nearest := INF
	for photo in _photos:
		var back := photo.node.global_transform.affine_inverse()
		var from := back * origin
		var along := back.basis * direction
		# only from the front
		if from.z <= 0.0 or along.z >= -0.0001:
			continue
		var reach := from.z / -along.z
		var spot := from + along * reach
		if reach < nearest and absf(spot.x) < photo.size.x * 0.5 and absf(spot.y) < photo.size.y * 0.5:
			nearest = reach
			best = { "id": photo.id, "is_dir": false, "picture": true, "point": origin + direction * reach, "distance": reach }
	return best


func hover(id: int) -> void:
	if id == _hovered:
		return
	_hovered = id
	for photo in _photos:
		photo.look.set_shader_parameter("lit", 1.0 if photo.id == id else 0.0)
		if not moves:
			_move(photo, 0.0)


func count() -> int:
	return _photos.size()
