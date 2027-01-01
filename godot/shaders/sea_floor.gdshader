// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

// Sand with small ridges, and the light of the waves above it.
#include "water.gdshaderinc"
uniform vec3 sand : source_color = vec3(0.66, 0.62, 0.50);
// what lies or grows here makes it darker, for a square of 64 m
uniform sampler2D shadows : source_color, repeat_disable, filter_linear_mipmap, hint_default_white;
varying vec3 spot;
varying vec2 at;
varying vec3 out_way;

void vertex() {
	at = VERTEX.xz;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 way = spot - CAMERA_POSITION_WORLD;
	float far = length(way);
	vec3 patchy = texture(ripples, at * 0.031).rgb;
	// ridges from the current, they bend with the patches and disappear before they can flicker
	float across = at.x * 0.8 + at.y * 2.1 + (patchy.r - 0.5) * 7.0;
	float seen = 1.0 - smoothstep(0.5, 2.0, fwidth(across * 3.2));
	float ridge = sin(across * 3.2) * seen;
	vec3 grain = texture(ripples, at * 1.9).rgb;
	// loose grains and bits of shell, only when you are close
	float crumbs = smoothstep(0.62, 0.85, texture(ripples, at * 2.7 + patchy.rg).b) * grain.r * (1.0 - smoothstep(2.0, 7.0, far));
	float shade = 0.72 + 0.13 * ridge + 0.22 * (grain.b - 0.5) + 0.45 * (patchy.b - 0.5);
	float lit = max(dot(normalize(out_way), normalize(LIGHT_WAY)), 0.0);
	vec3 colour = sand * (shade + crumbs * 0.35) * vec3(0.80, 1.0, 0.94) * (0.14 + 0.36 * lit);
	colour += sand * vec3(0.55, 1.0, 0.92) * caustics(at) * 0.75 * lit * (1.0 - smoothstep(14.0, 30.0, far));
	colour *= texture(shadows, at / 64.0 + 0.5).rgb;
	ALBEDO = sink(colour, way);
}
