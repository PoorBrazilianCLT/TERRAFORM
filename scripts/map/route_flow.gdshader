// Setas de luz correndo pelo caminho, no sentido das criaturas.
shader_type canvas_item;

uniform vec4 glow : source_color;

void fragment() {
	float across = abs(UV.y - 0.5) * 2.0;
	float chevron = fract(UV.x * 0.55 + across * 0.22 - TIME * 0.55);
	float mark = smoothstep(0.55, 0.75, chevron) * (1.0 - smoothstep(0.80, 0.86, chevron)) * (1.0 - smoothstep(0.55, 0.9, across));
	float line = 1.0 - smoothstep(0.0, 0.14, across);
	float halo = (1.0 - across) * 0.45;
	float core = 1.0 - smoothstep(0.0, 0.06, across);
	float lit = max(mark, core);
	COLOR = vec4(mix(glow.rgb, vec3(1.0, 0.9, 0.65), lit), clamp(halo + line * 0.5 + core * 0.5 + mark * 0.7, 0.0, 1.0));
}
