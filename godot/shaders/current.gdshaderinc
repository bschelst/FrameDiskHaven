// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
// The water that goes to and fro on the bottom, and the colours of what grows in it.
const vec2 CURRENT = vec2(0.86, 0.51);

// between about -0.7 and 1.2: more one way than the other. late is how many seconds behind this part is
float pull(vec2 at, float late) {
	float t = clock - late - dot(at, CURRENT) * 0.30;
	float slow = sin(t * 0.37 + at.x * 0.05) * 0.25;
	return 0.25 + slow + sin(t * 0.95) * 0.48 + sin(t * 1.57 + at.y * 0.21) * 0.20;
}

vec3 leaf_tint(float warm, float pale) {
	return mix(vec3(0.82, 1.08, 0.85), vec3(1.22, 0.96, 0.72), warm) * (0.80 + 0.45 * pale);
}
