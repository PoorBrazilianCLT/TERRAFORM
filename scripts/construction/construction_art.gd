## Desenho provisório (formas vetoriais isométricas, sem assets) das construções e dos pontos de recurso.
## Só apresentação: não contém regras. Cores e tamanhos são PROVISIONAL (sem arte final).
## Cada tipo tem um volume comum (caixa do módulo) e um conjunto de formas próprias no topo ou em cima dele.
class_name ConstructionArt
extends RefCounted

const COLOR_BIOMASS := Color(0.35, 0.92, 0.40)
const COLOR_ENERGY := Color(0.98, 0.86, 0.28)
const COLOR_ORE := Color(0.38, 0.72, 1.00)
const COLOR_ORB_EMPTY := Color(0.88, 0.90, 0.92)
const COLOR_TOWER := Color(0.92, 0.27, 0.27)
const COLOR_AUXILIARY := Color(0.74, 0.55, 0.92)
const COLOR_METAL := Color(0.52, 0.60, 0.66)
const COLOR_METAL_DARK := Color(0.30, 0.36, 0.42)
const COLOR_LASER := Color(0.40, 0.85, 1.00)
const COLOR_FLAME := Color(1.00, 0.55, 0.15)
const COLOR_STEEL := Color(0.80, 0.83, 0.87)


## Categoria visual de um tipo de construção (ver GDD: torres, auxiliares, produção).
static func category_for_type(type_id: String) -> String:
	match type_id:
		"machine_gun", "laser", "flamethrower", "missile_launcher":
			return "tower"
		"research_center", "matter_converter", "space_elevator", "recovery_station":
			return "auxiliary"
		"biomass_producer":
			return "producer"
		"generator":
			return "generator"
		"ore_extractor":
			return "extractor"
	return "unknown"


## Cor do globo de um ponto de biomassa conforme a instalação escolhida (vazio = branco).
static func orb_color(installed_type: String) -> Color:
	match installed_type:
		"biomass_producer":
			return COLOR_BIOMASS
		"generator":
			return COLOR_ENERGY
	return COLOR_ORB_EMPTY


## Globo arredondado com brilho (ponto de biomassa/energia).
static func draw_orb(canvas: CanvasItem, center: Vector2, radius: float, color: Color) -> void:
	canvas.draw_circle(center, radius, color.darkened(0.35))
	canvas.draw_circle(center, radius * 0.82, color)
	canvas.draw_circle(center + Vector2(-radius * 0.3, -radius * 0.3), radius * 0.28, Color(1, 1, 1, 0.55))


## Cristal azul (ponto de minério e detalhe do extrator).
static func draw_crystal(canvas: CanvasItem, center: Vector2, size: float, color: Color) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0, -size),
		center + Vector2(size * 0.6, -size * 0.1),
		center + Vector2(0, size),
		center + Vector2(-size * 0.6, -size * 0.1),
	])
	canvas.draw_colored_polygon(pts, color)
	canvas.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0, 0, 0, 0.6), 1.0)


## Ícone pequeno na base de uma construção, por categoria.
static func draw_category_icon(canvas: CanvasItem, center: Vector2, category: String, size: float) -> void:
	canvas.draw_circle(center, size * 1.25, Color(0, 0, 0, 0.55))
	match category:
		"tower":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -size), center + Vector2(size, size * 0.8), center + Vector2(-size, size * 0.8)
			]), COLOR_TOWER)
		"auxiliary":
			canvas.draw_circle(center, size * 0.9, COLOR_AUXILIARY)
			canvas.draw_arc(center, size * 1.1, 0.0, TAU, 16, Color.WHITE, 1.0)
		"producer":
			canvas.draw_circle(center, size, COLOR_BIOMASS)
			canvas.draw_line(center + Vector2(0, size * 0.6), center + Vector2(0, -size * 0.6), Color(0.1, 0.3, 0.1), 1.5)
		"generator":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(size * 0.2, -size), center + Vector2(-size * 0.6, size * 0.1),
				center + Vector2(0, size * 0.1), center + Vector2(-size * 0.2, size),
				center + Vector2(size * 0.6, -size * 0.1), center + Vector2(0, -size * 0.1),
			]), COLOR_ENERGY)
		"extractor":
			draw_crystal(canvas, center, size, COLOR_ORE)


