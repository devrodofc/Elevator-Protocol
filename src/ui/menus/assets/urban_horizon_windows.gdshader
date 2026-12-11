shader_type spatial;

uniform sampler2D facade_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D window_mask : filter_nearest, repeat_disable;
uniform vec3 amber : source_color = vec3(0.88, 0.69, 0.49);
uniform vec3 warm_white : source_color = vec3(0.94, 0.82, 0.66);
uniform vec3 interior_highlight : source_color = vec3(0.99, 0.9, 0.77);
uniform vec3 dark_glass : source_color = vec3(0.31, 0.38, 0.39);
uniform float emission_strength = 0.45;
uniform float side_emission = 0.52;
uniform float variation = 0.12;
uniform float gradient_strength = 0.42;

varying flat vec4 changed_windows;
varying flat float front_face;
varying flat float building_seed;

void vertex() {
	changed_windows = INSTANCE_CUSTOM;
	front_face = NORMAL.z > 0.9 ? 1.0 : 0.0;
	building_seed = fract(dot(MODEL_MATRIX[3].xz, vec2(0.173, 0.397)));
}

void fragment() {
	ALBEDO = texture(facade_atlas, UV).rgb;
	ROUGHNESS = 0.93;
	if (front_face > 0.5) {
		// R: pane index; G: baked state; B: mullion; A: interior light gradient.
		vec4 pane = texture(window_mask, UV);
		int index = int(round(pane.r * 255.0)) - 1;
		if (index >= 0) {
			int bits = int(round(changed_windows[index / 8] * 255.0));
			bool changed = (bits & (1 << (index % 8))) != 0;
			bool lit = (pane.g > 0.5) != changed;
			if (lit) {
				float seed = fract(building_seed + float(index) * 0.618034);
				vec3 color = mix(amber, warm_white, seed);
				float interior = smoothstep(0.10, 0.91, pane.a);
				color = mix(color, interior_highlight, interior * 0.36);
				float level = mix(1.0 - gradient_strength, 1.0, interior);
				float individual_strength = 1.0 + (seed * 2.0 - 1.0) * variation;
				ALBEDO = mix(color * (0.26 * level), dark_glass * 0.73, pane.b);
				float strength = changed_windows.a > 0.49 ? emission_strength : side_emission;
				EMISSION = color * (strength * level * individual_strength * (1.0 - pane.b));
			} else if (changed) {
				ALBEDO = dark_glass * mix(1.0, 0.73, pane.b);
			}
		}
	}
}
