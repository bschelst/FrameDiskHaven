# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Crew
extends Node3D
## The seven men on the ship, and the things they hold. Places are in the space of the ship: x is the bow, z looks at you.

const WHEEL_AT := Vector3(-4.0, 4.59, 0.0)
const HUB_HIGH := 0.98
const HANDLE_FAR := 0.53
const HANDLES := 8
# a bit further and he takes the next handle
const LET_GO := 0.52
const TAKE_SECONDS := 0.45
const MOP_LONG := 1.45
const PLACES: Dictionary[String, Vector3] = {
	"helmsman": Vector3(-4.36, 4.60, 0.0),
	"captain": Vector3(-7.2, 6.10, 0.75),
	"lookout": Vector3(-3.5, 4.52, 1.5),
	"swabber": Vector3(5.0, 2.77, 1.65),
	"drinker": Vector3(0.35, 2.81, 1.9),
	"mate": Vector3(1.6, 2.77, 2.0),
	"roper": Vector3(8.2, 4.25, 0.9),
}
const FACING: Dictionary[String, float] = {
	"helmsman": PI / 2.0, "captain": 0.75, "lookout": 0.3, "swabber": 0.5, "drinker": 1.15, "mate": -1.0, "roper": -0.3,
}
const WALK_END := Vector3(-1.45, 4.40, 1.5)
## What everybody does, and how often compared with the rest.
const LIKES: Dictionary[String, Dictionary] = {
	"helmsman": {"steer1": 5.0, "steer2": 5.0, "look": 2.0, "wait": 1.5},
	"captain": {"glass": 4.0, "teach": 1.5, "order": 2.0, "wait": 3.0, "stand": 2.0},
	"lookout": {"walk": 7.0, "look": 3.0, "wait": 3.0, "stretch": 0.7, "flex": 0.4},
	"swabber": {"mop1": 5.0, "mop2": 5.0, "wait": 2.0, "laugh": 0.8},
	"drinker": {"bottle": 2.5, "chug": 1.2, "laugh": 1.5, "wait": 4.0},
	"mate": {"argue": 2.0, "laugh": 1.5, "order": 1.5, "wait": 4.0, "stand": 2.0},
	"roper": {"rope": 7.0, "clean": 1.5, "wait": 2.0, "fly": 0.5},
}

var men: Dictionary[String, Pirate] = {}
var wheel: MeshInstance3D

var _things: Dictionary[String, MeshInstance3D] = {}
var _look := ShaderMaterial.new()
var _dice := RandomNumberGenerator.new()
var _turn := 0.0
var _turn_goal := 0.0
var _turn_speed := 0.0
var _turn_left := 0.0
# per hand the handle he has, where he came from and how far he is
var _holds: Dictionary[String, Dictionary] = {
	"Left": {"handle": 3, "from": 3, "way": 1.0, "amount": 1.0},
	"Right": {"handle": 1, "from": 1, "way": 1.0, "amount": 1.0},
}
var _busy: Dictionary[String, float] = {"glass": 0.0, "mop": 1.0, "rope": 1.0}
var _mop_foot := Vector3.ZERO


func _ready() -> void:
	# every start another evening on board
	_dice.randomize()
	_look.shader = preload("res://shaders/pirate.gdshader")
	_look.set_shader_parameter("skin", preload("res://crew/props.webp"))
	_look.render_priority = -90
	var box := preload("res://crew/props.glb").instantiate() as Node3D
	for part: MeshInstance3D in box.find_children("*", "MeshInstance3D", true, false):
		part.get_parent().remove_child(part)
		part.owner = null
		part.material_override = _look
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.extra_cull_margin = 1.0
		add_child(part)
		_things[String(part.name)] = part
	box.free()
	wheel = _things["wheel"]
	_things["stand"].transform = Transform3D(Basis(Vector3.UP, -PI / 2.0), WHEEL_AT)
	for title in PLACES:
		var man := Pirate.new()
		man.name = title
		man.likes.assign(LIKES[title])
		man.walk_from = PLACES[title]
		man.walk_to = WALK_END if title == "lookout" else PLACES[title]
		man.facing = FACING[title]
		if title != "lookout":
			man.anchor = Vector2.ZERO
			man.leash = 0.0 if title == "helmsman" else 0.3
		if title in ["swabber", "roper"]:
			# these two look at what they do
			man.proud = 0.4
		add_child(man)
		man.start(load("res://crew/%s.glb" % title), load("res://crew/%s.webp" % title), _dice.randi())
		men[title] = man
	_mop_foot = PLACES["swabber"] + Vector3(0.0, 0.0, 0.6)
	live(0.2)


