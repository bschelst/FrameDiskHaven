// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

// A sea with real waves: the long ones move the mesh, the short ones come from a picture (scripts/make_sea.py)
// that slides over itself in three sizes.
#include "clouds.gdshaderinc"
#include "air.gdshaderinc"
#include "waves.gdshaderinc"
uniform sampler2D waves : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 moon_way = vec3(0.0, 1.0, 0.0);
uniform vec3 deep : source_color = vec3(0.018, 0.060, 0.072);
uniform vec3 crest : source_color = vec3(0.090, 0.260, 0.265);
uniform vec3 cloud : source_color = vec3(0.150, 0.185, 0.195);
// the lanterns of the big ship, in the world
uniform vec3 lantern_front = vec3(0.0);
uniform vec3 lantern_back = vec3(0.0);
uniform vec3 lamp : source_color = vec3(1.0, 0.56, 0.20);
// the lightning: how bright, and both ends of it in the world
uniform float flash = 0.0;
uniform vec3 flash_low = vec3(0.0);
uniform vec3 flash_high = vec3(0.0, 1.0, 0.0);
uniform vec3 moonlight : source_color = vec3(0.92, 0.94, 0.88);

varying vec2 calm_place;
varying vec3 way;
varying float height;
varying vec3 spot;

void vertex() {
	vec2 at = VERTEX.xz;
	float far = length(at);
	vec3 move = vec3(0.0);
	for (int n = 0; n < COUNT; n++) {
		float turn = turn_of(WAVES[n], at);
		float tall = WAVES[n].w * seen(WAVES[n], far) * swell();
		// the water goes round in circles, so the tops are sharper than the valleys
		move += vec3(-WAVES[n].x * sin(turn), cos(turn), -WAVES[n].y * sin(turn)) * tall;
	}
	calm_place = at;
	height = move.y;
	VERTEX += move;
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	spot = world.xyz;
	way = world.xyz - CAMERA_POSITION_WORLD;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * world;
	// always behind the folders, also when you pull them down under the water
	POSITION.z = 0.003;
}

