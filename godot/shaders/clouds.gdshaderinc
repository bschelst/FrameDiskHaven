// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
// Clouds as a flat layer above and around you. The sky, the moon and the stars all ask the same clouds,
// so nothing see-through has to be drawn over the whole view.
#include "storm.gdshaderinc"
uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap, hint_default_black;
uniform float clock = 0.0;

float clouds(vec3 way) {
	vec2 at = way.xz / (max(way.y, -0.1) + 0.42);
	float big = textureLod(cloud_noise, at * 0.16 + vec2(0.0011, 0.0004) * clock, 0.0).r;
	float small = textureLod(cloud_noise, at * 0.47 + vec2(0.0024, -0.0007) * clock, 0.0).r;
	return smoothstep(mix(0.42, 0.22, storm), mix(0.78, 0.76, storm), big * 0.68 + small * 0.32) * smoothstep(0.0, 0.18, way.y);
}
