# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Projector
extends Node
## Plays the video that you selected above its own block, without sound.

signal problem(id: int, text: String)

var haven: Node
var city: City

var _id := -1
var _since := 0.0


func play(id: int) -> void:
	stop()
	haven.start_film(id)
	if haven.is_film_on():
		_id = id


func stop() -> void:
	if _id >= 0:
		haven.stop_film()
	_id = -1


func is_playing() -> bool:
	return _id >= 0


## The same file has an other number now, or it is gone.
func renew(id: int) -> void:
	if _id < 0:
		return
	if id < 0:
		stop()
	else:
		_id = id


func _process(delta: float) -> void:
	if _id < 0:
		return
	_since += delta
	var step: float = 1.0 / haven.film_rate()
	if _since < step:
		return
	# after a hiccup it goes on, it does not try to catch up
	_since = minf(_since - step, step)
	var picture: Image = haven.film_frame()
	if picture != null:
		city.show_frame(_id, picture)
	elif not haven.is_film_on():
		var why: String = haven.film_problem()
		var which := _id
		_id = -1
		if why != "":
			problem.emit(which, why)
