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
const ARM := 1.2
const STEEP := 0.7
## Further than this from where you look, the thing itself is not in view and the card would not be either.
const ASIDE := deg_to_rad(30.0)
const OUT_OF_SIGHT := deg_to_rad(40.0)
const LEFT := deg_to_rad(30.0)


## Right in front of you, also when you look down. A bit higher than that, it is nicer for the neck.
static func put_ahead(panel: Panel3D, away: float) -> void:
	var eye := panel.get_viewport().get_camera_3d()
	var look := -eye.global_basis.z
	var flat := Vector3(look.x, 0.0, look.z).normalized()
	if flat == Vector3.ZERO:
		flat = Vector3.FORWARD
	var pitch := asin(clampf(look.y, -1.0, 1.0))
	var size := minf(panel.grow, panel.most_at(away))
	# a panel that fills the screen has no room to be higher
	var high := atan(panel.size_m.x * panel.most_pixels.y / panel.most_pixels.x * size * 0.5 / away)
	var spare := clampf(deg_to_rad(eye.fov * 0.5) - high, 0.0, 0.15)
	pitch = clampf(signf(pitch) * maxf(absf(pitch) - spare, 0.0), -1.2, 1.2)
	panel.scale = Vector3.ONE * size
	var at := eye.global_position + (flat * cos(pitch) + Vector3.UP * sin(pitch)) * away
	panel.look_at_from_position(at, eye.global_position, Vector3.UP, true)


static func home_of_wall(wall: Panel3D) -> void:
	# it can be smaller because it had to fit on the screen
	wall.scale = Vector3.ONE * wall.grow
	wall.look_at_from_position(Vector3(-1.12, 1.70, -1.92), Vector3(0.0, 1.6, 0.0), Vector3.UP, true)


static func open_ahead(panel: Panel3D, away: float) -> void:
	if not panel.keeps_place():
		put_ahead(panel, away)


## Only when you would not see it where it stands. It comes on your left, so the middle stays free.
static func bring(panel: Panel3D, away: float) -> void:
	var camera := panel.get_viewport().get_camera_3d()
	if (-camera.global_basis.z).angle_to(panel.global_position - camera.global_position) <= OUT_OF_SIGHT and panel.fits_screen():
		return
	put_ahead(panel, away)
	var eye := camera.global_position
	var ahead := panel.global_position
	var left := eye + Basis(Vector3.UP, LEFT) * (ahead - eye)
	var size := panel.scale.x
	# a big one goes back to the middle till all of it is on the screen
	for step in 11:
		panel.look_at_from_position(left.lerp(ahead, step * 0.1), eye, Vector3.UP, true)
		panel.scale = Vector3.ONE * size
		if panel.fits_screen():
			return


## pick is the pick() of the city or of the sea.
static func put(card: Panel3D, anchor: Vector3, pick: Callable) -> void:
	if card.is_held():
		return
	if card.keeps_place() and _room(card, card.global_transform, pick) >= 1.0:
		return
	var camera := card.get_viewport().get_camera_3d()
	var eye := camera.global_position
	var look := -camera.global_basis.z
	# almost straight down or up there is no good place next to it
	if absf(look.y) > STEEP:
		put_ahead(card, ARM)
		return
	var along := (anchor - eye).normalized()
	if along.angle_to(look) > ASIDE:
		along = look
	var size := minf(card.grow, card.most_at(ARM))
	# a high card has less room to go up and down
	var spare := clampf(0.75 - card.size_m.x * card.most_pixels.y / card.most_pixels.x * size * 0.5, 0.0, 0.3)
	var side := along.cross(Vector3.UP).normalized()
	var best := Transform3D()
	var most := -1.0
	for step in SIDES:
		# always at arm's length
		var at := eye + along * clampf(eye.distance_to(anchor) * 0.8, 1.1, 1.35) + side * step
		at.y = clampf(clampf(at.y, eye.y - 0.25, eye.y + 0.15), eye.y + look.y * ARM - spare, eye.y + look.y * ARM + spare)
		at = camera.global_transform * card.on_screen(camera.global_transform.affine_inverse() * at, size)
		card.scale = Vector3.ONE * size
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
	# what is on it comes a moment later, so look if the highest card fits
	var high := card.size_m.x * card.most_pixels.y / card.most_pixels.x
	for x in GRID:
		for y in GRID:
			var spot := Vector2(x, y) / (GRID - 1) - Vector2.ONE * 0.5
			var way := place * Vector3(spot.x * card.size_m.x, spot.y * high, 0.0) - eye
			var hit: Dictionary = pick.call(eye, way.normalized())
			if not hit.is_empty():
				room = minf(room, hit.distance / maxf(way.length(), 0.001))
	return room
