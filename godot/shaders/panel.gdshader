// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen : source_color, filter_linear_mipmap;
uniform float show = 1.0;

void fragment() {
	vec4 pixel = texture(screen, FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y));
	// opens like a shutter
	float open = step(abs(UV.y - 0.5), show * 0.5 + 0.001);
	ALBEDO = pixel.rgb;
	ALPHA = pixel.a * open * (FRONT_FACING ? 1.0 : 0.25);
}
