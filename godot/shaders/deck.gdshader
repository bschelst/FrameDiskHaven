// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 brand : source_color = vec3(1.0, 0.69, 0.18);
varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float r = length(at);
	float soft = fwidth(r) * 1.5;
	float rim = 1.0 - smoothstep(0.008, 0.008 + soft, abs(r - 0.97));
	float inner = 1.0 - smoothstep(0.003, 0.003 + soft, abs(r - 0.82));
	float marks = step(0.46, abs(fract(atan(at.y, at.x) / 6.28318 * 36.0) - 0.5)) * step(0.88, r) * step(r, 0.93);
	ALBEDO = brand;
	ALPHA = (0.03 + 0.85 * rim + 0.35 * inner + 0.5 * marks) * step(r, 0.99);
}
