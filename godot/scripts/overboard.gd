# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Overboard
extends Node3D
## Cleaning up by hand: take what floats out of an open block and throw it in the sea. It floats there until you
## answered the question. Only after a yes the file goes to the trash, with a no it flies back. Always one file.

## It is in the water, so now the question has to come, close to here.
signal asks(at: Vector3)

enum State { HOME, HELD, FLYING, FLOATING, BACK, SINKING }

const GRAVITY := 9.81
## Your arm is not so strong in here, so help a bit. And nobody throws harder than this.
const STRONGER := 1.25
const FASTEST := 9.0
## Put down slowly and close to the block is just putting it back.
const HOME_NEAR := 0.25
const HOME_SLOW := 0.7
const IN_HAND_LEAST := 0.10
const IN_HAND_MOST := 0.30
## Far away on the water you still have to see what it is.
const ON_WATER := 0.9
const GROW_SECONDS := 0.9
const HOLD_NEAR := 0.05
const DECK := 0.85
const LONGEST_FLIGHT := 5.0
const BACK_SECONDS := 0.6
const SINK_SECONDS := 1.4
const SINK_DEEP := 1.6
## For the button on the card: up, and away from you.
const TOSS := Vector3(0.0, 3.2, -3.4)

var haven: Node
var city: City
var harbour: Harbour
var sounds: Sounds
## Not under water and not in the streets.
var allowed := true:
	set(value):
		allowed = value
		if not allowed:
			drop()
var state := State.HOME
var path := PackedByteArray()

var _thing: MeshInstance3D
var _look: ShaderMaterial
var _drops := Fish.make_drops()
var _hand: Node3D
var _offset := Vector3.ZERO
var _speed := Vector3.ZERO
var _last := Vector3.ZERO
var _from := Vector3.ZERO
var _home := Vector3.ZERO
var _shape := Vector2.ONE
var _size := 0.2
var _small := 0.2
var _time := 0.0
## Said yes already, then it does not have to float.
var _sure := false


func _ready() -> void:
	add_child(_drops)
	# you see it from further away than the fish
	_drops.scale_amount_min = 1.2
	_drops.scale_amount_max = 4.0
	_drops.emission_sphere_radius = 0.35


func can_take(point: Vector3) -> bool:
	return allowed and state == State.HOME and city.is_at_content(point)


## The hand holds it from now on. `which` is the file that it belongs to.
func take(hand: Node3D, point: Vector3, which: PackedByteArray) -> bool:
	if not _lift(which):
		return false
	_hand = hand
	_offset = hand.global_transform.affine_inverse() * (point + (_thing.global_position - point).limit_length(HOLD_NEAR))
	_speed = Vector3.ZERO
	state = State.HELD
	return true


func is_held() -> bool:
	return state == State.HELD


## Lets go. Where it goes then depends on how you threw it.
func release() -> void:
	if state != State.HELD:
		return
	_hand = null
	if _speed.length() < HOME_SLOW and _thing.global_position.distance_to(_home_now()) < HOME_NEAR:
		_go_back()
	else:
		_fly((_speed * STRONGER).limit_length(FASTEST))


## Never mind: it goes back and nobody asks anything. What floats already waits for its answer.
func drop() -> void:
	if state in [State.HELD, State.FLYING] and not _sure:
		_go_back()


## The user said no, or the file could not be moved.
func come_back(which: PackedByteArray) -> void:
	if state == State.FLOATING and which == path:
		_go_back()


## The file is in the trash. Call it before the block is gone.
## `is_open` is when its block is the one that stands open now.
func let_sink(which: PackedByteArray, is_open: bool) -> void:
	if state == State.FLOATING and which == path:
		_sink()
	elif state == State.HOME and is_open and allowed and city.has_content() and _lift(which):
		# it was the button on the card, so show where it goes
		_sure = true
		var eye := get_viewport().get_camera_3d()
		var turn := Basis(Vector3.UP, eye.global_rotation.y) if eye else Basis.IDENTITY
		_fly(turn * TOSS)


## New numbers from the disk: the block was made again, with everything in it.
func renew(selected: PackedByteArray) -> void:
	if state != State.HOME and selected == path:
		city.lend_content()


