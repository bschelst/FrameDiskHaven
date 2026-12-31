// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

// A few boats far away: a lantern just above the water, with its light in the water below.
uniform float clock = 0.0;
varying float bright;

void vertex() {
	// custom: place around you, speed, rhythm on the waves, brightness
	float angle = INSTANCE_CUSTOM.x * TAU + clock * INSTANCE_CUSTOM.y;
	vec3 way = vec3(cos(angle), 0.0, sin(angle));
	vec3 side = vec3(-way.z, 0.0, way.x);
	float rock = sin(clock * 0.9 + INSTANCE_CUSTOM.z * TAU) * 0.10;
	VERTEX = way * 90.0 + side * VERTEX.x + vec3(0.0, VERTEX.y + rock, 0.0);
	bright = INSTANCE_CUSTOM.w;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = 0.003;
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float lamp = exp(-dot(vec2(at.x, at.y + 0.40) * vec2(9.0, 18.0), vec2(at.x, at.y + 0.40) * vec2(9.0, 18.0)));
	float below = smoothstep(-0.25, 0.0, at.y) * (1.0 - smoothstep(0.0, 1.0, at.y));
	float trail = exp(-at.x * at.x * 60.0) * below * (0.8 + 0.2 * sin(at.y * 21.0 + clock * 2.3 + at.x * 9.0));
	ALBEDO = COLOR.rgb * bright * (lamp + trail * 0.16);
}
