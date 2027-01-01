// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// One photo that floats around you. Solid and without see-through parts, twenty of them may cost nearly nothing.
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 brand : source_color = vec3(1.0, 0.7, 0.28);
uniform vec3 accent : source_color = vec3(0.56, 0.93, 1.0);
uniform vec2 size = vec2(1.0);
// 1 when you point at it
uniform float lit = 0.0;

void fragment() {
	vec2 from_edge = min(UV, 1.0 - UV) * size;
	float edge = min(from_edge.x, from_edge.y);
	float line = mix(0.004, 0.012, lit);
	float soft = fwidth(edge);
	float rim = 1.0 - smoothstep(line, line + soft, edge);
	vec2 at = FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y);
	vec4 photo = texture(picture, at);
	vec3 colour = mix(vec3(0.02, 0.03, 0.035), photo.rgb, photo.a) * (FRONT_FACING ? 0.92 + 0.08 * lit : 0.25);
	ALBEDO = mix(colour, mix(brand * 0.55, accent, lit), rim);
}
