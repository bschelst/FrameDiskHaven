# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name CardPlace
extends RefCounted
## Finds a place for the card where nothing stands between it and your eyes.

## To the right when it can, so what you chose stays in view.
const SIDES: Array[float] = [0.55, -0.55, 0.8, -0.8]
const GRID := 5
## Just in front of what is in the way, and never so close that your eyes hurt.
const IN_FRONT := 0.92
const SMALLEST := 0.4


## pick is the pick() of the city or of the sea.
static func put(card: Panel3D, anchor: Vector3, pick: Callable) -> void:
	if card.keeps_place() and _room(card, card.global_transform, pick) >= 1.0:
		return
	var eye := card.get_viewport().get_camera_3d().global_position
	var along := (anchor - eye).normalized()
	var side := along.cross(Vector3.UP).normalized()
	var best := Transform3D()
	var most := -1.0
	for step in SIDES:
		# always at arm's length
		var at := eye + along * clampf(eye.distance_to(anchor) * 0.8, 1.1, 1.35) + side * step
		at.y = clampf(at.y, eye.y - 0.25, eye.y + 0.15)
		card.scale = Vector3.ONE
		card.look_at_from_position(at, eye, Vector3.UP, true)
		var room := _room(card, card.global_transform, pick)
		if room > most:
			most = room
			best = card.global_transform
		if room >= 1.0:
			break
	# nearer and smaller looks the same size, but then it is in front
	var part := 1.0 if most >= 1.0 else clampf(most * IN_FRONT, SMALLEST, 1.0)
	card.global_transform = Transform3D(best.basis.scaled(Vector3.ONE * part), eye.lerp(best.origin, part))


## How far you can look to the card: 1 is all the way, 0.5 is something halfway.
static func _room(card: Panel3D, place: Transform3D, pick: Callable) -> float:
	var eye := card.get_viewport().get_camera_3d().global_position
	var room := 1.0
	for x in GRID:
		for y in GRID:
			var spot := Vector2(x, y) / (GRID - 1) - Vector2.ONE * 0.5
			var way := place * Vector3(spot.x * card.size_m.x, spot.y * card.size_m.y, 0.0) - eye
			var hit: Dictionary = pick.call(eye, way.normalized())
			if not hit.is_empty():
				room = minf(room, hit.distance / maxf(way.length(), 0.001))
	return room
