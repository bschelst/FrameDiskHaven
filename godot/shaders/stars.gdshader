// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "clouds.gdshaderinc"

void vertex() {
	float own = float(INSTANCE_ID);
	COLOR.rgb *= 0.78 + 0.22 * sin(clock * (0.5 + fract(own * 0.618) * 1.1) + own * 2.4);
	vec3 way = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	COLOR.rgb *= (1.0 - clouds(way)) * smoothstep(0.0, 0.08, way.y);
	// nothing under the water line
	VERTEX *= step(0.0, way.y);
	// far behind the ship and the boats
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z = 0.0000015 * POSITION.w;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
