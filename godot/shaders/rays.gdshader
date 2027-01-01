// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Beams of moonlight through the water. Turned to you around their own length.
uniform float clock = 0.0;
varying float bright;

void vertex() {
	vec3 along = normalize(mat3(MODEL_MATRIX) * vec3(0.30, 0.92, -0.25));
	vec3 foot = MODEL_MATRIX[3].xyz;
	vec3 at = foot + along * (VERTEX.y + 0.5) * INSTANCE_CUSTOM.y;
	vec3 side = normalize(cross(along, CAMERA_POSITION_WORLD - at));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at + side * VERTEX.x * INSTANCE_CUSTOM.z, 1.0);
	float away = distance(CAMERA_POSITION_WORLD.xz, foot.xz);
	bright = (0.55 + 0.45 * sin(clock * 0.31 + INSTANCE_CUSTOM.x * TAU)) * smoothstep(2.5, 6.0, away) * (1.0 - smoothstep(20.0, 34.0, away));
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float soft = (1.0 - x * x);
	float threads = 0.65 + 0.35 * sin(x * 11.0 + clock * 0.4) * sin(x * 5.0 - clock * 0.23);
	ALBEDO = vec3(0.045, 0.125, 0.118) * bright * soft * soft * threads * smoothstep(1.0, 0.35, UV.y) * smoothstep(0.0, 0.30, UV.y);
}
