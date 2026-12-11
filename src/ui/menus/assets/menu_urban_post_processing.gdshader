shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_nearest;

group_uniforms Grading;
uniform bool grading_enabled = true;
uniform float saturation : hint_range(0.0, 1.5) = 0.87;
uniform float contrast : hint_range(0.5, 1.5) = 1.07;
uniform float color_temperature : hint_range(-1.0, 1.0) = -0.18;

group_uniforms Vignette;
uniform bool vignette_enabled = true;
uniform float vignette_intensity : hint_range(0.0, 0.5) = 0.13;
uniform float vignette_extent : hint_range(0.0, 0.9) = 0.42;

group_uniforms Grain;
uniform bool grain_enabled = true;
uniform float grain_intensity : hint_range(0.0, 0.06, 0.001) = 0.011;

group_uniforms Dithering;
uniform bool dithering_enabled = true;
uniform float dithering_intensity : hint_range(0.0, 0.03, 0.001) = 0.004;
group_uniforms;

float grain_noise(vec2 pixel) {
	vec3 hashed = fract(vec3(pixel.xyx) * 0.1031);
	hashed += dot(hashed, hashed.yzx + 33.33);
	return fract((hashed.x + hashed.y) * hashed.z);
}

void fragment() {
	vec3 color = texture(scene_color, SCREEN_UV).rgb;
	if (grading_enabled) {
		float luminance = dot(color, vec3(0.2126, 0.7152, 0.0722));
		color = mix(vec3(luminance), color, saturation);
		color = (color - 0.38) * contrast + 0.38;
		color += vec3(0.09, 0.025, -0.11) * color_temperature
				* (1.0 - smoothstep(0.17, 0.73, luminance));
	}
	if (vignette_enabled) {
		vec2 from_center = SCREEN_UV * 2.0 - 1.0;
		float edge = smoothstep(vignette_extent, 1.65, dot(from_center, from_center));
		color *= 1.0 - edge * vignette_intensity;
	}
	if (grain_enabled) {
		vec2 cell = floor(FRAGCOORD.xy * 0.5);
		float time_step = floor(TIME * 6.0);
		float variation = fract(time_step * 0.618034);
		float grain = mix(grain_noise(cell), fract(variation + dot(cell, vec2(0.7548777, 0.5698403))), 0.24);
		color += (grain - 0.5) * grain_intensity;
	}
	if (dithering_enabled) {
		vec2 pixel = mod(floor(FRAGCOORD.xy), 2.0);
		float bayer = (2.0 * mod(pixel.x + pixel.y, 2.0) + pixel.y) / 4.0 - 0.375;
		color += bayer * dithering_intensity;
	}
	COLOR = vec4(clamp(color, 0.0, 1.0), 1.0);
}