func looks() -> Array[ShaderMaterial]:
	var all: Array[ShaderMaterial] = [_look]
	for title in men:
		all.append(men[title].look)
	return all


func live(delta: float) -> void:
	if delta <= 0.0:
		return
	for title in men:
		var man := men[title]
		if not man.live(delta):
			continue
		match title:
			"helmsman": _steer(man, man.passed)
			"captain": _peer(man, man.passed)
			"swabber": _mop(man, man.passed)
			"drinker": _put_in_hand("bottle", man, "Right")
			"roper": _pull(man, man.passed)


## The wind and the sea push, he corrects. So never a nice regular turn.
func _steer(man: Pirate, time: float) -> void:
	var steers := man.doing.begins_with("steer")
	_turn_left -= time
	if _turn_left <= 0.0:
		_turn_left = _dice.randf_range(1.2, 5.5)
		var wide := 0.9 if steers else 0.12
		_turn_goal = clampf(_turn_goal + _dice.randfn(0.0, wide), -2.4, 2.4)
	_turn_speed = lerpf(_turn_speed, clampf((_turn_goal - _turn) * 1.3, -0.7, 0.7), 1.0 - exp(-time * 2.5))
	_turn += _turn_speed * time
	var hub := WHEEL_AT + Vector3.UP * HUB_HIGH
	wheel.transform = Transform3D(Basis(Vector3.UP, -PI / 2.0) * Basis(Vector3.BACK, _turn), hub)
	for side: String in _holds:
		var hold := _holds[side]
		var wanted := 1.0 if steers or side == "Right" else 0.0
		hold.amount = move_toward(hold.amount, wanted, time / 0.9)
		# on the clock his hands like to be at ten and two
		var likes := 0.65 if side == "Right" else PI - 0.65
		var other: Dictionary = _holds["Left" if side == "Right" else "Right"]
		if absf(angle_difference(_handle_angle(hold.handle), likes)) > LET_GO and hold.way >= 1.0 and other.way >= 1.0:
			hold.from = hold.handle
			hold.handle = _nearest_handle(likes)
			hold.way = 0.0
		hold.way = minf(hold.way + time / TAKE_SECONDS, 1.0)
		var ease_in := smoothstep(0.0, 1.0, hold.way)
		var at := _handle(hold.from).lerp(_handle(hold.handle), ease_in)
		# over the handles, not through them
		at.x -= 0.10 * sin(PI * ease_in)
		_reach(man, side, at, smoothstep(0.0, 1.0, hold.amount))


func _handle_angle(number: int) -> float:
	return _turn + TAU * number / HANDLES


func _nearest_handle(angle: float) -> int:
	return posmod(roundi((angle - _turn) * HANDLES / TAU), HANDLES)


func _handle(number: int) -> Vector3:
	return wheel.transform * (Basis(Vector3.BACK, TAU * number / HANDLES) * Vector3(HANDLE_FAR, 0.0, 0.0))


