shader_type sky;

uniform sampler2D cloud_noise : repeat_enable, filter_linear;
uniform vec3 zenith_color : source_color = vec3(0.37, 0.44, 0.52);
uniform vec3 horizon_color : source_color = vec3(0.72, 0.73, 0.73);
uniform vec3 cloud_color : source_color = vec3(0.32, 0.36, 0.42);
uniform float cloud_intensity : hint_range(0.0, 1.0) = 0.82;
uniform float cloud_speed : hint_range(0.0, 0.01, 0.0001) = 0.0008;

uniform float cloud_time = 0.0;

void sky() {
	float elevation = max(EYEDIR.y, 0.0);
	vec3 atmosphere = mix(horizon_color, zenith_color, smoothstep(0.0, 0.64, elevation));

	// Reflections use the sky gradient. The moving layers are only visible in the background.
	if (!AT_CUBEMAP_PASS && EYEDIR.y > 0.0 && cloud_intensity > 0.0) {
		// Project two layers onto horizontal planes. At grazing angles, haze covers the layers.
		vec2 plane = EYEDIR.xz / (elevation + 0.22);
		vec2 wind = vec2(1.0, 0.23) * (cloud_time * cloud_speed);
		float high_layer = texture(cloud_noise, plane * 0.46 - wind * 0.56).r;
		float low_layer = texture(cloud_noise, plane * 0.22 + vec2(0.34, 0.51) - wind).r;
		float high_cover = smoothstep(0.34, 0.63, high_layer);
		float low_cover = smoothstep(0.35, 0.69, low_layer);
		float haze = smoothstep(0.0, 0.13, elevation) * cloud_intensity;
		vec3 high_clouds = mix(atmosphere, mix(cloud_color, horizon_color, 0.36), high_cover * haze);
		vec3 low_clouds = mix(cloud_color, atmosphere, (1.0 - low_layer) * 0.48);
		atmosphere = mix(high_clouds, low_clouds, low_cover * haze);
	}

	COLOR = atmosphere;
}