# --- Construções em volume isométrico ---------------------------------------------------

## Desenha a construção de um tipo ocupando a área de células, com a caixa do módulo e as formas do tipo.
static func draw_building(canvas: CanvasItem, area: Rect2i, tile: Vector2, type_id: String, alpha := 1.0) -> void:
	var category := category_for_type(type_id)
	var x0 := area.position.x + 0.55
	var y0 := area.position.y + 0.55
	var x1 := area.end.x - 1.55
	var y1 := area.end.y - 1.55
	var cx := (x0 + x1) * 0.5
	var cy := (y0 + y1) * 0.5
	var accent := accent_color(category)
	# Plataforma escura com borda luminosa na cor da categoria.
	_iso_box(canvas, tile, x0 - 0.15, y0 - 0.15, x1 + 0.15, y1 + 0.15, tile.y * 0.2, Color(0.16, 0.20, 0.25), Color(0.09, 0.11, 0.14), alpha)
	_accent(canvas, tile, x0 - 0.15, y0 - 0.15, x1 + 0.15, y1 + 0.15, tile.y * 0.2, category, alpha)
	if category == "tower":
		_iso_box(canvas, tile, cx - 0.65, cy - 0.65, cx + 0.65, cy + 0.65, tile.y, COLOR_METAL, COLOR_METAL_DARK, alpha)
		_windows(canvas, tile, cx - 0.65, cx + 0.65, cy + 0.65, tile.y, accent, alpha)
		_tower_head(canvas, tile, cx, cy, tile.y, type_id, alpha)
	else:
		var h := tile.y * 1.15
		_iso_box(canvas, tile, x0 + 0.2, y0 + 0.2, x1 - 0.2, y1 - 0.2, h, COLOR_METAL, COLOR_METAL_DARK, alpha)
		_windows(canvas, tile, x0 + 0.2, x1 - 0.2, y1 - 0.2, h, accent, alpha)
		_top_detail(canvas, tile, cx, cy, h, type_id, alpha)


## Três janelas acesas na face da frente.
static func _windows(canvas: CanvasItem, tile: Vector2, x0: float, x1: float, y: float, h: float, color: Color, alpha: float) -> void:
	var w := (x1 - x0) / 7.0
	for i in 3:
		var a := x0 + w * (1 + i * 2)
		canvas.draw_colored_polygon(PackedVector2Array([
			_p(tile, a, y, h * 0.35), _p(tile, a + w, y, h * 0.35), _p(tile, a + w, y, h * 0.72), _p(tile, a, y, h * 0.72)]),
			Color(color.lightened(0.35), alpha))


## Cúpula luminosa (produtor e gerador).
static func _dome(canvas: CanvasItem, center: Vector2, radius: float, color: Color, alpha: float) -> void:
	canvas.draw_circle(center + Vector2(0, -radius * 0.3), radius * 1.55, Color(color, 0.14 * alpha))
	var points := PackedVector2Array()
	for i in 17:
		points.append(center + Vector2.from_angle(PI + PI * i / 16.0) * radius)
	for i in 9:
		var a := PI * i / 8.0
		points.append(center + Vector2(cos(a) * radius, sin(a) * radius * 0.4))
	canvas.draw_colored_polygon(points.slice(0, points.size() - 1), Color(color.darkened(0.2), alpha))
	canvas.draw_circle(center + Vector2(0, -radius * 0.4), radius * 0.45, Color(color.lightened(0.45), 0.85 * alpha))
	for offset in [-0.55, 0.0, 0.55]:
		canvas.draw_line(center + Vector2(radius * offset, 0), center + Vector2(radius * offset * 0.35, -radius * 0.95), Color(0.1, 0.13, 0.16, 0.8 * alpha), 2.0)
	canvas.draw_arc(center, radius, PI, TAU, 24, Color(color.lightened(0.6), 0.9 * alpha), 1.5)


