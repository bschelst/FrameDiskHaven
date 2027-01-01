# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name City
extends Node3D
## One folder in the middle, its subfolders on a ring below, and theirs below that.

signal entered(id: int)

const SMALL_FOCUS := 0.6
const LARGE_FOCUS := 1.7
const HALO := 0.18
const FOCUS_TOWERS := 1500
const RING_TOWERS := 220
const RING_WITH_TOWERS := 14
const RING_DISCS := 40
const RING_LABELS := 16
const FAR_PER_DISC := 5
const RING_DROP := -0.5
const FAR_DROP := -2.6
const UP_HEIGHT := 1.9
const TOWER_LABELS := 3
## So close your hand has to be to take what floats out of a block, in metres of your room.
const CONTENT_SPARE := 0.035

enum Kind { FOCUS, FOLDER, FAR, UP }

var haven: Node
var focus := -1
var radius := SMALL_FOCUS
var hidden_files := 0
var hidden_folders := 0

var _discs: Array[Dictionary] = []
var _towers: Dictionary[int, MultiMeshInstance3D] = {}
var _disc_mesh := MultiMeshInstance3D.new()
var _beam_mesh := MultiMeshInstance3D.new()
var _halo_mesh := MultiMeshInstance3D.new()
var _tag: Label3D
var _spare: Array[Label3D] = []
var _named: Dictionary[int, Label3D] = {}
var _labels := NameRoom.new()
var _tower_material: ShaderMaterial
var _tower_box: ArrayMesh
var _tower_sides: ArrayMesh
var _open: OpenBlock
## The last picture that came in, it can be earlier than the block that shows it.
var _picture: Image
var _picture_id := -1
var _lit: Dictionary[int, bool] = {}
var _selected := -1
var _hovered := -1
## A file that just went to the trash, until the new tree is here.
var _gone := -1
var _motion: Tween
var _signs := StreetSigns.new()
var _names_gone := 0.0
var _font: Font = preload("res://fonts/SairaSemiCondensed-Medium.ttf")
var _bold: Font = preload("res://fonts/SairaSemiCondensed-Bold.ttf")


func _ready() -> void:
	_tower_material = ShaderMaterial.new()
	_tower_material.shader = preload("res://shaders/tower.gdshader")
	_tower_material.set_shader_parameter("palette", Palette.shader_colours())
	_tower_material.set_shader_parameter("accent", Palette.ACCENT)
	_tower_material.set_shader_parameter("icons", preload("res://textures/icons.png"))
	_tower_box = _make_box(true)
	_tower_sides = _make_box(false)
	var disc_material := ShaderMaterial.new()
	disc_material.shader = preload("res://shaders/disc.gdshader")
	disc_material.set_shader_parameter("palette", Palette.shader_colours())
	disc_material.set_shader_parameter("brand", Palette.BRAND)
	disc_material.set_shader_parameter("accent", Palette.ACCENT)
	var plate := CylinderMesh.new()
	plate.top_radius = 1.0
	plate.bottom_radius = 0.97
	plate.height = 0.03
	plate.radial_segments = 72
	plate.rings = 1
	_disc_mesh.multimesh = _new_multimesh(plate)
	_disc_mesh.material_override = disc_material
	var beam_material := ShaderMaterial.new()
	beam_material.shader = preload("res://shaders/beam.gdshader")
	beam_material.set_shader_parameter("brand", Palette.BRAND)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.006
	tube.bottom_radius = 0.006
	tube.height = 1.0
	tube.radial_segments = 4
	tube.rings = 1
	tube.cap_top = false
	tube.cap_bottom = false
	_beam_mesh.multimesh = _new_multimesh(tube)
	_beam_mesh.material_override = beam_material
	var halo_material := ShaderMaterial.new()
	halo_material.shader = preload("res://shaders/halo.gdshader")
	halo_material.set_shader_parameter("palette", Palette.shader_colours())
	halo_material.set_shader_parameter("brand", Palette.BRAND)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(2.0, 2.0)
	_halo_mesh.multimesh = _new_multimesh(sheet)
	_halo_mesh.material_override = halo_material
	add_child(_halo_mesh)
	add_child(_disc_mesh)
	add_child(_beam_mesh)
	add_child(_labels)
	_tag = _make_label("", Vector3.ZERO, 0.0014, Palette.ACCENT, _bold)
	_labels.tag = _tag
	_tag.render_priority = 6
	_tag.outline_render_priority = 5
	_tag.no_depth_test = true
	_tag.visible = false
	add_child(_tag)
	_signs.city = self
	add_child(_signs)