void fragment() {
	float far = length(way);
	vec3 look = way / far;
	vec2 slope = vec2(0.0);
	for (int n = 0; n < COUNT; n++) {
		float k = TAU / WAVES[n].z;
		slope -= WAVES[n].xy * k * WAVES[n].w * sin(turn_of(WAVES[n], calm_place)) * seen(WAVES[n], far);
	}
	slope *= swell();
	// every size goes at the speed of its own waves, a bit turned so the seams never meet
	vec4 one = texture(waves, calm_place / 29.0 - vec2(0.027, 0.075) * clock);
	vec4 two = texture(waves, mat2(vec2(0.88, 0.47), vec2(-0.47, 0.88)) * calm_place / 11.0 - vec2(0.020, 0.128) * clock);
	vec4 wide = texture(waves, mat2(vec2(0.95, -0.31), vec2(0.31, 0.95)) * calm_place / 97.0 - vec2(0.018, 0.041) * clock);
	vec2 small = (one.rg * 2.0 - 1.0) * 1.0 + (two.rg * 2.0 - 1.0) * 0.55 + (wide.rg * 2.0 - 1.0) * 0.7;
	slope += small * mix(1.0, 0.55, smoothstep(30.0, 260.0, far));
	vec3 up = normalize(vec3(-slope.x, 1.0, -slope.y));

	vec3 mirror = reflect(look, up);
	mirror.y = sqrt(mirror.y * mirror.y + 0.012);
	mirror = normalize(mirror);
	float facing = clamp(dot(-look, up), 0.0, 1.0);
	float shine = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	// far away you see the sides of the waves, not a flat mirror
	shine *= mix(1.0, 0.72, smoothstep(20.0, 200.0, far));

	// the clouds with the glow of the moon in them, mirrored
	float near = max(dot(mirror, moon_way), 0.0);
	// one blurry look at the clouds is enough, sharp ones give hard spots on the water
	float thick = smoothstep(mix(0.36, 0.16, storm), mix(0.72, 0.52, storm), textureLod(cloud_noise, mirror.xz / (mirror.y + 0.42) * 0.16 + vec2(0.0011, 0.0004) * clock, 4.0).r);
	vec3 above = mix(air(mirror), cloud * (0.55 + 1.5 * near * near * near), thick * 0.85);

	// light goes through the thin top of a wave
	float top = smoothstep(-0.25, 0.95, height + (one.b - 0.5) * 0.5);
	float side = clamp(dot(up, normalize(vec3(moon_way.x, 0.9, moon_way.z))), 0.0, 1.0);
	vec3 body = mix(deep * 0.60, crest, top * top * 0.36) * (0.40 + 1.45 * side * side * side);
	vec3 colour = mix(body, above, shine);

	// the path of the moon: small sharp sparks close by, one broad shine far away
	float spread = smoothstep(8.0, 120.0, far);
	colour += moonlight * (0.030 * pow(near, 14.0) + mix(0.10, 0.17, spread) * pow(near, 90.0) + mix(1.5, 0.55, spread) * pow(near, mix(1100.0, 260.0, spread)));

	// the light of the ship on the waves, and the dark shape of the hull just in front of it
	vec3 front = lantern_front - spot;
	vec3 rear = lantern_back - spot;
	float close = 1.0 / (1.0 + 0.004 * dot(rear, rear));
	float glint = pow(max(dot(mirror, normalize(front)), 0.0), 240.0) + pow(max(dot(mirror, normalize(rear)), 0.0), 240.0);
	vec2 keel = lantern_front.xz - lantern_back.xz;
	float along = clamp(dot(spot.xz - lantern_back.xz, keel) / max(dot(keel, keel), 0.01), 0.0, 1.0);
	float beside = distance(spot.xz, lantern_back.xz + keel * along);
	colour *= 0.35 + 0.65 * smoothstep(2.0, 13.0, beside);
	colour += lamp * (glint * 1.1 + 0.05 * close * side);

	// foam only where a high wave breaks, in threads
	float breaks = smoothstep(0.30, 0.85, height / mix(1.0, 1.45, storm) + (wide.b - 0.5) * 0.7);
	float foam = breaks * smoothstep(0.20, 0.85, one.a * 0.75 + two.a * 0.55) * (1.0 - smoothstep(60.0, 220.0, far));
	// a bit of white along the hull
	foam = max(foam, (1.0 - smoothstep(2.5, 5.5, beside)) * smoothstep(0.35, 0.8, one.a + two.a * 0.6));
	colour = mix(colour, vec3(0.27, 0.31, 0.315) * (0.45 + 0.75 * side), foam * 0.8);

	if (flash > 0.0) {
		// the bolt is a line, so its mirror picture on the waves is one too
		vec3 a = normalize(flash_low - spot);
		vec3 b = normalize(flash_high - spot);
		vec3 middle = normalize(a + b);
		float off = dot(mirror, normalize(cross(a, b) + vec3(0.00001, 0.0, 0.0)));
		float on_line = smoothstep(dot(middle, b) - 0.08, dot(middle, b) + 0.01, dot(mirror, middle));
		vec3 white = vec3(0.70, 0.82, 1.0);
		colour += white * flash * on_line * (exp(-off * off * 900.0) * 1.3 + exp(-off * off * 30.0) * 0.10);
		vec2 to = flash_low.xz - spot.xz;
		float lit = 1.0 / (1.0 + 0.0009 * dot(to, to));
		colour += white * flash * lit * (0.035 + 0.16 * shine * thick + crest * 0.55 * max(dot(up, a), 0.0) + 0.25 * foam);
	}

	// mist hides the end, and rain makes more of it
	colour = mix(colour, air(look), smoothstep(mix(0.962, 0.900, storm), 0.994, 1.0 + look.y));
	// against bands in the dark, the same as in the sky
	float noise = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	ALBEDO = max(colour + (noise - 0.5) / 700.0, vec3(0.0));
}
