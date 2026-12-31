shader_type sky;

// this runs for each pixel of the background in both eyes, so keep it short. The stars are a mesh.
uniform vec3 low : source_color = vec3(0.115, 0.070, 0.030);
uniform vec3 high : source_color = vec3(0.012, 0.030, 0.034);

void sky() {
	float horizon = max(0.0, 1.0 - abs(EYEDIR.y + 0.06) * 2.6);
	// just enough noise to hide the bands in the dark colours
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	COLOR = max(mix(high, low, horizon * horizon * horizon) + (noise - 0.5) / 700.0, vec3(0.0));
}
