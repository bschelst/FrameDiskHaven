# Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
class_name Waves
extends RefCounted
## The same long waves as in waves.gdshaderinc, for things that swim or float.

# must be the same numbers as in the shader
const WAVES: Array[Vector4] = [
	Vector4(0.34, 0.94, 31.0, 0.36), Vector4(0.67, 0.74, 21.7, 0.23), Vector4(-0.12, 0.99, 15.1, 0.17),
	Vector4(0.83, 0.56, 11.3, 0.105), Vector4(-0.42, 0.91, 8.3, 0.075), Vector4(0.50, 0.87, 5.9, 0.050),
	Vector4(0.09, 1.00, 4.1, 0.030)
]

## How much higher the waves are now, 1 is a calm night. Set it with weather().
static var swell := 1.0


## The same sum as swell() in the shader.
static func weather(storm: float) -> void:
	swell = 1.0 + 1.05 * storm


## How high the water is here. Small waves are gone far away, just like in the shader.
static func height(at: Vector3, clock: float) -> float:
	var far := Vector2(at.x, at.z).length()
	var sum := 0.0
	for wave in WAVES:
		var k := TAU / wave.z
		var seen := 1.0 - smoothstep(wave.z * 6.0, wave.z * 24.0, far)
		sum += cos(k * (wave.x * at.x + wave.y * at.z) - sqrt(9.81 * k) * clock) * wave.w * seen
	return sum * swell
