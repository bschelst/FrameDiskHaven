// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// The inside of an open block and its lid. Light comes out of the bottom.
uniform vec3 tint : source_color = vec3(0.5);
uniform float open = 0.0;
uniform float icon = 0.0;
uniform sampler2D icons : filter_linear_mipmap, repeat_disable;

void fragment() {
	vec3 light = mix(tint, vec3(1.0), 0.55);
	int part = int(UV2.x + 0.5);
	vec3 colour;
	if (part == 0) {
		colour = mix(tint * 0.10, light * 0.95, UV.y * UV.y) * (0.35 + 0.65 * open);
	} else if (part == 1) {
		colour = light * (0.4 + 0.75 * open) * (1.15 - 0.6 * length(UV - 0.5));
	} else if (part == 2) {
		colour = mix(tint, vec3(1.0), 0.25);
	} else if (part == 3) {
		colour = mix(tint, vec3(1.0), 0.12) * 0.9;
		if (icon > 0.5) {
			vec2 cell = clamp((UV - 0.5) / 0.72 + 0.5, 0.02, 0.98);
			float drawn = texture(icons, (vec2(mod(icon, 8.0), floor(icon / 8.0)) + cell) / vec2(8.0, 4.0)).r;
			colour = mix(colour, tint * 0.10, drawn);
		}
	} else {
		// the light shines against the lid
		colour = mix(tint * 0.12, light * 0.55, open * (1.0 - 0.8 * length(UV - vec2(0.5, 0.35))));
	}
	ALBEDO = max(colour, vec3(0.0));
}
