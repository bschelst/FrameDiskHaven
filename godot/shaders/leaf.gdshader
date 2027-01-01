// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Everything that grows on the bottom and moves with the water.
// The current comes and goes like the waves above, and it runs through the whole forest as one.
// The leaves are cut out of real triangles, so nothing has to be thrown away or sorted.
#include "water.gdshaderinc"
#include "current.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : filter_linear_mipmap;
// how far the top goes with the water, in parts of the plant
uniform float limp = 0.35;
// how much a leaf beats on its own
uniform float beats = 0.06;
// from here on a plant gets smaller and then it is gone, 0 is never
uniform float gone_at = 0.0;
uniform float gloss = 0.5;
uniform float rough = 0.9;
// for the plants with the plain leaf
uniform vec3 own : source_color = vec3(1.0);
varying vec3 spot;
varying vec3 out_way;
varying vec3 side_way;
varying vec3 up_way;
varying float free;

void vertex() {
	// custom: rhythm, height of the plant, two tints
	float tall = INSTANCE_CUSTOM.y;
	vec3 root = MODEL_MATRIX[3].xyz;
	if (gone_at > 0.0) {
		VERTEX *= 1.0 - smoothstep(gone_at * 0.6, gone_at, distance(root, CAMERA_POSITION_WORLD));
	}
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// uv2: how high the leaf is fixed to the plant, and how far this point is on the leaf
	float fixed_at = UV2.x / max(tall, 0.01);
	free = UV2.y;
	vec2 place = in_sea(root).xz;
	vec2 along = (sea_turn * vec3(CURRENT.x, 0.0, CURRENT.y)).xz;
	float stem = pull(place, UV2.x * 0.22 + INSTANCE_CUSTOM.x);
	float tip = pull(place, UV2.x * 0.22 + INSTANCE_CUSTOM.x + 0.25 + free * 0.9);
	float go = stem * pow(fixed_at, 1.6) * limp * tall;
	at.xz += along * go;
	at.y -= go * go / (2.0 * max(tall, 0.1));
	// the leaf itself comes later than the stem, and it beats like a flag
	float length_of = COLOR.a * 2.0;
	float beat = clock * 2.1 + COLOR.r * TAU + INSTANCE_CUSTOM.x * 9.0 - free * 3.6;
	float shear = tip * free * length_of * 0.34;
	at.xz += along * shear;
	// what goes aside also comes down, or the leaf gets longer
	at.y -= abs(shear * tip) * 0.17;
	vec3 flat_way = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// across the current, the same way for all sides of a round stem
	at.xz += vec2(-along.y, along.x) * sin(beat) * beats * free * length_of;
	at.y += sin(beat * 0.63 + 1.0) * beats * 0.8 * free * length_of;
	spot = at;
	side_way = normalize(MODEL_NORMAL_MATRIX * TANGENT);
	up_way = normalize(MODEL_NORMAL_MATRIX * BINORMAL);
	// it turns to the light and away from it while it beats
	out_way = normalize(flat_way - up_way * cos(beat) * beats * 4.0 * free);
	COLOR.rgb = vec3(COLOR.g, INSTANCE_CUSTOM.zw);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec3 place = in_sea(spot);
	vec3 way = spot - CAMERA_POSITION_WORLD;
	float far = length(way);
	vec3 eye = -way / max(far, 0.001);
	vec3 relief = texture(bumps, UV).rgb;
	vec2 bump = (relief.rg * 2.0 - 1.0) * (1.0 - smoothstep(4.0, 12.0, far));
	vec3 n = normalize(out_way);
	if (dot(n, eye) < 0.0) {
		n = -n;
	}
	n = normalize(n + normalize(side_way) * bump.x * rough + normalize(up_way) * bump.y * rough);
	vec3 paint = texture(skin, UV).rgb * own * leaf_tint(COLOR.g, COLOR.b);
	vec3 sun = normalize(LIGHT_WAY);
	float front = dot(n, sun);
	// light on this side, and the warm light that comes through from the other side
	float on = max(front, 0.0) * 0.85 + 0.15;
	float through = max(-front, 0.0) * 0.75 + 0.30 * pow(max(dot(-eye, sun), 0.0), 3.0);
	float dance = 0.55 + caustics(place.xz + place.y * vec2(0.33, -0.27)) * 0.75;
	float shade = COLOR.r * (0.72 + 0.28 * relief.b);
	vec3 colour = paint * vec3(0.62, 1.0, 0.90) * on * dance * 1.15;
	colour += paint * paint * vec3(1.5, 2.1, 1.0) * through * dance * 2.8;
	colour += paint * vec3(0.12, 0.24, 0.23);
	colour *= shade;
	// wet skin
	float shine = pow(max(dot(n, normalize(sun + eye)), 0.0), 26.0);
	colour += vec3(0.30, 0.55, 0.52) * shine * gloss * dance * shade;
	ALBEDO = sink(colour, way);
}