## Shows folder `id`. `from` is where the old city had that folder, in our own space.
func show_folder(id: int, animate: bool) -> void:
	var from := _place_of(id)
	focus = id
	_hovered = -1
	_tag.visible = false
	_build()
	if _motion:
		_motion.kill()
	# it can be stopped half way
	position = Vector3.ZERO
	scale = Vector3.ONE
	_tower_material.set_shader_parameter("reveal", 1.0)
	if animate:
		_play_entry(from)
	_signs.renew()
	entered.emit(id)


func is_entering() -> bool:
	return _motion != null and _motion.is_running()


## Calls it once when the folder stands still. Not when it does that already.
func after_entry(what: Callable) -> void:
	if is_entering() and not _motion.finished.is_connected(what):
		_motion.finished.connect(what, CONNECT_ONE_SHOT)


func _play_entry(from: Dictionary) -> void:
	# grows out of the disc you picked
	position = from.get("at", Vector3.ZERO)
	scale = Vector3.ONE * clampf(from.get("radius", radius * 0.6) / radius, 0.08, 3.0)
	_motion = create_tween().set_parallel()
	_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_motion.tween_property(self, "position", Vector3.ZERO, 0.7)
	_motion.tween_property(self, "scale", Vector3.ONE, 0.7)
	_motion.tween_method(_set_reveal, 0.0, 1.0, 0.9)


func _set_reveal(value: float) -> void:
	_tower_material.set_shader_parameter("reveal", value)


## You walk between the blocks now: windows in the walls, and a name on every block close to you.
func show_streets(amount: float, signs: bool = false) -> void:
	_tower_material.set_shader_parameter("streets", amount)
	_signs.visible = signs
	_signs.renew()


## The names above the blocks grow with the city, on the street they would be as big as a house. 1 is gone.
func fade_names(amount: float) -> void:
	_names_gone = clampf(amount, 0.0, 1.0)
	for label: Label3D in _named.values():
		# the transparency property does nothing in the mobile renderer
		label.modulate.a = 1.0 - _names_gone
		label.outline_modulate.a = 1.0 - _names_gone


func in_streets() -> bool:
	return _signs.visible


func _place_of(id: int) -> Dictionary:
	for disc in _discs:
		if disc.id == id:
			return disc
	return {}


func _build() -> void:
	_drop_open()
	for id: int in _towers:
		haven.drop_folder(id)
		_towers[id].queue_free()
	_towers.clear()
	_discs.clear()
	# used again, because making new labels was the slowest part of entering a folder
	_named.clear()
	_labels.empty()
	for label: Label3D in _labels.get_children():
		label.visible = false
	_spare.assign(_labels.get_children())
	if focus < 0:
		return
	var folders: PackedInt64Array = haven.subfolders(focus, 200)
	# a folder with few files gets a small disc, so you can see what hangs below it
	var files: int = haven.direct_files(focus)
	radius = clampf(SMALL_FOCUS + 0.075 * sqrt(files), SMALL_FOCUS, LARGE_FOCUS)
	_add_disc(focus, Vector3.ZERO, radius, Kind.FOCUS, -1)
	hidden_files = _add_towers(focus, Vector3.ZERO, radius, FOCUS_TOWERS)
	hidden_folders = maxi(0, folders.size() - RING_DISCS)
	folders = folders.slice(0, RING_DISCS)
	_add_ring(folders)
	var up: int = haven.parent_of(focus)
	if up >= 0:
		_add_disc(up, Vector3(0.0, UP_HEIGHT, 0.0), 0.42, Kind.UP, 0)
	_upload_discs()
	_add_labels()


