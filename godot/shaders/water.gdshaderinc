// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
// The water around you when you are under the sea: its colour in every direction, and how things disappear in it.
uniform float clock = 0.0;
uniform sampler2D ripples : repeat_enable, filter_linear_mipmap;
// You swim by moving the whole sea. So light and current are counted in the sea itself, or they slide over everything.
uniform mat4 to_sea = mat4(1.0);
uniform mat3 sea_turn = mat3(1.0);
#define LIGHT_WAY (sea_turn * vec3(0.30, 0.92, -0.25))

vec3 in_sea(vec3 spot) {
	return (to_sea * vec4(spot, 1.0)).xyz;
}

vec3 water(vec3 look) {
	float up = look.y * 0.5 + 0.5;
	vec3 colour = mix(vec3(0.003, 0.018, 0.024), vec3(0.008, 0.062, 0.074), smoothstep(0.15, 0.55, up));
	colour = mix(colour, vec3(0.030, 0.190, 0.200), smoothstep(0.50, 1.0, up));
	return colour + vec3(0.050, 0.120, 0.110) * pow(max(dot(look, normalize(LIGHT_WAY)), 0.0), 7.0);
}

// red goes first, like in real water
vec3 sink(vec3 colour, vec3 way) {
	float far = length(way);
	return mix(water(way / max(far, 0.001)), colour, exp(-far * vec3(0.110, 0.062, 0.058)));
}

// the thin dancing lines of light on the bottom. Two layers that swim through each other, only where both are bright it shines
uniform sampler2D sunlight : repeat_enable, filter_linear_mipmap;
float caustics(vec2 at) {
	float a = texture(sunlight, at * 0.34 + vec2(0.021, 0.034) * clock).r;
	float b = texture(sunlight, at * 0.27 - vec2(0.029, 0.017) * clock + 0.37).r;
	float both = min(a, b);
	return both * both * both * 6.5;
}
