shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color = vec4(0.909804, 0.772549, 0.278431, 1.0);
uniform float shift : hint_range(0.0, 8.0, 0.1) = 4.0;
uniform float shimmer : hint_range(0.0, 0.06, 0.001) = 0.024;
instance uniform float selection = 0.0;
instance uniform float depression = 0.0;

void vertex() {
	// Move só o desenho, mantendo a área clicável no lugar.
	VERTEX.x += shift * selection - 1.5 * depression;
}

void fragment() {
	// A tinta clara recebe o destaque, enquanto o contorno escuro mantém seu contraste.
	float ink = smoothstep(0.20, 0.65, max(COLOR.r, max(COLOR.g, COLOR.b)));
	float flicker = 1.0 + shimmer * sin(TIME * 3.2 + FRAGCOORD.y * 0.32);
	COLOR.rgb = mix(COLOR.rgb, accent.rgb * flicker, selection * ink);
	COLOR.rgb *= 1.0 - 0.14 * depression * ink;
}
