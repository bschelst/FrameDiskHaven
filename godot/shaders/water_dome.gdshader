// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Always around your eye, so it has no depth that you can see.
#include "water.gdshaderinc"
varying vec3 way;

void vertex() {
	way = VERTEX;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX + CAMERA_POSITION_WORLD, 1.0);
	POSITION.z = 0.000001 * POSITION.w;
}

void fragment() {
	vec3 colour = water(normalize(way));
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	ALBEDO = colour + (noise - 0.5) / 400.0;
}
