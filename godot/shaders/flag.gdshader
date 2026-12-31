// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "far_depth.gdshaderinc"
uniform float clock = 0.0;
uniform float flash = 0.0;
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
varying float fold;

void vertex() {
	// fixed at the mast, free at the other end
	float free = UV.x;
	fold = cos(free * 9.0 - clock * 5.2 + UV.y * 1.2);
	VERTEX.z += sin(free * 9.0 - clock * 5.2 + UV.y * 1.2) * 0.42 * free;
	VERTEX.y -= free * free * 0.35;
	POSITION = far_place(PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
}

void fragment() {
	ALBEDO = texture(skin, UV).rgb * (0.42 + 0.20 * fold * UV.x + 1.4 * flash);
}
