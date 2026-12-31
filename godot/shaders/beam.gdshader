// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 brand : source_color = vec3(1.0, 0.69, 0.18);
varying flat vec4 data;

void vertex() {
	data = INSTANCE_CUSTOM;
}

void fragment() {
	// a small pulse runs down now and then
	float run = fract(TIME * 0.12 + data.x);
	float pulse = smoothstep(0.06, 0.0, abs(UV.y - run));
	ALBEDO = brand * (0.07 + 0.55 * pulse) * data.y;
	ALPHA = 1.0;
}
