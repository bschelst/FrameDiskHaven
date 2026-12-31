// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;

// What floats out of an open block, always turned to you.
uniform vec3 tint : source_color = vec3(0.5);
uniform float shown = 0.0;
uniform float icon = 0.0;
uniform float has_picture = 0.0;
uniform sampler2D icons : filter_linear_mipmap, repeat_disable;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - middle + vec3(0.0, 0.00001, 0.00001));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + vec3(0.00001, 0.0, 0.0));
	vec3 up = cross(to_eye, side);
	vec3 spot = middle + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + up * VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0);
}

void fragment() {
	if (has_picture > 0.5) {
		vec2 side = min(UV, 1.0 - UV);
		float edge = 1.0 - smoothstep(0.012, 0.02, min(side.x, side.y));
		ALBEDO = mix(texture(picture, UV).rgb, mix(tint, vec3(1.0), 0.4), edge);
		ALPHA = shown;
	} else {
		vec2 spot = (vec2(mod(icon, 8.0), floor(icon / 8.0)) + clamp(UV, 0.02, 0.98)) / vec2(8.0, 4.0);
		float drawn = texture(icons, spot).r;
		// a bit of light around the lines
		float shine = textureLod(icons, spot, 3.5).r * (1.0 - smoothstep(0.3, 0.5, length(UV - 0.5)));
		ALBEDO = mix(tint, vec3(1.0), 0.70 * drawn);
		ALPHA = clamp(drawn + shine * 0.45, 0.0, 1.0) * shown;
	}
}
