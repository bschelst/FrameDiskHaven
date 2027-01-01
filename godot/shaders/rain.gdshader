// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Every drop is one thin streak. They fall around you but never where you stand, so the folders stay easy to read.
uniform float clock = 0.0;
uniform float amount = 0.0;
uniform float flash = 0.0;
const float HIGH = 15.0;
const float LOW = -5.0;
varying float bright;

void vertex() {
	// custom: place around you, distance, where it begins, speed
	float seed = INSTANCE_CUSTOM.z;
	float falls = fract(seed + clock * (0.45 + 0.18 * INSTANCE_CUSTOM.w));
	float angle = INSTANCE_CUSTOM.x * TAU;
	vec3 wind = vec3(0.16, -1.0, 0.07);
	vec3 foot = vec3(cos(angle), 0.0, sin(angle)) * INSTANCE_CUSTOM.y;
	foot.xz -= wind.xz * (HIGH - LOW) * 0.5;
	foot += wind * vec3(HIGH - LOW, 0.0, HIGH - LOW) * falls;
	foot.y = mix(HIGH, LOW, falls);
	vec3 along = normalize(wind);
	vec3 eye = CAMERA_POSITION_WORLD - foot;
	vec3 side = normalize(cross(along, eye));
	float away = length(eye);
	// never thinner than about a pixel, that only flickers
	float wide = max(0.004, away * 0.0011);
	VERTEX = foot + side * VERTEX.x * wide + along * VERTEX.y * 0.55;
	// with little rain only a part of the drops is there
	float here = step(fract(seed * 7.31), amount);
	bright = here * (0.004 / wide) * smoothstep(0.0, 0.06, falls) * (1.0 - smoothstep(0.90, 1.0, falls)) * (1.0 - smoothstep(16.0, 24.0, away));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
	// behind the folders, in front of the sea and the ship
	POSITION.z = min(POSITION.z, 0.0042 * POSITION.w);
}

void fragment() {
	float soft = 1.0 - abs(UV.y * 2.0 - 1.0);
	ALBEDO = vec3(0.50, 0.60, 0.64) * bright * soft * (0.34 + 1.6 * flash);
}
