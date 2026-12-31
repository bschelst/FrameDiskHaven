// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

#include "far_depth.gdshaderinc"
uniform float clock = 0.0;
uniform vec3 lamp : source_color = vec3(1.0, 0.58, 0.22);

void vertex() {
	vec4 middle = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	POSITION = far_place(PROJECTION_MATRIX * (middle + vec4(VERTEX.xy, 0.6, 0.0)));
}

void fragment() {
	float away = length(UV * 2.0 - 1.0);
	float flame = 0.92 + 0.08 * sin(clock * 9.0) * sin(clock * 3.7);
	ALBEDO = lamp * flame * (exp(-away * away * 60.0) * 1.6 + 0.16 * pow(max(1.0 - away, 0.0), 2.5));
}
