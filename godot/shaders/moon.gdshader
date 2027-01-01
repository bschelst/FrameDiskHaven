// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "clouds.gdshaderinc"
uniform sampler2D surface : source_color, filter_linear_mipmap;
uniform sampler2D height : filter_linear_mipmap;
uniform vec3 sun = vec3(0.0, 0.0, 1.0);
varying vec3 normal;
varying vec3 east;
varying vec3 north;
varying vec3 way;

void vertex() {
	normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	east = normalize(MODEL_NORMAL_MATRIX * TANGENT);
	north = cross(normal, east);
	way = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// far behind the ship and the boats
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = 0.000002 * POSITION.w;
}

void fragment() {
	// the height map makes the craters throw light and dark near the shadow line
	vec2 dot_size = vec2(1.0 / 1024.0, 1.0 / 512.0);
	float right = texture(height, UV + vec2(dot_size.x, 0.0)).r - texture(height, UV - vec2(dot_size.x, 0.0)).r;
	float down = texture(height, UV + vec2(0.0, dot_size.y)).r - texture(height, UV - vec2(0.0, dot_size.y)).r;
	vec3 bumpy = normalize(normalize(normal) - 5.0 * (right * normalize(east) - down * normalize(north)));
	// moon dust throws light back the way it came, so it is flatter than a normal ball
	float light = pow(max(dot(bumpy, sun), 0.0), 0.65);
	vec3 rock = texture(surface, UV).rgb;
	rock = rock * rock * 3.4;
	vec3 colour = rock * (light * vec3(0.98, 0.95, 0.88) + vec3(0.006, 0.009, 0.012));
	ALBEDO = mix(colour, vec3(0.012, 0.017, 0.019), max(clouds(normalize(way)) * 0.9, storm * 0.80));
}
