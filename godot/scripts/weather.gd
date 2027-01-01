# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Weather
extends RefCounted
## The weather tells how full the disk is: much room is a calm night, nearly full is a storm.

const CALM_UNTIL := 0.75
const STORM_FROM := 0.96


## 0 is calm, 1 is a full storm.
static func storm_of(total: int, free: int) -> float:
	return smoothstep(CALM_UNTIL, STORM_FROM, used_part(total, free))


static func used_part(total: int, free: int) -> float:
	if total <= 0:
		return 0.0
	return clampf(1.0 - float(free) / float(total), 0.0, 1.0)


static func name_of(storm: float) -> String:
	if storm < 0.05:
		return "calm"
	if storm < 0.40:
		return "the wind picks up"
	return "rough sea" if storm < 0.80 else "storm"


## One short line for under your hand, or nothing when we do not know it.
static func line(total: int, free: int, free_text: String, show_weather: bool) -> String:
	if total <= 0:
		return ""
	var text := "%s free,  %d%% full" % [free_text, floori(used_part(total, free) * 100.0)]
	return text + ":  " + name_of(storm_of(total, free)) if show_weather else text
