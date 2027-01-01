// Schelstraete Bart - bart@schelstraete.org - https://github.com/bschelst/FrameDiskHaven
// The long waves. The ship and the fish need them too, to know where the water is.
// Needs a uniform named clock.
#include "storm.gdshaderinc"
// direction, length and height in metres. Not one is a neat part of an other, so it never repeats visible.
const int COUNT = 7;
const vec4 WAVES[COUNT] = {
	vec4(0.34, 0.94, 31.0, 0.36), vec4(0.67, 0.74, 21.7, 0.23), vec4(-0.12, 0.99, 15.1, 0.17),
	vec4(0.83, 0.56, 11.3, 0.105), vec4(-0.42, 0.91, 8.3, 0.075), vec4(0.50, 0.87, 5.9, 0.050),
	vec4(0.09, 1.00, 4.1, 0.030)
};

// must be the same as Waves.swell in waves.gd
float swell() {
	return 1.0 + 1.05 * storm;
}

// long waves go faster than short ones, this is what makes it look like water
float turn_of(vec4 wave, vec2 at) {
	float k = TAU / wave.z;
	return k * dot(wave.xy, at) - sqrt(9.81 * k) * clock;
}

// waves that are too small for this distance only flicker
float seen(vec4 wave, float far) {
	return 1.0 - smoothstep(wave.z * 6.0, wave.z * 24.0, far);
}

// how high the water is here, close enough for things that stick out of it
float sea_height(vec2 at) {
	float far = length(at);
	float sum = 0.0;
	for (int n = 0; n < COUNT; n++) {
		sum += cos(turn_of(WAVES[n], at)) * WAVES[n].w * seen(WAVES[n], far);
	}
	return sum * swell();
}
