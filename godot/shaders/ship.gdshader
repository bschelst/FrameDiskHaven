// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Wood, ropes and sails in the light of the moon and of the lanterns on deck.
#include "far_depth.gdshaderinc"
uniform float clock = 0.0;
#include "waves.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;
uniform float bumpy = 0.0;
uniform float cloth = 0.0;
uniform float sea_level = -5.0;
uniform vec3 moon_way = vec3(0.0, 1.0, 0.0);
uniform float flash = 0.0;
uniform vec3 flash_from = vec3(0.0);
uniform vec3 lamps[4];
uniform vec3 lamp : source_color = vec3(1.0, 0.55, 0.20);
varying vec3 spot;
varying vec3 inside;
varying vec3 out_way;
varying vec3 side_way;
varying vec3 up_way;

void vertex() {
	if (cloth > 0.5) {
		// the wind plays with the sails
		VERTEX.x += sin(clock * 1.3 + VERTEX.y * 0.9 + VERTEX.z * 0.7) * 0.05;
	}
	inside = VERTEX;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
	side_way = MODEL_NORMAL_MATRIX * TANGENT;
	up_way = MODEL_NORMAL_MATRIX * BINORMAL;
	POSITION = far_place(PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0));
}

void fragment() {
	float water = sea_level + sea_height(spot.xz);
	if (spot.y < water) {
		discard;
	}
	vec4 paint = texture(skin, UV);
	if (cloth > 0.5 && paint.a < 0.5) {
		discard;
	}
	vec2 bump = (texture(bumps, UV).rg * 2.0 - 1.0) * bumpy;
	vec3 n = normalize(out_way) + normalize(side_way) * bump.x + normalize(up_way) * bump.y;
	n = normalize(FRONT_FACING ? n : -n);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - spot);

	float moon = max(dot(n, moon_way), 0.0);
	// a sail lets the moon through
	float through = cloth * max(dot(-n, moon_way), 0.0);
	vec3 light = vec3(0.95, 1.0, 1.02) * (moon * 1.5 + through * 0.75);
	light += mix(vec3(0.045, 0.055, 0.060), vec3(0.17, 0.21, 0.225), n.y * 0.5 + 0.5);
	light += vec3(0.16, 0.19, 0.20) * max(dot(n, normalize(vec3(eye.x, 0.55, eye.z))), 0.0);
	// hard light from above when the lightning strikes, also through the sails
	float burn = dot(n, normalize(flash_from - spot));
	light += vec3(1.55, 1.75, 2.10) * flash * (3.0 * max(burn * 0.75 + 0.25, 0.0) + 1.8 * cloth * max(-burn, 0.0) + 0.9);
	vec3 warm = vec3(0.0);
	for (int k = 0; k < 4; k++) {
		vec3 to = lamps[k] - inside;
		float far = dot(to, to);
		float flame = 0.88 + 0.12 * sin(clock * (7.0 + float(k)) + float(k) * 2.1) * sin(clock * 3.1 + float(k));
		warm += lamp * flame * (0.35 + 0.65 * max(dot(n, normalize(to + 0.0001)), 0.0)) * 5.0 / (1.0 + far * 0.55);
	}
	vec3 colour = paint.rgb * (cloth > 0.5 ? vec3(0.62, 0.60, 0.57) : vec3(1.0)) * (light * 1.25 + warm);
	float edge = pow(1.0 - abs(dot(n, eye)), 4.0) * (0.2 + moon);
	colour += vec3(0.10, 0.125, 0.135) * edge;
	// wet wood just above the water
	float wet = 1.0 - smoothstep(0.1, 1.3, spot.y - water);
	colour *= 1.0 - 0.55 * wet;
	// a bit of night between you and the ship
	ALBEDO = mix(colour, vec3(0.020, 0.024, 0.024), 0.10);
}
