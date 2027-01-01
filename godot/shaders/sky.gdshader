// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

// this runs for each pixel of the background in both eyes, so keep it short. The stars are a mesh.
#include "clouds.gdshaderinc"
#include "air.gdshaderinc"
uniform vec3 cloud : source_color = vec3(0.105, 0.135, 0.145);
uniform vec3 moon_way = vec3(0.0, 1.0, 0.0);
// the lightning: how bright, and both ends of it in the world
uniform float flash = 0.0;
uniform vec3 flash_low = vec3(0.0);
uniform vec3 flash_high = vec3(0.0, 1.0, 0.0);
varying vec3 way;

void vertex() {
	way = VERTEX;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// behind everything, also behind the sea
	POSITION.z = 0.000001 * POSITION.w;
}

vec3 above(vec3 look) {
	vec3 back = air(look);
	float thick = clouds(look);
	float near = max(dot(look, moon_way), 0.0);
	// the edge of a cloud lets the moon through, the middle does not. In a storm nearly nothing does
	float edge = thick * (1.0 - thick) * 4.0;
	back += vec3(0.030, 0.036, 0.040) * pow(near, 90.0) * (1.0 - thick);
	return mix(back, cloud * 0.35, thick * 0.8) + cloud * edge * (0.10 + 1.6 * pow(near, 14.0)) * (1.0 - 0.45 * storm);
}

void fragment() {
	vec3 look = normalize(way);
	vec3 back = look.y > 0.0 ? above(look) : air(look);
	if (flash > 0.0) {
		float to_top = max(dot(look, normalize(flash_high)), 0.0);
		float to_mast = max(dot(look, normalize(flash_low)), 0.0);
		// it burns inside the clouds, so they get light and the open sky nearly not
		float thick = look.y > 0.0 ? clouds(look) : 0.0;
		vec3 burn = vec3(0.60, 0.74, 1.0) * (pow(to_top, 26.0) * 0.75 + pow(to_top, 5.0) * 0.22 + 0.035);
		back += flash * (burn * (0.12 + 0.88 * thick) + vec3(0.05, 0.065, 0.09) * pow(to_mast, 8.0));
	}
	// just enough noise to hide the bands in the dark colours
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	ALBEDO = max(back + (noise - 0.5) / 700.0, vec3(0.0));
}