## The spyglass goes to his good eye, he lets it down when he has seen enough.
func _peer(man: Pirate, time: float) -> void:
	var busy := _ease("glass", man.doing == "glass", time, 1.1)
	var glass := _things["glass"]
	glass.visible = busy > 0.02
	if not glass.visible:
		return
	var head := man.bones.get_bone_global_pose(man.bones.find_bone("Head"))
	var ahead := Vector3(man.gaze.x * 0.6, -0.04 + man.gaze.y * 0.3, 1.0).normalized()
	var eye := head.origin + Vector3(-0.032, 0.085, 0.0) + ahead * 0.13
	man.reach("Right", eye + ahead * 0.24 + Vector3(-0.02, -0.07, 0.0), busy, Vector3(-0.7, -0.8, 0.1))
	man.reach("Left", eye + ahead * 0.40 + Vector3(0.05, -0.12, 0.0), busy * 0.8, Vector3(0.6, -1.0, 0.1))
	var grip := man.grip("Right")
	var at_eye := Transform3D(_along(ahead), eye)
	var in_hand := Transform3D(grip.basis, grip.origin - grip.basis.y * 0.22)
	glass.transform = man.on_ship() * in_hand.interpolate_with(at_eye, smoothstep(0.55, 1.0, busy))


## The mop stands on the deck and goes through his hands. In a rest he leans on it.
func _mop(man: Pirate, time: float) -> void:
	var busy := _ease("mop", man.doing.begins_with("mop"), time, 0.8)
	var place := man.on_ship()
	var high := place * man.grip("Right").origin
	var low := place * man.grip("Left").origin
	if low.y > high.y:
		var swap := low
		low = high
		high = swap
	var floor_y: float = PLACES["swabber"].y
	var down := (low - high).normalized()
	var ahead := Basis(Vector3.UP, man.rotation.y) * Vector3.BACK
	var scrub := high + down * ((high.y - floor_y) / maxf(-down.y, 0.35))
	var hand := place * man.grip("Right").origin
	var rest := Vector3(hand.x, floor_y, hand.z) + ahead * 0.22
	var wanted := rest.lerp(scrub, busy)
	var flat := Vector2(wanted.x - hand.x, wanted.z - hand.z).limit_length(sqrt(maxf(MOP_LONG * MOP_LONG - pow(hand.y - floor_y, 2.0), 0.01)))
	_mop_foot = _mop_foot.lerp(Vector3(hand.x + flat.x, floor_y, hand.z + flat.y), 1.0 - exp(-time * 9.0))
	var up := (hand - _mop_foot).normalized()
	_things["mop"].transform = Transform3D(_along(up), _mop_foot)
	var along := clampf((place * man.grip("Left").origin - _mop_foot).dot(up), 0.3, MOP_LONG)
	_reach(man, "Left", _mop_foot + up * along, busy)


## A coil in the left hand and the end in the right one.
func _pull(man: Pirate, time: float) -> void:
	var busy := _ease("rope", man.doing == "rope", time, 1.0)
	var place := man.on_ship()
	var from := place * man.grip("Left").origin
	var to := from.lerp(place * man.grip("Right").origin, busy)
	_things["coil"].transform = Transform3D(Basis(Vector3.UP, man.rotation.y), from)
	var line := _things["line"]
	var long := from.distance_to(to)
	line.visible = long > 0.03
	if line.visible:
		line.transform = Transform3D(_along((to - from) / long).scaled_local(Vector3(1.0, long, 1.0)), from)


func _put_in_hand(thing: String, man: Pirate, side: String) -> void:
	_things[thing].transform = man.on_ship() * man.grip(side)


func _reach(man: Pirate, side: String, at: Vector3, amount: float) -> void:
	var out := 0.6 if side == "Left" else -0.6
	man.reach(side, man.on_ship().affine_inverse() * at, amount, Vector3(out, -1.0, -0.2))


func _ease(what: String, busy: bool, time: float, seconds: float) -> float:
	_busy[what] = move_toward(_busy[what], 1.0 if busy else 0.0, time / seconds)
	return smoothstep(0.0, 1.0, _busy[what])


## Turned so that its long side goes this way.
static func _along(way: Vector3) -> Basis:
	return Basis(Quaternion(Vector3.UP, way)) if way.y > -0.999 else Basis(Vector3.RIGHT, PI)
