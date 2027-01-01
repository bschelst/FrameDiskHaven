// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

// Fish that swim in rounds over the wrecks. All of it happens here, so it costs no time outside of the graphics chip.
#include "water.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap;
varying vec3 spot;
varying vec3 out_way;

void vertex() {
	// custom: place on the round, distance to the middle, speed, size. Colour: the middle, and the height change
	float angle = INSTANCE_CUSTOM.x * TAU + clock * INSTANCE_CUSTOM.z;
	float side = sign(INSTANCE_CUSTOM.z);
	float wide = INSTANCE_CUSTOM.y * (1.0 + 0.16 * sin(angle * 2.0 + INSTANCE_CUSTOM.x * 40.0));
	vec3 out_from = vec3(cos(angle), 0.0, sin(angle));
	vec3 ahead = vec3(-sin(angle), 0.0, cos(angle)) * side;
	vec3 middle = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	middle += out_from * wide;
	middle.y += COLOR.a * sin(angle * 1.5 + INSTANCE_CUSTOM.x * 19.0);
	float back = clamp(0.5 - VERTEX.z, 0.0, 1.2);
	float beat = clock * 7.0 + INSTANCE_CUSTOM.x * 90.0;
	float bent = VERTEX.x + sin(beat - back * 4.4) * (0.012 + 0.105 * back * back);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), ahead);
	spot = middle + (right * bent + vec3(0.0, VERTEX.y, 0.0) + ahead * VERTEX.z) * INSTANCE_CUSTOM.w;
	out_way = right * NORMAL.x + vec3(0.0, NORMAL.y, 0.0) + ahead * NORMAL.z;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0);
}

void fragment() {
	vec3 way = spot - CAMERA_POSITION_WORLD;
	vec3 n = normalize(out_way);
	vec3 paint = texture(skin, UV).rgb;
	float silver = smoothstep(0.03, 0.30, dot(paint, vec3(0.33)));
	float light = max(dot(n, normalize(LIGHT_WAY)), 0.0);
	float flat_on = max(dot(n, -normalize(way)), 0.0);
	vec3 colour = paint * vec3(0.7, 1.0, 1.0) * (0.35 + 1.2 * light + 0.35 * flat_on);
	// the sides work like mirrors for the blue water
	colour += vec3(0.10, 0.28, 0.28) * silver * (0.25 + pow(flat_on, 3.0) * 0.5);
	ALBEDO = sink(colour, way);
}
