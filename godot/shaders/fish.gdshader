// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled, depth_draw_always;

// A real skin with scales that shine. Under the water you see it only as a soft shape.
uniform float clock = 0.0;
#include "waves.gdshaderinc"
uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;
uniform float sea_level = -5.0;
uniform vec3 moon_way = vec3(0.0, 1.0, 0.0);
instance uniform float phase = 0.0;
instance uniform float bend = 0.0;
varying vec3 spot;
varying vec3 out_way;
varying vec3 side_way;
varying vec3 up_way;

void vertex() {
	// the wave runs from the head to the tail and gets bigger on the way
	float back = clamp(0.5 - VERTEX.z, 0.0, 1.2);
	VERTEX.x += sin(phase - back * 4.4) * (0.012 + 0.105 * back * back);
	VERTEX.x += bend * 0.30 * VERTEX.z * VERTEX.z;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	out_way = MODEL_NORMAL_MATRIX * NORMAL;
	side_way = MODEL_NORMAL_MATRIX * TANGENT;
	up_way = MODEL_NORMAL_MATRIX * BINORMAL;
}

void fragment() {
	vec2 bump = texture(bumps, UV).rg * 2.0 - 1.0;
	vec3 n = normalize(normalize(out_way) + normalize(side_way) * bump.x * 1.3 + normalize(up_way) * bump.y * 1.3);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - spot);
	// small ripples make the shape dance a bit
	float ripple = sin(spot.x * 9.0 + clock * 2.3) * sin(spot.z * 8.0 - clock * 1.9);
	float under = sea_level + sea_height(spot.xz) + ripple * 0.025 - spot.y;

	vec3 paint = texture(skin, UV).rgb;
	// the fins are dark and dull, the silver parts work like small mirrors
	float silver = smoothstep(0.03, 0.30, dot(paint, vec3(0.33)));
	float moon = max(dot(n, moon_way), 0.0);
	vec3 colour = paint * (0.55 + 0.55 * (n.y * 0.5 + 0.5) + 2.0 * moon + 0.45 * max(dot(n, eye), 0.0));
	float half_way = max(dot(n, normalize(moon_way + eye)), 0.0);
	colour += vec3(0.80, 0.90, 0.95) * (pow(half_way, 40.0) * 0.9 + pow(half_way, 8.0) * 0.16) * (0.15 + silver);
	colour += vec3(0.16, 0.22, 0.24) * pow(1.0 - max(dot(n, eye), 0.0), 3.0) * (0.3 + silver);

	float wet = smoothstep(-0.01, 0.03, under);
	vec3 deep = colour * vec3(0.95, 1.40, 1.45) + vec3(0.008, 0.046, 0.052);
	colour = mix(colour, deep, wet);
	// white line where the back cuts the water
	colour += vec3(0.30, 0.36, 0.38) * (1.0 - smoothstep(0.0, 0.030, abs(under)));
	ALBEDO = colour;
	// deeper, or seen flat over the water, and it is gone
	float clear = exp(-max(under, 0.0) * 0.9) * smoothstep(0.05, 0.40, eye.y) * (0.80 + 0.20 * ripple);
	ALPHA = mix(1.0, clear, wet);
}
