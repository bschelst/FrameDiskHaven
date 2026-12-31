// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
// the colour of the sky without clouds, the sea needs it too
uniform vec3 low : source_color = vec3(0.115, 0.070, 0.030);
uniform vec3 high : source_color = vec3(0.012, 0.030, 0.034);

vec3 air(vec3 look) {
	float horizon = max(0.0, 1.0 - abs(look.y + 0.06) * 2.6);
	return mix(high, low, horizon * horizon * horizon);
}