static func accent_color(category: String) -> Color:
	match category:
		"tower":
			return COLOR_TOWER
		"auxiliary":
			return COLOR_AUXILIARY
		"producer":
			return COLOR_BIOMASS
		"generator":
			return COLOR_ENERGY
	return COLOR_ORE


## Caixa isométrica: topo, face esquerda (y=y1) e face direita (x=x1). h em pixels.
static func _iso_box(canvas: CanvasItem, tile: Vector2, x0: float, y0: float, x1: float, y1: float, h: float, top: Color, side: Color, alpha: float) -> void:
	var top_c := Color(top.r, top.g, top.b, alpha)
	var left_c := Color(side.r, side.g, side.b, alpha)
	var right_c := Color(side.r * 0.8, side.g * 0.8, side.b * 0.8, alpha)
	var top_pts := PackedVector2Array([
		_p(tile, x0, y0, h), _p(tile, x1, y0, h), _p(tile, x1, y1, h), _p(tile, x0, y1, h)])
	var left_pts := PackedVector2Array([
		_p(tile, x0, y1, 0), _p(tile, x1, y1, 0), _p(tile, x1, y1, h), _p(tile, x0, y1, h)])
	var right_pts := PackedVector2Array([
		_p(tile, x1, y0, 0), _p(tile, x1, y1, 0), _p(tile, x1, y1, h), _p(tile, x1, y0, h)])
	canvas.draw_colored_polygon(left_pts, left_c)
	canvas.draw_colored_polygon(right_pts, right_c)
	canvas.draw_colored_polygon(top_pts, top_c)
	canvas.draw_polyline(_closed(top_pts), Color(0, 0, 0, 0.5 * alpha), 1.0)


## Ponto isométrico com altura (z em pixels): converte coordenadas de célula e sobe no eixo vertical.
static func _p(tile: Vector2, x: float, y: float, z: float) -> Vector2:
	return IsoProjection.grid_to_screen(Vector2(x, y), tile) + Vector2(0, -z)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


