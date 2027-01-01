// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// A fishing net. UV counts the meshes of the net, and where COLOR.r is 1 it is a solid rope.
#include "water.gdshaderinc"
uniform vec3 cord : source_color = vec3(0.62, 0.66, 0.52);
varying vec3 spot;
varying vec3 out_way;

void vertex() {
	// the current plays with the rope, and hardly with what lies on the sand
	float loose = VERTEX.y * VERTEX.y * 0.006;
	VERTEX.x += sin(clock * 0.7 + VERTEX.y * 0.5) * loose;
	VERTEX.z += cos(clock * 0.53 + VERTEX.y * 0.4) * loose;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 across = vec2(UV.x + UV.y, UV.x - UV.y);
	vec2 off = 0.5 - abs(fract(across) - 0.5);
	vec2 soft = max(fwidth(across), vec2(0.001));
	// thinner than a pixel: then less bright, not flickering
	vec2 line = (1.0 - smoothstep(vec2(0.032), vec2(0.032) + soft, off)) * min(vec2(1.0), 0.10 / soft);
	float rope = max(max(line.x, line.y), COLOR.r);
	vec3 way = spot - CAMERA_POSITION_WORLD;
	vec3 place = in_sea(spot);
	float light = 0.35 + 0.45 * abs(dot(normalize(out_way), normalize(LIGHT_WAY))) + 0.35 * caustics(place.xz + place.y * 0.3);
	ALBEDO = sink(cord * light, way);
	ALPHA = rope * 0.92;
}