func _add_ring(folders: PackedInt64Array) -> void:
	var places: PackedVector3Array = haven.ring_places(folders)
	for n in places.size():
		var place := places[n]
		var at := Vector3(place.x, RING_DROP - 0.35 * float(n % 3), place.z)
		var index := _discs.size()
		_add_disc(folders[n], at, place.y, Kind.FOLDER, 0)
		if n < RING_WITH_TOWERS:
			_add_towers(folders[n], at, place.y, RING_TOWERS)
		var below: PackedInt64Array = haven.subfolders(folders[n], FAR_PER_DISC)
		for k in below.size():
			var turn := TAU * (float(k) / FAR_PER_DISC) + float(n)
			var away := place.y * 0.95
			var spot := at + Vector3(cos(turn) * away, FAR_DROP - 0.3 * float(k % 2), sin(turn) * away)
			_add_disc(below[k], spot, place.y * (0.42 - 0.05 * k), Kind.FAR, index)


func _add_disc(id: int, at: Vector3, wide: float, kind: Kind, parent: int) -> void:
	_discs.append({ "id": id, "at": at, "radius": wide, "kind": kind, "parent": parent, "look": haven.main_class(id), "top": 0.0 })


func _add_towers(id: int, at: Vector3, wide: float, limit: int) -> int:
	var made: Dictionary = haven.build_folder(id, wide, limit)
	var count: int = made.get("count", 0)
	if count == 0:
		return 0
	var mesh := _new_multimesh(_tower_box)
	mesh.instance_count = count
	mesh.buffer = made.buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = mesh
	node.material_override = _tower_material
	node.position = at + Vector3(0.0, 0.015, 0.0)
	node.custom_aabb = AABB(Vector3(-wide, 0.0, -wide), Vector3(wide * 2.0, made.top, wide * 2.0))
	add_child(node)
	_towers[id] = node
	_place_of(id)["top"] = made.top
	_mark_towers(id)
	return made.hidden


func _upload_discs() -> void:
	var discs := _disc_mesh.multimesh
	discs.instance_count = _discs.size()
	var halos := _halo_mesh.multimesh
	halos.instance_count = _discs.size()
	halos.visible_instance_count = 0
	var beams := _beam_mesh.multimesh
	beams.instance_count = maxi(0, _discs.size() - 1)
	var beam := 0
	for n in _discs.size():
		var disc := _discs[n]
		var size := Vector3(disc.radius, 1.0, disc.radius)
		discs.set_instance_transform(n, Transform3D(Basis.from_scale(size), disc.at))
		if disc.kind != Kind.FAR:
			var flat := Basis.from_scale(Vector3(disc.radius + HALO, 1.0, disc.radius + HALO))
			disc.halo = halos.visible_instance_count
			halos.set_instance_transform(disc.halo, Transform3D(flat, disc.at + Vector3(0.0, -0.02, 0.0)))
			halos.visible_instance_count += 1
		_paint_disc(n)
		if disc.parent < 0:
			continue
		var line := _beam_between(_discs[disc.parent], disc)
		beams.set_instance_transform(beam, line)
		beams.set_instance_custom_data(beam, Color(fposmod(n * 0.37, 1.0), 0.30 if disc.kind == Kind.FAR else 1.0, 0.0))
		beam += 1


## From rim to rim, so the beams do not run over the discs.
func _beam_between(from: Dictionary, to: Dictionary) -> Transform3D:
	if to.kind == Kind.UP:
		return _line(Vector3(0.0, 0.0, -from.radius), to.at + Vector3(0.0, 0.0, -to.radius))
	var way: Vector3 = to.at - from.at
	way = Vector3(way.x, 0.0, way.z).normalized()
	if to.kind == Kind.FAR:
		return _line(from.at + way * minf(from.radius, from.at.distance_to(to.at)), to.at)
	return _line(from.at + way * from.radius, to.at - way * to.radius)


func _line(from: Vector3, to: Vector3) -> Transform3D:
	var along := from - to
	var up := along.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(side, along, side.cross(up)), (from + to) * 0.5)