## Formas no topo da caixa, por tipo (provisórias).
static func _top_detail(canvas: CanvasItem, tile: Vector2, cx: float, cy: float, h: float, type_id: String, alpha: float) -> void:
	var top := _p(tile, cx, cy, h)
	var u := tile.y * 1.4  # unidade de desenho: escala com o tamanho do losango
	match type_id:
		"ore_extractor":
			# Módulo industrial com cluster de cristais azuis saindo do topo e uma chaminé.
			canvas.draw_rect(Rect2(top + Vector2(-u * 0.7, -u * 0.7), Vector2(u * 0.22, u * 0.8)), COLOR_METAL_DARK)
			canvas.draw_circle(top + Vector2(0, -u * 0.4), u * 0.9, Color(COLOR_ORE, 0.14 * alpha))
			draw_crystal(canvas, top + Vector2(-u * 0.25, -u * 0.25), u * 0.45, COLOR_ORE)
			draw_crystal(canvas, top + Vector2(u * 0.1, -u * 0.45), u * 0.55, Color(0.55, 0.85, 1.0, alpha))
			draw_crystal(canvas, top + Vector2(u * 0.35, -u * 0.05), u * 0.35, COLOR_ORE)
		"biomass_producer":
			# Estufa: cúpula verde com brotos.
			_dome(canvas, top, u * 0.7, COLOR_BIOMASS, alpha)
			for dx in [-u * 0.8, u * 0.8]:
				canvas.draw_line(top + Vector2(dx, u * 0.1), top + Vector2(dx, -u * 0.3), Color(0.22, 0.55, 0.22, alpha), 2.0)
				canvas.draw_circle(top + Vector2(dx, -u * 0.34), u * 0.14, Color(0.35, 0.85, 0.38, alpha))
		"generator":
			# Reator: cúpula dourada entre duas bobinas.
			for dx in [-u * 0.8, u * 0.8]:
				canvas.draw_line(top + Vector2(dx, u * 0.1), top + Vector2(dx, -u * 0.55), Color(0.55, 0.57, 0.63, alpha), 4.0)
				canvas.draw_circle(top + Vector2(dx, -u * 0.58), u * 0.1, Color(COLOR_ENERGY, alpha))
			_dome(canvas, top, u * 0.65, COLOR_ENERGY, alpha)
		"research_center":
			# Laboratório com cúpula, antena parabólica e frasco de análise.
			canvas.draw_arc(top + Vector2(-u * 0.25, 0), u * 0.35, PI, TAU, 16, COLOR_STEEL.darkened(0.1), 3.0)
			canvas.draw_line(top + Vector2(u * 0.45, 0), top + Vector2(u * 0.45, -u * 1.0), COLOR_STEEL, 2.0)
			canvas.draw_arc(top + Vector2(u * 0.45, -u * 1.0), u * 0.35, PI * 0.15, PI * 0.85, 12, COLOR_STEEL, 2.0)
			canvas.draw_circle(top + Vector2(u * 0.05, u * 0.12), u * 0.14, Color(0.5, 0.95, 0.8, alpha))
		"matter_converter":
			# Dois tanques cilíndricos ligados por tubulação.
			canvas.draw_line(top + Vector2(-u * 0.25, -u * 0.1), top + Vector2(u * 0.25, -u * 0.1), COLOR_STEEL, 3.0)
			canvas.draw_circle(top + Vector2(-u * 0.3, -u * 0.25), u * 0.3, Color(0.70, 0.74, 0.80, alpha))
			canvas.draw_circle(top + Vector2(u * 0.3, -u * 0.05), u * 0.26, Color(0.62, 0.66, 0.74, alpha))
			canvas.draw_circle(top + Vector2(-u * 0.3, -u * 0.25), u * 0.1, Color(0.9, 0.9, 0.95, alpha))
		"space_elevator":
			# Torre treliçada com feixe de energia subindo para a nave.
			var top_end: Vector2 = top + Vector2(0, -u * 1.8)
			var w := u * 0.34
			canvas.draw_line(top, top_end + Vector2(0, -u * 0.5), Color(0.3, 0.75, 1.0, 0.25 * alpha), 12.0)
			canvas.draw_line(top, top_end, Color(0.6, 0.95, 1.0, alpha), 3.0)
			canvas.draw_line(top + Vector2(-w, 0), top_end + Vector2(-w * 0.5, 0), COLOR_STEEL, 2.0)
			canvas.draw_line(top + Vector2(w, 0), top_end + Vector2(w * 0.5, 0), COLOR_STEEL, 2.0)
			for i in 4:
				var y := top.y - u * 1.5 * (float(i) / 4.0)
				canvas.draw_line(Vector2(top.x - w, y), Vector2(top.x + w, y - u * 0.15), COLOR_STEEL.darkened(0.15), 1.5)
			canvas.draw_circle(top_end, u * 0.12, Color(0.4, 0.9, 1.0, alpha))
		"recovery_station":
			# Módulo com anel de recuperação e campo energético translúcido.
			var c: Vector2 = top + Vector2(0, -u * 0.1)
			canvas.draw_circle(c, u * 0.55, Color(0.6, 1.0, 0.8, 0.18 * alpha))
			canvas.draw_arc(c, u * 0.42, 0.0, TAU, 28, Color(0.6, 1.0, 0.8, alpha), 2.5)
			canvas.draw_arc(c, u * 0.22, 0.0, TAU, 20, Color(0.6, 1.0, 0.8, 0.7 * alpha), 1.5)


