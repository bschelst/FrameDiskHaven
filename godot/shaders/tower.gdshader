// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
// opaque on purpose: thousands of see-through boxes are too much for the headset
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform vec3 palette[9] : source_color;
uniform vec3 accent : source_color = vec3(0.56, 0.93, 1.0);
uniform float reveal = 1.0;
// 1 when you walk between the blocks, then they get windows like a city at night
uniform float streets = 0.0;
// 8 by 4 little pictures, white on black
uniform sampler2D icons : filter_linear_mipmap, repeat_disable;

varying flat vec3 tint;
varying flat float lit;
varying flat float beat;
varying vec3 at;
varying float metres;
varying flat float icon;
varying flat float tall;
varying flat float number;
varying flat vec3 face;
// block and eye, measured in block widths
varying vec3 here;
varying flat vec3 eye;

// Colour of the little room behind the window, a is how much of the window you see.
vec4 room(vec2 flat_at, vec2 slope, float size, float pixel) {
	vec2 at_glass = flat_at / size;
	float window = 1.0 - smoothstep(0.36, 0.36 + pixel, max(abs(at_glass.x), abs(at_glass.y)));
	if (window <= 0.0) {
		return vec4(0.0);
	}
	// the icon floats a bit behind the glass, the back wall is deeper
	vec2 at_icon = at_glass + slope * 0.13;
	vec2 at_wall = at_glass + slope * 0.30;
	float wall = 1.0 - smoothstep(0.24, 0.44, max(abs(at_wall.x), abs(at_wall.y)));
	vec2 cell = clamp(at_icon / 0.62 + 0.5, 0.02, 0.98);
	vec2 spot = (vec2(mod(icon, 8.0), floor(icon / 8.0)) + cell) / vec2(8.0, 4.0);
	float drawn = texture(icons, spot).r;
	vec3 inside = tint * (0.05 + 0.20 * wall);
	return vec4(mix(inside, mix(tint, vec3(1.0), 0.72) * 1.05, drawn), window);
}

// How much light there is in this spot of the wall: rows of windows, some dark, some with the light on.
vec3 windows(float beside, float metres_up) {
	vec2 cell = vec2((beside + 0.5) * 7.0, metres_up / 0.06);
	vec2 wide = fwidth(cell);
	float clear = 1.0 - smoothstep(0.25, 0.7, max(wide.x, wide.y));
	if (clear <= 0.0) {
		return vec3(0.0);
	}
	vec2 which = floor(cell);
	vec2 in_cell = abs(fract(cell) - 0.5);
	vec2 soft = max(wide, vec2(0.02));
	float pane = (1.0 - smoothstep(0.30 - soft.x, 0.30 + soft.x, in_cell.x)) * (1.0 - smoothstep(0.24 - soft.y, 0.24 + soft.y, in_cell.y));
	float dice = fract(sin(dot(vec3(which, number + face.x * 3.0 + face.z * 7.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	// the lamps are warm, a few have the colour of the file type
	float on = smoothstep(0.58, 0.62, dice) * (0.35 + 0.65 * fract(dice * 17.3));
	vec3 lamp = mix(vec3(1.0, 0.62, 0.26), tint, step(0.5, fract(dice * 7.7)) * 0.75);
	return lamp * pane * clear * (0.03 + on * 0.85) * step(0.5, 7.0 - which.x) * step(-0.5, which.x);
}

void vertex() {
	float recent = INSTANCE_CUSTOM.y;
	lit = INSTANCE_CUSTOM.w;
	// class and icon share one number
	int kinds = int(INSTANCE_CUSTOM.x + 0.5);
	tint = palette[clamp(kinds % 16, 0, 8)];
	icon = float(kinds / 16);
	number = float(INSTANCE_ID);
	beat = recent * (0.5 + 0.5 * sin(TIME * 1.8 + float(INSTANCE_ID) * 0.7));
	float grow = clamp(reveal * 1.6 - float(INSTANCE_ID % 97) / 160.0, 0.0, 1.0);
	VERTEX.y *= grow * grow * (3.0 - 2.0 * grow);
	// this one is open now, open_block.gd draws it
	VERTEX *= step(0.0, lit);
	at = vec3(VERTEX.x + 0.5, VERTEX.y, VERTEX.z + 0.5);
	metres = VERTEX.y * INSTANCE_CUSTOM.z;
	float width = max(length(MODEL_MATRIX[0].xyz), 0.00001);
	float height = max(length(MODEL_MATRIX[1].xyz), 0.00001);
	tall = height / width;
	face = NORMAL;
	here = vec3(VERTEX.x, VERTEX.y * tall, VERTEX.z);
	vec3 to_eye = CAMERA_POSITION_WORLD + mat3(INV_VIEW_MATRIX) * EYE_OFFSET - MODEL_MATRIX[3].xyz;
	eye = vec3(dot(to_eye, MODEL_MATRIX[0].xyz) / width, dot(to_eye, MODEL_MATRIX[1].xyz) / height, dot(to_eye, MODEL_MATRIX[2].xyz) / width) / width;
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
	if (streets > 0.0 && is_top < 0.5) {
		vec3 along = vec3(face.z, 0.0, -face.x);
		// dark walls, the light comes from the windows
		colour = mix(colour, tint * 0.035 + colour * 0.22 + windows(dot(here, along), metres), streets * (1.0 - edge * 0.5));
	}
	if (icon > 0.5) {
		vec3 look = here - eye;
		if (is_top > 0.5) {
			vec2 cell = here.xz / 0.72 + 0.5;
			float pixel = fwidth(cell.x);
			vec2 spot = (vec2(mod(icon, 8.0), floor(icon / 8.0)) + clamp(cell, 0.02, 0.98)) / vec2(8.0, 4.0);
			float drawn = texture(icons, spot).r;
			colour = mix(colour, tint * 0.10, drawn * (1.0 - smoothstep(0.06, 0.12, pixel)));
		} else if (tall > 0.4) {
			float size = min(tall, 1.0);
			vec3 right = vec3(face.z, 0.0, -face.x);
			vec2 on_face = vec2(dot(here, right), tall - size * 0.5 - here.y);
			float pixel = max(fwidth(on_face.x), fwidth(on_face.y)) / size;
			// too small to read, then it would only flicker
			float near = 1.0 - smoothstep(0.06, 0.12, pixel);
			if (near > 0.0) {
				float into = max(-dot(look, face), 0.05);
				vec4 seen = room(on_face, vec2(dot(look, right), -look.y) / into, size, pixel);
				colour = mix(colour, seen.rgb, seen.a * near);
			}
		}
	}
	colour += tint * beat * 0.55;
	float shape = max(edge, is_top);
	colour = mix(colour, accent * (0.55 + 0.45 * shape), lit > 0.9 ? 0.55 : shape * step(0.1, lit) * 0.9);
	ALBEDO = colour;
}