func _paint_disc(n: int) -> void:
	var disc := _discs[n]
	var lit := 0.0
	if disc.id == _hovered and disc.kind != Kind.FOCUS:
		lit = 1.0
	elif _lit.has(disc.id) and disc.kind != Kind.FOCUS:
		lit = 0.6
	var data := Color(disc.look, lit, disc.kind, disc.radius)
	_disc_mesh.multimesh.set_instance_custom_data(n, data)
	if disc.has("halo"):
		_halo_mesh.multimesh.set_instance_custom_data(disc.halo, data)


func _mark_towers(folder: int) -> void:
	if _lit.is_empty() and _selected < 0 and _hovered < 0:
		return
	var ids: PackedInt64Array = haven.tower_ids(folder)
	for n in ids.size():
		if _lit.has(ids[n]) or ids[n] == _selected:
			_light_tower(folder, n, _light_of(ids[n]))


func _light_tower(folder: int, index: int, value: float) -> void:
	var mesh := _towers[folder].multimesh
	var data := mesh.get_instance_custom_data(index)
	data.a = value
	mesh.set_instance_custom_data(index, data)


func _light_of(id: int) -> float:
	if (_open and id == _open.id) or (id == _gone and id >= 0):
		return -1.0
	if id == _selected or id == _hovered:
		return 1.0
	return 0.7 if _lit.has(id) else 0.0


func _refresh_light(changed: Array[int]) -> void:
	for folder: int in _towers:
		var ids: PackedInt64Array = haven.tower_ids(folder)
		for id in changed:
			var at := ids.find(id)
			if at >= 0:
				_light_tower(folder, at, _light_of(id))
	for n in _discs.size():
		if changed.has(_discs[n].id):
			_paint_disc(n)


## Lights up everything from a ranking or a search.
func light_up(ids: PackedInt64Array) -> void:
	var changed: Array[int] = []
	changed.assign(_lit.keys())
	_lit.clear()
	for id in ids:
		_lit[id] = true
		changed.append(id)
	_refresh_light(changed)


## The block of this file opens. With -1 the open one closes. `at_once` is for when only the data is new.
func select(id: int, at_once: bool = false) -> void:
	var old := _selected
	_selected = id
	if at_once:
		# the same file, only with an other number
		_picture_id = id
	_refresh_light([old, id])
	if _open and _open.id != id:
		_close_block()
	if id < 0:
		return
	if is_entering() and not at_once:
		if not _motion.finished.is_connected(_open_selected):
			_motion.finished.connect(_open_selected, CONNECT_ONE_SHOT)
		return
	_open_selected()
	if at_once and _open:
		_open.stop()
		_open.set_amount(1.0)


func _open_selected() -> void:
	if _selected < 0:
		return
	# an other one can still be busy with closing
	if _open == null or _open.id != _selected:
		if not _take_block(_find_block(_selected)):
			return
	_open.move_to(1.0)


func _find_block(id: int) -> Dictionary:
	for folder: int in _towers:
		var index := (haven.tower_ids(folder) as PackedInt64Array).find(id)
		if index >= 0:
			return { "id": id, "folder": folder, "index": index }
	return {}


## Puts a block that can open in the place of a normal one.
func _take_block(hit: Dictionary) -> bool:
	if not _towers.has(hit.get("folder", -1)):
		return false
	_drop_open()
	var node := _towers[hit.folder]
	var place: Vector3 = haven.tower_place(hit.folder, hit.index)
	var foot := node.position + Vector3(place.x, 0.0, place.z)
	var eye := get_viewport().get_camera_3d()
	var away := foot - global_transform.affine_inverse() * eye.global_position if eye else Vector3.FORWARD
	_open = OpenBlock.new()
	_open.id = hit.id
	_open.folder = hit.folder
	_open.index = hit.index
	_open.position = foot
	add_child(_open)
	_open.setup(haven.tower_width(hit.folder, hit.index), place.y, node.multimesh.get_instance_custom_data(hit.index), _tower_sides, _tower_material, away)
	if _picture_id == _open.id:
		_open.show_picture(_picture)
	_refresh_light([_open.id])
	return true


func _close_block() -> void:
	var block := _open
	block.move_to(0.0).finished.connect(func() -> void:
		if block == _open:
			_drop_open()
			# the card of the block before this one can still be there
			if block.id != _selected:
				_open_selected())


