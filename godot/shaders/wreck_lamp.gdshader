// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The glow of a lamp in the water, always turned to you.
uniform float clock = 0.0;
uniform vec3 glass = vec3(1.0, 0.56, 0.20);
varying float far;

void vertex() {
	vec3 middle = MODEL_MATRIX[3].xyz;
	vec3 side = vec3(VIEW_MATRIX[0].x, VIEW_MATRIX[1].x, VIEW_MATRIX[2].x);
	vec3 up = vec3(VIEW_MATRIX[0].y, VIEW_MATRIX[1].y, VIEW_MATRIX[2].y);
	far = distance(middle, CAMERA_POSITION_WORLD);
	// in front of the wood around it
	vec3 spot = middle + (side * VERTEX.x + up * VERTEX.y) * 2.6 + normalize(CAMERA_POSITION_WORLD - middle) * 0.25;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float glow = exp(-r * r * 9.0) * 0.45 + exp(-r * r * 160.0) * 1.2;
	glow *= 1.0 - smoothstep(0.7, 1.0, r);
	ALBEDO = glass * glow * (0.9 + 0.1 * sin(clock * 5.0)) * exp(-far * 0.045);
}