## Cabeça de torre por tipo, com acento vermelho (identificação de torre).
static func _tower_head(canvas: CanvasItem, tile: Vector2, cx: float, cy: float, h: float, type_id: String, alpha: float) -> void:
	var top := _p(tile, cx, cy, h)
	var u := tile.y * 1.5
	var red := Color(COLOR_TOWER.r, COLOR_TOWER.g, COLOR_TOWER.b, alpha)
	var dark := Color(0.15, 0.15, 0.18, alpha)
	match type_id:
		"machine_gun":
			# Base giratória e canhão horizontal com dois tubos.
			canvas.draw_circle(top, u * 0.42, Color(0.25, 0.30, 0.36, alpha))
			canvas.draw_circle(top, u * 0.25, COLOR_METAL.lightened(0.1))
			canvas.draw_line(top, top + Vector2(u * 0.85, -u * 0.28), Color(0.85, 0.66, 0.16, alpha), 9.0)
			canvas.draw_line(top, top + Vector2(u * 0.75, -u * 0.25), dark, 5.0)
			canvas.draw_line(top + Vector2(0, -u * 0.14), top + Vector2(u * 0.8, -u * 0.42), dark, 3.0)
			canvas.draw_circle(top + Vector2(u * 0.75, -u * 0.25), u * 0.1, red)
		"laser":
			# Emissor elevado com lente azul e anel de energia.
			canvas.draw_line(top, top + Vector2(0, -u * 0.95), COLOR_STEEL, 3.0)
			canvas.draw_arc(top + Vector2(0, -u * 0.1), u * 0.35, 0.0, TAU, 20, Color(COLOR_LASER.r, COLOR_LASER.g, COLOR_LASER.b, 0.6 * alpha), 2.0)
			canvas.draw_circle(top + Vector2(0, -u * 0.95), u * 0.26, Color(COLOR_LASER.r, COLOR_LASER.g, COLOR_LASER.b, alpha))
			canvas.draw_circle(top + Vector2(0, -u * 0.95), u * 0.12, Color(0.9, 1.0, 1.0, alpha))
			canvas.draw_circle(top + Vector2(0, -u * 0.3), u * 0.12, red)
		"flamethrower":
			# Bocal frontal com ponta laranja e dois reservatórios laterais.
			canvas.draw_circle(top + Vector2(-u * 0.3, -u * 0.05), u * 0.22, Color(0.55, 0.58, 0.64, alpha))
			canvas.draw_circle(top + Vector2(u * 0.3, -u * 0.05), u * 0.22, Color(0.55, 0.58, 0.64, alpha))
			canvas.draw_line(top, top + Vector2(u * 0.7, -u * 0.25), dark, 5.0)
			canvas.draw_circle(top + Vector2(u * 0.7, -u * 0.25), u * 0.14, Color(COLOR_FLAME.r, COLOR_FLAME.g, COLOR_FLAME.b, alpha))
			canvas.draw_circle(top, u * 0.14, red)
		"missile_launcher":
			# Conjunto de três tubos de lançamento inclinados.
			for dx in [-u * 0.28, 0.0, u * 0.28]:
				var base: Vector2 = top + Vector2(dx, u * 0.05)
				var tip: Vector2 = base + Vector2(dx * 0.4, -u * 0.8)
				canvas.draw_line(base, tip, COLOR_STEEL, 5.0)
				canvas.draw_circle(tip, u * 0.08, dark)
			canvas.draw_circle(top, u * 0.14, red)


## Faixa de acento da categoria na aresta frontal da caixa.
static func _accent(canvas: CanvasItem, tile: Vector2, x0: float, y0: float, x1: float, y1: float, h: float, category: String, alpha: float) -> void:
	var color := Color.WHITE
	match category:
		"tower":
			color = COLOR_TOWER
		"auxiliary":
			color = COLOR_AUXILIARY
		"producer":
			color = COLOR_BIOMASS
		"generator":
			color = COLOR_ENERGY
		"extractor":
			color = COLOR_ORE
	color.a = alpha
	canvas.draw_line(_p(tile, x0, y1, h * 0.12), _p(tile, x1, y1, h * 0.12), color, 2.0)