func _drop_open() -> void:
	if _open == null:
		return
	var id := _open.id
	_open.queue_free()
	_open = null
	_refresh_light([id])


## Which block does this fingertip touch? World space, the same answer as pick().
func touch(point: Vector3, reach: float) -> Dictionary:
	if not is_visible_in_tree():
		return {}
	var at := global_transform.affine_inverse() * point
	var near := reach / maxf(global_basis.get_scale().x, 0.001)
	for disc in _discs:
		if not _towers.has(disc.id) or disc.kind == Kind.FAR:
			continue
		var spot: Vector3 = at - disc.at - Vector3(0.0, 0.015, 0.0)
		if spot.y < -near or spot.y > disc.top + near or Vector2(spot.x, spot.z).length() > disc.radius + near:
			continue
		var index: int = haven.touch_tower(disc.id, spot, near)
		if index >= 0 and haven.tower_ids(disc.id)[index] != _gone:
			return { "id": haven.tower_ids(disc.id)[index], "is_dir": false, "folder": disc.id, "index": index, "point": point, "distance": 0.0 }
	return {}


## The block that stands open now, or -1. One that is still moving does not count.
func open_id() -> int:
	return _open.id if _open and _open.id == _selected and _open.amount > 0.95 else -1


func is_selected(id: int) -> bool:
	return id >= 0 and id == _selected


## Does this point touch the lid of the open block? World space, `spare` in metres of your room.
func touch_lid(point: Vector3, spare: float) -> Dictionary:
	var size := maxf(global_basis.get_scale().x, 0.001)
	if _open == null or not is_visible_in_tree() or not _open.is_at_lid(point, spare / size):
		return {}
	return { "id": _open.id, "is_dir": false, "folder": _open.folder, "index": _open.index, "point": point, "distance": 0.0, "way": _open.lid_way(), "wide": _open._wide * size }


## A hand takes the lid. Gives how far it is open already, or -1 when there is no such block.
func take_lid(hit: Dictionary) -> float:
	if _open == null or _open.id != hit.get("id", -1):
		if not _take_block(hit):
			return -1.0
	_open.stop()
	return _open.amount


## Like pull_lid, for a lid that nobody took. Stops the movement it was busy with.
func hold_lid(id: int, amount: float) -> void:
	if _open and _open.id == id:
		_open.stop()
		_open.set_amount(amount)


func pull_lid(id: int, amount: float) -> void:
	if _open and _open.id == id:
		_open.set_amount(amount)


## Gives false when that block is not there any more.
func leave_lid(id: int, open: bool) -> bool:
	if _open == null or _open.id != id:
		return false
	if open:
		_open.move_to(1.0)
	else:
		_close_block()
	return true


## Is there something above the open block that a hand can take?
func has_content() -> bool:
	return open_id() >= 0


func is_at_content(point: Vector3) -> bool:
	return has_content() and is_visible_in_tree() and _open.is_at_content(point, CONTENT_SPARE / maxf(global_basis.get_scale().x, 0.001))


## The block does not show it any more, until return_content(). Null when no block is open.
func lend_content() -> MeshInstance3D:
	return _open.lend_content(true) if has_content() else null


func return_content() -> void:
	if _open:
		_open.lend_content(false)


func content_place() -> Vector3:
	return _open.content_place()


## This file is not there any more. The block goes at once, the new tree comes a moment later. -1 when it is back.
func lose(id: int) -> void:
	var before := _gone
	_gone = id
	# by now another one can be open
	if id >= 0 and id == _selected:
		_selected = -1
	if id >= 0 and id == _hovered:
		_hovered = -1
		_tag.visible = false
	if _open and _open.id == id:
		_drop_open()
	_refresh_light([before, id])


func show_picture(id: int, picture: Image) -> void:
	_picture_id = id
	_picture = picture
	if _open and _open.id == id:
		_open.show_picture(picture)


func show_frame(id: int, picture: Image) -> void:
	_picture_id = id
	_picture = picture
	if _open and _open.id == id:
		_open.show_frame(picture)


