// Chão do planeta e caminho de terra, desenhados num único polígono. Só apresentação.
shader_type canvas_item;

uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec2 half_tile;
uniform vec2 mask_origin;
uniform vec2 mask_size;
uniform vec2 grid_size;
uniform vec4 grass_a : source_color;
uniform vec4 grass_b : source_color;
uniform vec4 dirt : source_color;
uniform vec4 glow : source_color;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	// Coordenada da grade: o centro da célula (i, j) vale exatamente (i, j).
	vec2 g = vec2(world.x / half_tile.x + world.y / half_tile.y, world.y / half_tile.y - world.x / half_tile.x) * 0.5;
	float big = texture(noise, g * 0.035).r;
	float mid = texture(noise, g * 0.13 + vec2(0.37)).r;
	float fine = texture(noise, g * 0.61).r;

	// Grama alienígena: manchas largas, tufos e grãos.
	vec3 color = mix(grass_b.rgb, grass_a.rgb, smoothstep(0.35, 0.65, big));
	color = mix(color, color * vec3(0.75, 1.05, 1.25), smoothstep(0.58, 0.75, mid));
	color *= 0.80 + 0.42 * fine;
	color += vec3(0.10, 0.45, 0.40) * smoothstep(0.78, 0.86, fine) * smoothstep(0.55, 0.7, mid);

	// Caminho: borda irregular, terra com pedrinhas e sulco central mais claro.
	vec2 wobble = (vec2(mid, fine) - 0.5) * 0.7;
	float path = texture(mask, (g + wobble - mask_origin + 0.5) / mask_size).r;
	float core = smoothstep(0.42, 0.62, path);
	float rim = smoothstep(0.18, 0.42, path) * (1.0 - core);
	vec3 soil = dirt.rgb * (0.72 + 0.55 * fine) * (0.85 + 0.3 * big);
	soil *= mix(1.0, 0.82, smoothstep(0.62, 0.72, texture(noise, g * 1.7).r));
	soil += glow.rgb * 0.10 * smoothstep(0.85, 1.0, path);
	color = mix(color, color * 0.42, rim);
	color = mix(color, soil, core);

	// Fora da área jogável o terreno escurece.
	vec2 outside = max(max(-0.5 - g, g - (grid_size - 0.5)), vec2(0.0));
	float away = max(outside.x, outside.y);
	color *= mix(1.0, 0.45, smoothstep(0.0, 6.0, away));

	// Divisões dos módulos (onde se constrói).
	if (away <= 0.0 && core < 0.5) {
		vec2 m = abs(fract((g + 0.5) / 4.0 + 0.5) - 0.5) * 4.0;
		float line = 1.0 - smoothstep(0.02, 0.07, min(m.x, m.y));
		color = mix(color, vec3(0.35, 0.95, 0.80), line * 0.16);
		vec2 c = abs(fract(g + 0.5 + 0.5) - 0.5);
		color *= 1.0 - (1.0 - smoothstep(0.0, 0.03, min(c.x, c.y))) * 0.12;
	}
	float edge = max(abs(g.x + 0.5 - clamp(g.x + 0.5, 0.0, grid_size.x)), abs(g.y + 0.5 - clamp(g.y + 0.5, 0.0, grid_size.y)));
	if (edge > 0.0 && edge < 0.12 && core < 0.5) {
		color = mix(color, vec3(0.3, 0.9, 0.85), 0.35);
	}
	COLOR = vec4(color, 1.0);
}
