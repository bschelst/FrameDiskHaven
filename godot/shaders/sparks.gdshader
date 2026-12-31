// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// Burning bits of wood that fall from the mast. Custom: speed, and how long it burns.
#include "far_depth.gdshaderinc"
uniform float age = 0.0;
varying float hot;

void vertex() {
	vec3 at = INSTANCE_CUSTOM.xyz * age * exp(-age * 0.5) - vec3(0.0, 3.2, 0.0) * age * age;
	hot = age > 0.0 ? max(1.0 - age / INSTANCE_CUSTOM.w, 0.0) : 0.0;
	vec4 middle = MODELVIEW_MATRIX * vec4(at, 1.0);
	POSITION = far_place(PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * step(0.001, hot), 0.0, 0.0)));
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	ALBEDO = mix(vec3(1.0, 0.20, 0.03), vec3(1.0, 0.75, 0.42), hot) * exp(-dot(at, at) * 7.0) * hot * 2.2;
}
