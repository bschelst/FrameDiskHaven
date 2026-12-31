// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// custom: x = file class, y = highlight, z = kind (0 focus, 1 folder, 2 far folder, 3 way up), w = radius
uniform vec3 palette[9] : source_color;
uniform vec3 brand : source_color = vec3(1.0, 0.69, 0.18);
uniform vec3 accent : source_color = vec3(0.56, 0.93, 1.0);

varying flat vec4 data;
varying flat vec3 tint;
varying vec2 at;
varying float up;

void vertex() {
	data = INSTANCE_CUSTOM;
	tint = palette[int(INSTANCE_CUSTOM.x + 0.5)];
	at = VERTEX.xz;
	up = NORMAL.y;
}

float ring(float r, float where, float width) {
	float soft = fwidth(r);
	return 1.0 - smoothstep(width, width + soft * 1.5, abs(r - where));
}

void fragment() {
	float r = length(at);
	float radius = data.w;
	bool focus = data.z < 0.5;
	vec3 rim = focus || data.z > 2.5 ? brand : tint * 0.8 + 0.12;
	vec3 colour = vec3(0.006, 0.014, 0.015) + tint * 0.13 * (1.0 - r) * (1.0 - r);
	// one ring every 25 cm, so you can feel how big a disc is
	float metres = r * radius / 0.25;
	float calm = 1.0 - smoothstep(0.2, 0.6, fwidth(metres));
	colour += rim * 0.07 * (1.0 - smoothstep(0.012, 0.012 + fwidth(metres) * 1.5, abs(fract(metres) - 0.5))) * calm;
	float spoke = abs(fract(atan(at.y, at.x) / 6.28318 * 24.0) - 0.5);
	// rim and ticks have the same width in metres on each disc
	float edge = (1.0 - r) * radius;
	float soft = fwidth(edge) * 1.5;
	colour += rim * 0.45 * smoothstep(0.035, 0.035 + soft, edge) * (1.0 - smoothstep(0.055, 0.055 + soft, edge)) * step(0.40, spoke) * calm;
	colour += rim * (1.0 - smoothstep(0.011, 0.011 + soft, edge));
	if (up < 0.5) {
		colour = up < -0.5 ? vec3(0.006, 0.014, 0.015) + rim * ring(r, 0.95, 0.02) : rim * 0.45;
	}
	// from a ranking: only the rim. Pointed at: the whole disc
	float mark = data.y > 0.9 ? 0.18 + 0.82 * ring(r, 0.97, 0.03) : 0.0;
	colour = mix(colour, accent * max(mark, ring(r, 0.97, 0.03)), data.y > 0.9 ? 0.8 : ring(r, 0.97, 0.03) * step(0.1, data.y));
	ALBEDO = colour * (data.z > 1.5 && data.z < 2.5 ? 0.6 : 1.0);
}
