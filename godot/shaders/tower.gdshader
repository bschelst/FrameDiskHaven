shader_type spatial;
// opaque on purpose: thousands of see-through boxes are too much for the headset
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform vec3 palette[9] : source_color;
uniform vec3 accent : source_color = vec3(0.56, 0.93, 1.0);
uniform float reveal = 1.0;

varying flat vec3 tint;
varying flat float lit;
varying flat float beat;
varying vec3 at;
varying float metres;

void vertex() {
	float recent = INSTANCE_CUSTOM.y;
	lit = INSTANCE_CUSTOM.w;
	tint = palette[int(INSTANCE_CUSTOM.x + 0.5)];
	beat = recent * (0.5 + 0.5 * sin(TIME * 1.8 + float(INSTANCE_ID) * 0.7));
	float grow = clamp(reveal * 1.6 - float(INSTANCE_ID % 97) / 160.0, 0.0, 1.0);
	VERTEX.y *= grow * grow * (3.0 - 2.0 * grow);
	at = vec3(VERTEX.x + 0.5, VERTEX.y, VERTEX.z + 0.5);
	metres = VERTEX.y * INSTANCE_CUSTOM.z;
}

void fragment() {
	vec2 side = abs(NORMAL.y) > 2.0 ? vec2(0.0) : min(at.xz, 1.0 - at.xz);
	float to_edge = max(side.x, side.y);
	float wide = fwidth(to_edge) * 1.2;
	float edge = 1.0 - smoothstep(0.05, 0.05 + max(wide, 0.03), to_edge);
	float is_top = step(0.999, at.y);
	// floors every 6 cm, fading out far away so they don't shimmer
	float floor_at = metres / 0.06;
	float step_px = fwidth(floor_at);
	float line = smoothstep(0.80, 0.90, fract(floor_at)) * (1.0 - smoothstep(0.15, 0.5, step_px));
	vec3 body = tint * mix(0.03, 0.38, at.y * at.y * at.y);
	vec3 colour = body + tint * line * 0.22 * (1.0 - is_top);
	colour = mix(colour, mix(tint, vec3(1.0), 0.18) * (0.35 + 0.75 * at.y), edge * 0.85);
	colour = mix(colour, mix(tint, vec3(1.0), 0.12), is_top * 0.9);
	colour += tint * beat * 0.55;
	float shape = max(edge, is_top);
	colour = mix(colour, accent * (0.55 + 0.45 * shape), lit > 0.9 ? 0.85 : shape * step(0.1, lit) * 0.9);
	ALBEDO = colour;
}
