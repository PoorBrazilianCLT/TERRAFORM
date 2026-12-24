// Balanço da vegetação. Só mexe no que for desenhado com alfa abaixo de 1 (as plantas).
shader_type canvas_item;

varying float plant;

void vertex() {
	plant = step(COLOR.a, 0.999);
	VERTEX.x += plant * (1.0 - UV.y) * sin(TIME * 1.4 + VERTEX.x * 0.021 + VERTEX.y * 0.013) * 5.0;
}

void fragment() {
	if (plant > 0.5) {
		COLOR.a = min(COLOR.a * 1.01, 1.0);
	}
}
