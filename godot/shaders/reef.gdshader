// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Hard things on the bottom: stones, corals, chests and what fell off the ships.
#include "water.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;
// 1: only the light and dark of the picture is used, the colour comes from the coral
uniform float alive = 0.0;
// how much sand and green lies on top
uniform float grown = 0.0;
uniform float gloss = 0.1;
uniform vec3 sand : source_color = vec3(0.60, 0.56, 0.45);
instance uniform vec4 tint : source_color = vec4(1.0);
// colour of the youngest parts, on top
instance uniform vec4 tip : source_color = vec4(1.0);
// where the sand is, in our own space, so the foot gets dark and dusty
instance uniform float foot = 0.0;
varying vec3 spot;
varying vec3 out_way;
varying vec3 side_way;
varying vec3 up_way;
varying float high;
varying float young;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	high = spot.y - MODEL_MATRIX[3].y - foot;
	young = VERTEX.y;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
	side_way = MODEL_NORMAL_MATRIX * TANGENT;
	up_way = MODEL_NORMAL_MATRIX * BINORMAL;
}

void fragment() {
	vec3 place = in_sea(spot);
	vec3 way = spot - CAMERA_POSITION_WORLD;
	float far = length(way);
	vec3 eye = -way / max(far, 0.001);
	vec2 bump = (texture(bumps, UV).rg * 2.0 - 1.0) * (1.0 - smoothstep(8.0, 20.0, far));
	vec3 n = normalize(normalize(out_way) + normalize(side_way) * bump.x + normalize(up_way) * bump.y);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 paint = texture(skin, UV).rgb;
	float grey = dot(paint, vec3(0.3, 0.5, 0.2));
	paint = mix(paint * tint.rgb, mix(tint.rgb, tip.rgb, smoothstep(0.35, 1.0, young * tip.a * 2.0)) * (0.25 + 1.9 * grey), alive);
	vec3 moss = texture(ripples, place.xz * 0.9 + place.y * 0.6).rgb;
	float dust = smoothstep(0.35, 0.95, n.y + (moss.b - 0.5) * 1.2) * grown;
	dust = max(dust, (1.0 - smoothstep(0.0, 0.10, high + (moss.r - 0.5) * 0.10)) * 0.85);
	paint = mix(paint, mix(sand * 0.75, vec3(0.13, 0.17, 0.07), smoothstep(0.45, 0.62, moss.g) * grown) * (0.45 + 1.6 * grey), dust);
	vec3 sun = normalize(LIGHT_WAY);
	float light = max(dot(n, sun), 0.0);
	float dance = caustics(place.xz + place.y * vec2(0.33, -0.27));
	vec3 colour = paint * vec3(0.62, 1.0, 0.92) * light * (0.50 + dance * 0.85);
	// what comes from the blue around it, and a little back from the sand
	colour += paint * (vec3(0.07, 0.17, 0.18) * (n.y * 0.5 + 0.7) + vec3(0.06, 0.07, 0.05) * max(-n.y, 0.0));
	colour *= 0.45 + 0.55 * smoothstep(-0.02, 0.30, high);
	float shine = pow(max(dot(n, normalize(sun + eye)), 0.0), 30.0);
	colour += vec3(0.45, 0.75, 0.72) * shine * gloss * (0.4 + dance) * (1.0 - dust);
	ALBEDO = sink(colour, way);
}