## Call before new ids come in, the old ones mean nothing then.
func forget_ids() -> void:
	if _picture_id != _selected:
		_picture = null
	_picture_id = -1
	_lit.clear()
	_selected = -1
	_hovered = -1
	_gone = -1
	_tag.visible = false


func hover(hit: Dictionary) -> void:
	var id: int = hit.get("id", -1)
	if id == _hovered:
		return
	var old := _hovered
	_hovered = id
	_refresh_light([old, id])
	_show_tag(id, hit.get("point", anchor_of(id)) if in_streets() else anchor_of(id))


## Name and size of the thing you point at.
func _show_tag(id: int, spot: Vector3) -> void:
	var info: Dictionary = haven.info(id) if id >= 0 else {}
	_tag.visible = not info.is_empty() and id != focus and _is_shown(id) and not (_open and _open.id == id)
	if _tag.visible:
		_tag.text = "%s\n%s\n%s" % [short_name(info.name, 34), info.size_text, "Folder" if info.is_dir else info.class_name]
		_tag.position = global_transform.affine_inverse() * spot + (Vector3.ZERO if in_streets() else Vector3(0.0, 0.2, 0.0))
		var eye := get_viewport().get_camera_3d()
		if eye:
			# the same size for your eye, near or far
			var away := eye.global_position.distance_to(spot)
			_tag.pixel_size = maxf(0.0 if in_streets() else 0.0011, 0.00047 * away / global_basis.get_scale().x)


func _is_shown(id: int) -> bool:
	if not _place_of(id).is_empty():
		return true
	for folder: int in _towers:
		if (haven.tower_ids(folder) as PackedInt64Array).has(id):
			return true
	return false


## What is on this line, in world space? Gives id, folder flag, point and distance, or nothing.
func pick(origin: Vector3, direction: Vector3) -> Dictionary:
	if not is_visible_in_tree():
		return {}
	var back := global_transform.affine_inverse()
	var from := back * origin
	var along := (back.basis * direction).normalized()
	var best := {}
	var nearest := INF
	for disc in _discs:
		if not _near_line(from, along, disc.at, disc.radius + 1.6):
			continue
		if _towers.has(disc.id) and disc.kind != Kind.FAR:
			var hit: Vector2 = haven.pick_tower(disc.id, from - disc.at - Vector3(0.0, 0.015, 0.0), along)
			if hit.x >= 0.0 and hit.y < nearest and haven.tower_ids(disc.id)[int(hit.x)] != _gone:
				nearest = hit.y
				best = { "id": haven.tower_ids(disc.id)[int(hit.x)], "is_dir": false, "folder": disc.id, "index": int(hit.x) }
		if absf(along.y) < 0.0001:
			continue
		var reach: float = (disc.at.y - from.y) / along.y
		if reach > 0.0 and reach < nearest and (from + along * reach).distance_to(disc.at) <= disc.radius:
			nearest = reach
			best = { "id": disc.id, "is_dir": true, "kind": disc.kind }
	if best.is_empty():
		return best
	best.point = global_transform * (from + along * nearest)
	best.distance = origin.distance_to(best.point)
	return best


## The folder itself, or the first one above it that still exists.
func nearest_folder(path: PackedByteArray) -> int:
	var at := path
	while at.size() > 1:
		var id: int = haven.find(at)
		if id >= 0:
			return id if haven.info(id).is_dir else haven.parent_of(id)
		at = at.slice(0, maxi(0, at.rfind(0x2F)))
	return 0


func _near_line(from: Vector3, along: Vector3, centre: Vector3, reach: float) -> bool:
	var ahead := maxf(0.0, (centre - from).dot(along))
	return (from + along * ahead).distance_squared_to(centre) <= reach * reach


## The top of a tower or the middle of a disc, in world space.
func anchor_of(id: int) -> Vector3:
	for folder: int in _towers:
		var index := (haven.tower_ids(folder) as PackedInt64Array).find(id)
		if index >= 0:
			var place: Vector3 = haven.tower_place(folder, index)
			return _towers[folder].global_transform * place
	var disc := _place_of(id)
	return global_transform * (disc.get("at", Vector3(0.0, 0.6, 0.0)) as Vector3)


