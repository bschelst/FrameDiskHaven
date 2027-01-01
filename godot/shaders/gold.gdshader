// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Gold that lies in the dark for three hundred years and still shines.
#include "water.gdshaderinc"
// red and green: slope, blue: light
uniform sampler2D relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 metal : source_color = vec3(1.0, 0.76, 0.33);
varying vec3 spot;
varying vec3 out_way;
varying vec3 side_way;
varying vec3 up_way;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
	side_way = MODEL_NORMAL_MATRIX * TANGENT;
	up_way = MODEL_NORMAL_MATRIX * BINORMAL;
}

void fragment() {
	vec3 place = in_sea(spot);
	vec3 way = spot - CAMERA_POSITION_WORLD;
	float far = length(way);
	vec3 eye = -way / max(far, 0.001);
	vec3 map = texture(relief, UV).rgb;
	vec2 bump = map.rg * 2.0 - 1.0;
	vec3 n = normalize(normalize(out_way) + normalize(side_way) * bump.x + normalize(up_way) * bump.y);
	n = dot(n, eye) < 0.0 ? normalize(n + eye * 0.4) : n;
	vec3 sun = normalize(LIGHT_WAY);
	float dance = caustics(place.xz + place.y * vec2(0.33, -0.27));
	// a mirror: what you see in it is the water above
	vec3 back = reflect(-eye, n);
	float bright = max(dot(back, sun), 0.0);
	vec3 seen = water(back) * 2.6 + vec3(0.10, 0.10, 0.07) * max(-back.y, 0.0);
	seen += vec3(0.95, 1.0, 0.85) * (pow(bright, 6.0) * 0.45 + pow(bright, 60.0) * 2.6) * (0.35 + dance);
	vec3 colour = metal * metal * (seen + 0.16 + 0.34 * max(dot(n, sun), 0.0) * (0.5 + dance)) * map.b * map.b * 1.7;
	ALBEDO = sink(colour, way * 0.8);
}
