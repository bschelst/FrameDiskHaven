// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// A ship that is on the bottom for a long time: holes in the wood, green on top, and one lamp that never went out.
#include "water.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 accent : source_color = vec3(0.56, 0.93, 1.0);
uniform vec3 lamp : source_color = vec3(1.0, 0.55, 0.20);
// place of the lamp on the ship itself
uniform vec3 lamp_at = vec3(-13.2, 10.6, 0.0);
// above this height nothing is left of it
uniform float broken_at = 11.0;
// 1 when it is selected, half when you point at it
instance uniform float lit = 0.0;
instance uniform float seed = 0.0;
varying vec3 spot;
varying vec3 inside;
varying vec3 out_way;

void vertex() {
	inside = VERTEX;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	// whole planks are gone, so the holes are longer than high
	vec3 rot = texture(ripples, vec2(inside.x * 0.045 + seed, inside.y * 0.13 + inside.z * 0.045)).rgb;
	float high = smoothstep(-1.5, broken_at, inside.y);
	float ragged = broken_at + (rot.r - 0.5) * 9.0;
	if (inside.y > ragged || rot.b < 0.24 + 0.17 * high) {
		discard;
	}
	vec3 place = in_sea(spot);
	vec3 way = spot - CAMERA_POSITION_WORLD;
	vec3 n = normalize(FRONT_FACING ? out_way : -out_way);
	vec3 paint = texture(skin, UV).rgb;
	float grey = dot(paint, vec3(0.33));
	// plants and sand lie on everything that looks up
	float grown = smoothstep(0.15, 0.85, n.y + (rot.g - 0.5) * 1.1);
	vec3 colour = mix(mix(vec3(grey), paint, 0.55) * vec3(0.85, 1.0, 0.92), vec3(0.115, 0.185, 0.120) * (0.6 + rot.r), grown * 0.75);
	float light = max(dot(n, normalize(LIGHT_WAY)), 0.0);
	vec3 shine = vec3(0.50, 0.95, 0.92) * (0.16 + 0.85 * light + caustics(place.xz + place.y * vec2(0.33, -0.27)) * 0.9 * light);
	shine += vec3(0.05, 0.10, 0.11) * (n.y * 0.5 + 0.5);
	vec3 to = lamp_at - inside;
	float flame = 0.86 + 0.14 * sin(clock * 5.0 + seed * 40.0) * sin(clock * 2.3);
	shine += lamp * flame * 7.0 * (0.4 + 0.6 * max(dot(n, normalize(mat3(MODEL_MATRIX) * to)), 0.0)) / (1.0 + dot(to, to) * 0.16);
	colour *= shine * 1.7;
	// the edge of a hole is light, fresh wood
	float edge = 1.0 - smoothstep(0.0, 0.03, rot.b - (0.24 + 0.17 * high));
	colour *= 1.0 - 0.45 * edge;
	float rim = pow(1.0 - abs(dot(n, normalize(way))), 2.0);
	colour += accent * lit * (0.05 + 0.55 * rim);
	ALBEDO = sink(colour, way * mix(1.0, 0.55, lit));
}