func shown_folders() -> PackedInt64Array:
	var ids := PackedInt64Array([focus])
	var folders := 0
	for disc in _discs:
		# the parent too, else nobody tells us that this folder is gone
		if disc.kind == Kind.UP:
			ids.append(disc.id)
		elif disc.kind == Kind.FOLDER and folders < RING_WITH_TOWERS:
			folders += 1
			ids.append(disc.id)
	return ids


func _add_labels() -> void:
	var folders := 0
	for disc in _discs:
		var info: Dictionary = haven.info(disc.id)
		if disc.kind == Kind.FOLDER and folders < RING_LABELS:
			folders += 1
			# above the towers, below the disc the middle one would hide it
			var at: Vector3 = disc.at + Vector3(0.0, disc.top + 0.34, 0.0)
			var open: bool = info.get("incomplete", false)
			_label("%s\n%s%s" % [short_name(info.name, 24), info.size_text, "\nnot complete" if open else ""], at, 0.0021, Palette.WARN if open else Palette.TEXT)
		elif disc.kind == Kind.UP:
			_label("Back up to  %s" % short_name(info.name, 24), disc.at + Vector3(0.0, -0.22, 0.0), 0.0018, Palette.BRAND)
	var ids: PackedInt64Array = haven.tower_ids(focus)
	var top: float = _discs[0].top
	for n in mini(ids.size(), TOWER_LABELS):
		var place: Vector3 = haven.tower_place(focus, n)
		var info: Dictionary = haven.info(ids[n])
		# all count from the highest tower, so they can never land on one height
		_named[ids[n]] = _label(short_name(info.name, 22), Vector3(place.x, top + 0.10 + 0.14 * float(TOWER_LABELS - 1 - n), place.z), 0.0012, Palette.TEXT)
	_labels.files.assign(_named.values())
	fade_names(_names_gone)
	if ids.is_empty():
		_label("No files here, only folders", Vector3(0.0, 0.12, 0.0), 0.0012, Palette.DIM)
	if hidden_files > 0:
		_label("and %d smaller files" % hidden_files, Vector3(0.0, -0.12, radius + 0.05), 0.0011, Palette.DIM)
	if hidden_folders > 0:
		_label("More folders:  use Search", Vector3(0.0, -0.22, radius + 0.05), 0.0011, Palette.DIM)


func _label(text: String, at: Vector3, pixel: float, colour: Color) -> Label3D:
	if _spare.is_empty():
		var made := _make_label(text, at, pixel, colour, _font)
		_labels.add_child(made)
		_labels.used.append(made)
		return made
	var label: Label3D = _spare.pop_back()
	label.text = text
	label.position = at
	label.pixel_size = pixel
	label.modulate = colour
	label.outline_modulate.a = 1.0
	label.visible = true
	_labels.used.append(label)
	return label


func _make_label(text: String, at: Vector3, pixel: float, colour: Color, font: Font) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = at
	label.font = font
	label.font_size = 56
	label.outline_size = 14
	label.outline_modulate = Palette.VOID
	label.modulate = colour
	label.pixel_size = pixel
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	label.line_spacing = -8.0
	return label


static func short_name(text: String, length: int) -> String:
	return text if text.length() <= length else text.left(length - 6) + "…" + text.right(5)


func _new_multimesh(mesh: Mesh) -> MultiMesh:
	var made := MultiMesh.new()
	made.transform_format = MultiMesh.TRANSFORM_3D
	made.use_custom_data = true
	made.mesh = mesh
	return made


## A box with its foot on zero and without a bottom, nobody sees that one.
func _make_box(with_top: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: Array[Vector3] = [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]
	if with_top:
		sides.append(Vector3.UP)
	for normal in sides:
		var u := Vector3(normal.y, normal.z, normal.x)
		var v := normal.cross(u)
		tool.set_normal(normal)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1)]:
			tool.add_vertex((normal + u * corner.x + v * corner.y) * 0.5 + Vector3(0.0, 0.5, 0.0))
	tool.index()
	return tool.commit()
