// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// light around a disc. Cheaper than real glow, and foveated rendering keeps working.
uniform vec3 palette[9] : source_color;
uniform vec3 brand : source_color = vec3(1.0, 0.69, 0.18);
varying flat vec4 data;
varying vec2 at;

void vertex() {
	data = INSTANCE_CUSTOM;
	at = VERTEX.xz;
}

void fragment() {
	float r = length(at);
	// 18 cm wide on each disc, see HALO in city.gd
	float inner = data.w / (data.w + 0.18);
	float glow = smoothstep(1.0, inner, r) * step(inner, r);
	vec3 tint = data.z < 0.5 || data.z > 2.5 ? brand : palette[int(data.x + 0.5)];
	ALBEDO = tint * glow * glow * (0.30 + 0.5 * data.y);
	ALPHA = 1.0;
}
