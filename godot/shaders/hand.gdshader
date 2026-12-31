// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// There are no lamps in this app, so the hand brings its own light. Much cheaper then real ones.
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform sampler2D detail : filter_linear_mipmap;
uniform float strength = 0.72;
uniform vec3 moon = vec3(0.45, 0.35, -0.82);

const vec3 LAMP = vec3(-0.35, 0.80, 0.48);

void fragment() {
	vec4 fine = texture(detail, UV);
	vec2 bump = (fine.rg * 2.0 - 1.0) * 0.45;
	vec3 n = normalize(TANGENT * bump.x + BINORMAL * bump.y + NORMAL);
	vec3 eye = normalize(VIEW);
	vec3 moon_way = normalize((VIEW_MATRIX * vec4(moon, 0.0)).xyz);
	vec3 lamp_way = normalize((VIEW_MATRIX * vec4(LAMP, 0.0)).xyz);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);

	// light goes a bit into skin, red comes the furthest around the corner
	float lamp = dot(n, lamp_way);
	vec3 soft = max((vec3(lamp) + vec3(0.42, 0.20, 0.14)) / vec3(1.42, 1.20, 1.14), 0.0);
	float back = max((dot(n, moon_way) + 0.25) / 1.25, 0.0);
	vec3 light = soft * vec3(0.80, 0.74, 0.66);
	light += back * vec3(0.26, 0.33, 0.38);
	light += mix(vec3(0.030, 0.040, 0.045), vec3(0.075, 0.090, 0.10), dot(n, up) * 0.5 + 0.5);

	float rough = clamp(fine.a, 0.25, 1.0);
	float sharp = mix(70.0, 9.0, rough);
	float shine = pow(max(dot(n, normalize(lamp_way + eye)), 0.0), sharp) * step(0.0, lamp);
	float edge = pow(1.0 - max(dot(n, eye), 0.0), 4.0);
	vec3 gloss = vec3(0.80, 0.76, 0.70) * shine * (1.0 - rough) * 0.30;
	gloss += vec3(0.45, 0.58, 0.64) * edge * (0.06 + back * 0.30);

	vec3 colour = texture(skin, UV).rgb;
	// the light picture is quite orange
	colour = mix(vec3(dot(colour, vec3(0.30, 0.59, 0.11))), colour, strength);
	float hollow = fine.b * fine.b;
	ALBEDO = (colour * light + gloss) * hollow;
}
