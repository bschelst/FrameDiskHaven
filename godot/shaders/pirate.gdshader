// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// The men on deck, in the same moon and lantern light as the ship they stand on.
#include "far_depth.gdshaderinc"
uniform float clock = 0.0;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 moon_way = vec3(0.0, 1.0, 0.0);
uniform float flash = 0.0;
uniform vec3 flash_from = vec3(0.0);
// in the world, they walk around so their own place says nothing
uniform vec3 lamps[4];
uniform vec3 lamp : source_color = vec3(1.0, 0.64, 0.36);
varying vec3 spot;
varying vec3 out_way;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
	POSITION = far_place(PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0));
}

float high(vec2 at) {
	return dot(texture(skin, at).rgb, vec3(0.35, 0.5, 0.15));
}

void fragment() {
	vec4 paint = texture(skin, UV);
	if (paint.a < 0.4) {
		discard;
	}
	vec3 eye = normalize(CAMERA_POSITION_WORLD - spot);
	vec3 n = normalize(FRONT_FACING ? out_way : -out_way);
	// dark spots in the picture are deeper, that gives pores and threads
	vec3 dx = dFdx(spot);
	vec3 dy = dFdy(spot);
	float here = dot(paint.rgb, vec3(0.35, 0.5, 0.15));
	float rise_x = high(UV + dFdx(UV)) - here;
	float rise_y = high(UV + dFdy(UV)) - here;
	vec3 side = cross(dy, n);
	vec3 up = cross(n, dx);
	float area = dot(dx, side);
	vec3 slope = sign(area) * (rise_x * side + rise_y * up);
	n = normalize(abs(area) * n - slope * 0.0035);

	float open = mix(0.35, 1.0, COLOR.r);
	float moon = max(dot(n, moon_way), 0.0);
	vec3 half_way = normalize(moon_way + eye);
	vec3 light = vec3(0.95, 1.0, 1.02) * moon * 1.5;
	light += mix(vec3(0.045, 0.055, 0.060), vec3(0.17, 0.21, 0.225), n.y * 0.5 + 0.5) * open;
	light += vec3(0.16, 0.19, 0.20) * max(dot(n, normalize(vec3(eye.x, 0.55, eye.z))), 0.0) * open;
	float burn = dot(n, normalize(flash_from - spot));
	light += vec3(1.55, 1.75, 2.10) * flash * (3.0 * max(burn * 0.75 + 0.25, 0.0) + 0.9) * open;
	vec3 warm = vec3(0.0);
	float wet = pow(max(dot(n, half_way), 0.0), 28.0) * 0.16;
	for (int k = 0; k < 4; k++) {
		vec3 to = lamps[k] - spot;
		float far = dot(to, to);
		vec3 way = normalize(to + 0.0001);
		float flame = 0.88 + 0.12 * sin(clock * (7.0 + float(k)) + float(k) * 2.1) * sin(clock * 3.1 + float(k));
		float falls = flame * 4.0 / (1.0 + far * 0.55);
		warm += lamp * falls * (0.25 + 0.75 * max(dot(n, way), 0.0));
		wet += pow(max(dot(n, normalize(way + eye)), 0.0), 28.0) * falls * 0.10;
	}
	vec3 colour = paint.rgb * (light * 1.5 + warm * open) + vec3(wet) * open * (0.3 + paint.rgb);
	float edge = pow(1.0 - abs(dot(n, eye)), 4.0) * (0.2 + moon);
	colour += vec3(0.10, 0.125, 0.135) * edge * open;
	// the same bit of night as over the ship
	ALBEDO = mix(colour, vec3(0.020, 0.024, 0.024), 0.10);
}
