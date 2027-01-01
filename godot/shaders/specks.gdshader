// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Small things that float in the water, and bubbles that go up. They stay in a box around your head.
uniform float clock = 0.0;
// 1 right after you dive
uniform float bubbles = 0.0;
const float BOX = 9.0;
varying float bright;
varying float ring;

void vertex() {
	// custom: where in the box, and 1 for a bubble
	ring = INSTANCE_CUSTOM.w;
	vec3 at = INSTANCE_CUSTOM.xyz * BOX;
	at += vec3(sin(clock * 0.21 + at.y), -0.05 * clock, cos(clock * 0.17 + at.x)) * vec3(0.25, 1.0, 0.25);
	at.y += ring * clock * 1.7;
	// what goes out on one side comes back on the other
	vec3 from_eye = mod(at - CAMERA_POSITION_WORLD, BOX) - BOX * 0.5;
	float away = length(from_eye);
	float size = mix(0.006, 0.030, ring);
	vec3 side = vec3(VIEW_MATRIX[0].x, VIEW_MATRIX[1].x, VIEW_MATRIX[2].x);
	vec3 up = vec3(VIEW_MATRIX[0].y, VIEW_MATRIX[1].y, VIEW_MATRIX[2].y);
	vec3 spot = CAMERA_POSITION_WORLD + from_eye + (side * VERTEX.x + up * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0);
	bright = smoothstep(0.35, 0.9, away) * (1.0 - smoothstep(BOX * 0.33, BOX * 0.5, away)) * mix(0.16, 0.5 * bubbles, ring);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float dot_shape = 1.0 - smoothstep(0.3, 1.0, r);
	float bubble = smoothstep(0.55, 0.85, r) * (1.0 - smoothstep(0.85, 1.0, r)) + 0.8 * (1.0 - smoothstep(0.05, 0.22, length(UV - vec2(0.36, 0.32))));
	ALBEDO = vec3(0.45, 0.85, 0.82) * bright * mix(dot_shape, bubble, ring);
}
