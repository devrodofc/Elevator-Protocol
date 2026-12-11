shader_type spatial;

uniform vec3 amber : source_color = vec3(1.0, 0.831, 0.467);
uniform vec3 warm_white : source_color = vec3(1.0, 0.894, 0.639);
uniform vec3 interior_highlight : source_color = vec3(1.0, 0.945, 0.808);
uniform float emission_strength = 0.76;
uniform float side_emission = 0.69;
uniform float variation = 0.12;
uniform float gradient_strength = 0.23;
uniform bool curtain_surface = false;
uniform vec3 fabric : source_color = vec3(0.303, 0.267, 0.197);

varying flat float pane_seed;
varying flat float is_side;
varying flat float curtain_height;
varying flat float light_on;
varying vec2 pane_position;

void vertex() {
	curtain_height = INSTANCE_CUSTOM.b;
	light_on = INSTANCE_CUSTOM.a;
	// Both the glass and the curtain have unit geometry spanning the full opening.
	pane_position = VERTEX.xy + vec2(0.5);
	pane_seed = INSTANCE_CUSTOM.r;
	is_side = INSTANCE_CUSTOM.g;
}

void fragment() {
	if (curtain_surface && (curtain_height <= 0.0 || pane_position.y < 1.0 - curtain_height)) {
		discard;
	}
	float center = 1.0 - smoothstep(0.0, 0.75,
			length((pane_position - vec2(0.53, 0.69)) * vec2(0.85, 1.15)));
	vec3 color = mix(amber, warm_white, mix(0.32, 0.9, pane_seed));
	color = mix(color, interior_highlight, center * 0.55);
	float level = mix(1.0 - gradient_strength, 1.0, center);
	float individual_strength = 1.0 + (pane_seed * 2.0 - 1.0) * variation;
	ALBEDO = color * 0.38 * level;
	ROUGHNESS = 0.48;
	float strength = mix(emission_strength, side_emission, is_side);
	EMISSION = color * (strength * level * individual_strength);
	if (curtain_surface) {
		ALBEDO = fabric;
		ROUGHNESS = 0.79;
		// Keep the original half curtain subdued. A closed curtain diffuses the light.
		float diffusion = smoothstep(0.5, 1.0, curtain_height) * 0.19;
		EMISSION *= light_on * diffusion;
	}
}
