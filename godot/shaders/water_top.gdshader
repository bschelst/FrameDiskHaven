// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// The sea seen from below. Straight up you look through it, further away it is a dark mirror.
#include "water.gdshaderinc"
varying vec3 spot;
varying vec2 on_water;

void vertex() {
	on_water = VERTEX.xz;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 way = spot - CAMERA_POSITION_WORLD;
	vec3 look = normalize(way);
	vec2 slope = texture(ripples, on_water / 17.0 + vec2(0.021, 0.034) * clock).rg * 2.0 - 1.0;
	slope += (texture(ripples, on_water / 6.5 - vec2(0.030, 0.047) * clock).rg * 2.0 - 1.0) * 0.6;
	vec3 n = normalize(vec3(slope.x * 0.55, 1.0, slope.y * 0.55));
	float steep = clamp(dot(look, n), 0.0, 1.0);
	// water bends the light, past about 48 degrees nothing of the sky comes through
	float bent = 1.33 * sqrt(1.0 - steep * steep);
	float through = 1.0 - smoothstep(0.86, 1.02, bent);
	vec3 mirror = water(reflect(look, n)) * 0.55;
	vec3 sky = vec3(0.060, 0.250, 0.260);
	float moon = max(dot(normalize(look + vec3(slope.x, 0.0, slope.y) * 0.22), normalize(LIGHT_WAY)), 0.0);
	sky += vec3(0.75, 0.95, 0.88) * (pow(moon, 220.0) * 1.3 + pow(moon, 26.0) * 0.28);
	vec3 colour = mix(mirror, sky, through);
	// light catches in the sides of the waves
	colour += vec3(0.10, 0.27, 0.26) * pow(clamp(length(slope) * 0.9, 0.0, 1.0), 3.0) * (0.3 + through);
	ALBEDO = sink(colour, way * 0.6);
}
