// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
// The ship is behind the folders and in front of the sea, but still needs good depth for all its ropes.
vec4 far_place(vec4 place) {
	float near = clamp((100.0 - place.w) / 90.0, 0.0, 1.0);
	place.z = mix(0.00006, 0.00036, near) * place.w;
	return place;
}
