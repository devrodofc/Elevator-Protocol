shader_type canvas_item;
// Pós-processamento do prólogo entre a rua e o saguão. Com street = 1 é o da tela inicial
// (menu_urban_post_processing.gdshader); com street = 0, o do jogo (room_post.gdshader), que assume
// com o material dele no fim da entrada. Valores do menu copiados de menu_urban_blockout.tscn.

uniform float street : hint_range(0.0, 1.0) = 1.0;
uniform float room_vignette = 0.32;
uniform float room_grain = 0.025;

const float SATURATION = 0.96;
const float CONTRAST = 1.13;
const float COLOR_TEMPERATURE = -0.13;
const float MENU_VIGNETTE = 0.16;
const float MENU_VIGNETTE_EXTENT = 0.40;
const float MENU_GRAIN = 0.017;
const float MENU_DITHERING = 0.006;

float menu_noise(vec2 pixel) {
	vec3 hashed = fract(vec3(pixel.xyx) * 0.1031);
	hashed += dot(hashed, hashed.yzx + 33.33);
	return fract((hashed.x + hashed.y) * hashed.z);
}

float room_noise(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 color = texture(TEXTURE, UV).rgb;
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));

	vec3 graded = mix(vec3(luma), color, SATURATION);
	graded += (graded - 0.38) * ((CONTRAST - 1.0) * smoothstep(0.0, 0.27, luma));
	graded += vec3(0.09, 0.025, -0.11) * COLOR_TEMPERATURE * (1.0 - smoothstep(0.17, 0.73, luma));
	float brightest = max(color.r, max(color.g, color.b));
	float highlight = smoothstep(0.53, 0.89, brightest);
	color = mix(color, graded, street * (1.0 - highlight * 0.85));

	vec2 from_center = UV * 2.0 - 1.0;
	float edge = smoothstep(MENU_VIGNETTE_EXTENT, 1.28, dot(from_center, from_center));
	color *= 1.0 - edge * MENU_VIGNETTE * street;
	float d = length((UV - 0.5) * vec2(1.0, 0.78));
	color *= 1.0 - smoothstep(0.35, 0.95, d) * room_vignette * (1.0 - street);

	vec2 retro_pixel = floor(UV * vec2(640.0, 360.0));
	float weight = smoothstep(0.06, 0.24, luma) * (1.0 - smoothstep(0.49, 0.86, luma));
	vec2 cell = mod(retro_pixel, 2.0);
	float bayer = mod(2.0 * cell.x + 3.0 * cell.y, 4.0) / 4.0 - 0.375;
	color += ((menu_noise(retro_pixel) - 0.5) * MENU_GRAIN + bayer * MENU_DITHERING)
			* weight * street;
	float n = room_noise(floor(UV / TEXTURE_PIXEL_SIZE) + floor(TIME * 24.0)) - 0.5;
	color += n * room_grain * (1.0 - street);

	COLOR = vec4(clamp(color, 0.0, 1.0), 1.0);
}
