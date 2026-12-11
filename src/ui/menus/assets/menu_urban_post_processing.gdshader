shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_nearest;

group_uniforms Grading;
uniform bool grading_enabled = true;
uniform float grading_intensity : hint_range(0.0, 1.5, 0.01) = 1.0;
uniform float saturation : hint_range(0.0, 1.5) = 0.96;
uniform float contrast : hint_range(0.5, 1.5) = 1.13;
uniform float color_temperature : hint_range(-1.0, 1.0) = -0.13;

group_uniforms Vignette;
uniform bool vignette_enabled = true;
uniform float vignette_intensity : hint_range(0.0, 0.5) = 0.16;
uniform float vignette_extent : hint_range(0.0, 0.9) = 0.40;

group_uniforms Grain;
uniform bool grain_enabled = true;
uniform float grain_intensity : hint_range(0.0, 0.08, 0.001) = 0.017;

group_uniforms Dithering;
uniform bool dithering_enabled = true;
uniform float dithering_intensity : hint_range(0.0, 0.04, 0.001) = 0.006;
group_uniforms;

float grain_noise(vec2 pixel) {
	vec3 hashed = fract(vec3(pixel.xyx) * 0.1031);
	hashed += dot(hashed, hashed.yzx + 33.33);
	return fract((hashed.x + hashed.y) * hashed.z);
}

void fragment() {
	vec3 color = texture(scene_color, SCREEN_UV).rgb;
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	if (grading_enabled) {
		vec3 graded = mix(vec3(luma), color, saturation);
		// Keep the contrast in the midtones and ease it off near black.
		float contrast_weight = smoothstep(0.0, 0.27, luma);
		graded += (graded - 0.38) * ((contrast - 1.0) * contrast_weight);
		graded += vec3(0.09, 0.025, -0.11) * color_temperature
				* (1.0 - smoothstep(0.17, 0.73, luma));
		// Keep the warm windows close to their original color in the highlights.
		float brightest = max(color.r, max(color.g, color.b));
		float highlight = smoothstep(0.53, 0.89, brightest);
		color = mix(color, graded, grading_intensity * (1.0 - highlight * 0.85));
	}
	if (vignette_enabled) {
		vec2 from_center = SCREEN_UV * 2.0 - 1.0;
		float edge = smoothstep(vignette_extent, 1.28, dot(from_center, from_center));
		float facade_weight = mix(1.0, 0.68, smoothstep(0.52, 0.90, SCREEN_UV.x));
		color *= 1.0 - edge * vignette_intensity * facade_weight;
	}
	// Reference grid keeps the pattern readable at both 720p and 1080p.
	vec2 retro_pixel = floor(SCREEN_UV * (SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE) * 360.0);
	// Static grain is strongest on midtones; keep deep shadows and lit glass cleaner.
	float texture_weight = smoothstep(0.06, 0.24, luma) * (1.0 - smoothstep(0.49, 0.86, luma));
	if (grain_enabled) {
		color += (grain_noise(retro_pixel) - 0.5) * grain_intensity * texture_weight;
	}
	if (dithering_enabled) {
		vec2 pixel = mod(retro_pixel, 2.0);
		// Bayer 2x2: [0, 2; 3, 1], centered around zero.
		float bayer = mod(2.0 * pixel.x + 3.0 * pixel.y, 4.0) / 4.0 - 0.375;
		color += bayer * dithering_intensity * texture_weight;
	}
	COLOR = vec4(clamp(color, 0.0, 1.0), 1.0);
}
