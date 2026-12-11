shader_type spatial;

uniform vec3 amber : source_color = vec3(0.88, 0.69, 0.49);
uniform vec3 warm_white : source_color = vec3(0.94, 0.82, 0.66);
uniform vec3 interior_highlight : source_color = vec3(0.99, 0.9, 0.77);
uniform float emission_strength = 0.58;
uniform float side_emission = 0.52;
uniform float variation = 0.12;
uniform float gradient_strength = 0.42;
uniform float interior_depth : hint_range(0.0, 0.3, 0.01) = 0.14;
uniform bool curtain_surface = false;
uniform vec3 fabric : source_color = vec3(0.303, 0.267, 0.197);

varying flat float pane_seed;
varying flat float is_side;
varying flat float curtain_height;
varying flat float light_on;
varying vec2 pane_position;
varying flat vec3 pane_right;
varying flat vec3 pane_up;
varying flat vec3 pane_forward;

void vertex() {
	curtain_height = INSTANCE_CUSTOM.b;
	light_on = INSTANCE_CUSTOM.a;
	// Both the glass and the curtain have unit geometry spanning the full opening.
	pane_position = VERTEX.xy + vec2(0.5);
	pane_seed = INSTANCE_CUSTOM.r;
	is_side = INSTANCE_CUSTOM.g;
	pane_right = normalize(MODELVIEW_MATRIX[0].xyz);
	pane_up = normalize(MODELVIEW_MATRIX[1].xyz);
	pane_forward = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	if (curtain_surface && (curtain_height <= 0.0 || pane_position.y < 1.0 - curtain_height)) {
		discard;
	}
	float strength = mix(emission_strength, side_emission, is_side);
	float individual_strength = 1.0 + (pane_seed * 2.0 - 1.0) * variation;
	vec3 color = mix(amber, warm_white, pane_seed);
	if (curtain_surface) {
		// The existing height mask drives the cloth independently of the room behind it.
		ALBEDO = fabric;
		ROUGHNESS = 0.79;
		float diffusion = smoothstep(0.5, 1.0, curtain_height) * 0.19;
		EMISSION = color * (strength * individual_strength * light_on * diffusion);
	} else {
		// Project the view ray onto a recessed back wall in pane coordinates.
		vec2 slope = vec2(dot(VIEW, pane_right), dot(VIEW, pane_up))
				/ max(dot(VIEW, pane_forward), 0.35);
		vec2 room = pane_position - clamp(slope, vec2(-1.8), vec2(1.8)) * interior_depth;
		vec2 wall_dist = min(room, vec2(1.0) - room);
		float wall = smoothstep(-0.06, 0.18, min(wall_dist.x, wall_dist.y));
		vec2 from_lamp = (room - vec2(mix(0.29, 0.71, pane_seed), 0.63)) * vec2(1.0, 1.45);
		float pool = 1.0 - smoothstep(0.01, 0.62, dot(from_lamp, from_lamp));
		float level = mix(1.0 - gradient_strength, 1.0, wall * mix(0.25, 1.0, pool));
		vec2 glass_dist = min(pane_position, vec2(1.0) - pane_position);
		float glass_edge = smoothstep(0.0, 0.09, min(glass_dist.x, glass_dist.y));
		color = mix(color, interior_highlight, pool * wall * 0.36);
		ALBEDO = mix(vec3(0.055, 0.066, 0.071), color * 0.26, glass_edge * level);
		ROUGHNESS = 0.48;
		EMISSION = color * (strength * level * individual_strength * mix(0.53, 1.0, glass_edge));
	}
}
