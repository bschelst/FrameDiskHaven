# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Sounds
extends Node3D
## Short tones, made at the start, and longer sounds from files (scripts/make_thunder.py, make_rain.py, make_deep.py).

const RATE := 22050
const THUNDER_LATE := 0.35
const RAIN_LOUD := -20.0
const DEEP_LOUD := -13.0
const SILENT := -60.0

var enabled := true
var _player := AudioStreamPlayer3D.new()
var _far := AudioStreamPlayer3D.new()
var _rain := AudioStreamPlayer.new()
var _deep := AudioStreamPlayer.new()
var _storm := 0
var _tones: Dictionary[StringName, AudioStreamWAV] = {}


func _ready() -> void:
	_player.unit_size = 4.0
	_player.volume_db = -14.0
	add_child(_player)
	# you hear where it comes from, but it does not get softer with the distance
	_far.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	_far.volume_db = -11.0
	_far.stream = preload("res://sounds/thunder.wav")
	add_child(_far)
	_rain.stream = preload("res://sounds/rain.wav")
	_rain.volume_db = SILENT
	add_child(_rain)
	_deep.stream = preload("res://sounds/deep.wav")
	_deep.volume_db = DEEP_LOUD
	add_child(_deep)
	_tones[&"point"] = _tone([1320.0], 0.03)
	_tones[&"select"] = _tone([660.0, 990.0], 0.13)
	_tones[&"enter"] = _tone([220.0, 330.0, 495.0], 0.45)
	_tones[&"up"] = _tone([330.0, 247.0], 0.3)
	_tones[&"splash"] = _splash(0.7)


func play(which: StringName, at: Vector3) -> void:
	if not enabled:
		return
	_player.global_position = at
	_player.stream = _tones[which]
	_player.play()


## A bit after the light, like the real one.
func thunder(at: Vector3) -> void:
	var mine := _storm
	await get_tree().create_timer(THUNDER_LATE).timeout
	if mine != _storm or not enabled:
		return
	_far.global_position = at
	_far.play()


## The rain and the wind, 0 is nothing. Call it as often as you want.
func rain(amount: float) -> void:
	var loud := enabled and amount > 0.01
	if loud:
		_rain.volume_db = RAIN_LOUD + linear_to_db(clampf(amount, 0.05, 1.0))
	if loud != _rain.playing:
		_rain.playing = loud


func under_water(under: bool) -> void:
	var loud := enabled and under
	if loud != _deep.playing:
		_deep.playing = loud


## Stops the thunder, also the one that still has to come.
func hush() -> void:
	_storm += 1
	_far.stop()


func _tone(notes: Array[float], seconds: float) -> AudioStreamWAV:
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	for n in count:
		var t := float(n) / RATE
		var part := float(n) / count
		var value := 0.0
		for k in notes.size():
			# the notes come in one after the other
			value += sin(TAU * notes[k] * t) * smoothstep(0.0, 0.08, part - 0.18 * k)
		value *= pow(1.0 - part, 2.0) * minf(1.0, part * 40.0) / notes.size()
		data.encode_s16(n * 2, int(clampf(value, -1.0, 1.0) * 26000.0))
	return _wav(data)


## Noise that gets darker and softer, like something that falls in the water.
func _splash(seconds: float) -> AudioStreamWAV:
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	var count := int(RATE * seconds)
	var data := PackedByteArray()
	data.resize(count * 2)
	var soft := 0.0
	for n in count:
		var part := float(n) / count
		soft = lerpf(soft, dice.randf_range(-1.0, 1.0), lerpf(0.55, 0.06, sqrt(part)))
		var value := soft * 1.6 * pow(1.0 - part, 2.2) * minf(1.0, part * 60.0)
		data.encode_s16(n * 2, int(clampf(value, -1.0, 1.0) * 26000.0))
	return _wav(data)


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