func _lift(which: PackedByteArray) -> bool:
	if which.is_empty():
		return false
	var content := city.lend_content()
	if content == null:
		return false
	path = which
	_home = content.global_position
	_look = content.material_override.duplicate()
	_thing = MeshInstance3D.new()
	_thing.mesh = content.mesh
	_thing.material_override = _look
	_thing.extra_cull_margin = ON_WATER
	_thing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_thing)
	_thing.global_position = _home
	var size := content.global_basis.get_scale()
	var most := maxf(maxf(size.x, size.y), 0.0001)
	_shape = Vector2(size.x, size.y) / most
	_small = clampf(most, IN_HAND_LEAST, IN_HAND_MOST)
	_set_size(_small)
	_last = _home
	_sure = false
	return true


func _set_size(size: float) -> void:
	_size = size
	_thing.scale = Vector3(maxf(_shape.x * size, 0.001), maxf(_shape.y * size, 0.001), 1.0)


func _process(delta: float) -> void:
	if state == State.HOME or delta <= 0.0:
		return
	_time += delta
	# after a hiccup it must not jump through the sea
	var step := minf(delta, 0.05)
	match state:
		State.HELD:
			_follow_hand(delta)
		State.FLYING:
			_move_in_air(step)
		State.FLOATING:
			_thing.global_position.y = _water(_thing.global_position) + 0.3 * _shape.y * _size
		State.BACK:
			_move_back()
		State.SINKING:
			_move_down(step)


func _follow_hand(delta: float) -> void:
	if not is_instance_valid(_hand):
		_go_back()
		return
	_thing.global_position = _hand.global_transform * _offset
	# the last tenth of a second counts, one strange moment not
	_speed = _speed.lerp((_thing.global_position - _last) / delta, 1.0 - exp(-delta * 22.0))
	_last = _thing.global_position


func _fly(speed: Vector3) -> void:
	_speed = speed
	_time = 0.0
	state = State.FLYING


func _move_in_air(step: float) -> void:
	var before := _thing.global_position
	_speed += Vector3.DOWN * GRAVITY * step
	var at := before + _speed * step
	_thing.global_position = at
	_set_size(lerpf(_small, ON_WATER, smoothstep(0.1, GROW_SECONDS, _time)))
	var on_deck := before.y >= 0.0 and at.y < 0.0 and absf(at.x) < DECK and absf(at.z) < DECK
	if _time > LONGEST_FLIGHT or (on_deck and not _sure):
		# fell at your feet
		if _sure:
			_finish()
		else:
			_go_back()
	elif at.y <= _water(at):
		_splash(at)
		if _sure:
			_sink()
		else:
			state = State.FLOATING
			asks.emit(at)


func _splash(at: Vector3) -> void:
	_drops.global_position = Vector3(at.x, _water(at) + 0.05, at.z)
	_drops.restart()
	sounds.play(&"splash", at)


func _water(at: Vector3) -> float:
	return harbour.water_height(at)


func _go_back() -> void:
	_hand = null
	_from = _thing.global_position
	_small = _size
	_time = 0.0
	state = State.BACK


func _home_now() -> Vector3:
	# the block can be somewhere else by now, or gone
	return city.content_place() if city.has_content() else _home


func _move_back() -> void:
	var part := minf(_time / BACK_SECONDS, 1.0)
	var eased := smoothstep(0.0, 1.0, part)
	_thing.global_position = _from.lerp(_home_now(), eased) + Vector3.UP * 0.4 * sin(PI * eased)
	_set_size(lerpf(_small, IN_HAND_LEAST, eased))
	if part >= 1.0:
		_finish()


func _sink() -> void:
	_time = 0.0
	state = State.SINKING


func _move_down(step: float) -> void:
	_thing.global_position.y -= SINK_DEEP / SINK_SECONDS * step
	_look.set_shader_parameter("shown", 1.0 - smoothstep(0.3, 1.0, _time / SINK_SECONDS))
	if _time >= SINK_SECONDS:
		_finish()


func _finish() -> void:
	if _thing:
		_thing.queue_free()
	_thing = null
	_look = null
	_hand = null
	path = PackedByteArray()
	_sure = false
	state = State.HOME
	city.return_content()
