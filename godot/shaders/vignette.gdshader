// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float amount = 0.0;
varying vec2 at;

void vertex() {
	at = VERTEX.xy * 2.0;
	POSITION = vec4(at, 1.0, 1.0);
}

void fragment() {
	float r = length(at);
	ALBEDO = vec3(0.004, 0.010, 0.012);
	ALPHA = smoothstep(1.05 - amount * 0.55, 1.35 - amount * 0.55, r) * step(0.01, amount);
}
