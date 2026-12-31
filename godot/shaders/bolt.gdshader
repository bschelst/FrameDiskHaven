// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// A ribbon that always shows its flat side, with a thin white hart and blue air around it.
#include "far_depth.gdshaderinc"
uniform float grown = 0.0;
uniform float stem = 0.0;
uniform float twigs = 0.0;
uniform vec3 air_colour : source_color = vec3(0.60, 0.74, 1.0);

void vertex() {
	vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * NORMAL;
	at += normalize(cross(along, at) + vec3(0.00001, 0.0, 0.0)) * UV.x * UV2.x;
	POSITION = far_place(PROJECTION_MATRIX * vec4(at, 1.0));
}

void fragment() {
	if (UV.y > grown) {
		discard;
	}
	float beside = UV.x * UV.x;
	float power = COLOR.r * mix(twigs, stem, COLOR.b);
	// the top is hidden in the clouds
	power *= smoothstep(0.0, 0.16, UV.y);
	// the shine has no hard ends: soft at the front that comes down, and at the mast
	power *= mix(1.0, (1.0 - smoothstep(grown - 0.15, grown, UV.y)) * (1.0 - smoothstep(0.72, 1.0, UV.y)), COLOR.g);
	vec3 thread = vec3(1.0) * 5.0 * exp(-beside * 38.0) + air_colour * 0.85 * max(exp(-beside * 5.0) - 0.0067, 0.0);
	vec3 shine = air_colour * 0.17 * (1.0 - beside) * (1.0 - beside) * exp(-beside * 2.5);
	// against rings in the dark, the same as in the sky
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	ALBEDO = mix(thread, shine, COLOR.g) * power * (1.0 + (noise - 0.5) * 0.25);
}
