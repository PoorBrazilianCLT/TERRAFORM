## Desenho das construções (imagens de art/sprites com efeitos animados) e dos pontos de recurso.
## Só apresentação: não contém regras. Cores e tamanhos são PROVISIONAL (sem arte final).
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


# --- Construções -----------------------------------------------------------------------

const BUILDING_SCALE := 1.12
const TOWER_TYPES: PackedStringArray = ["machine_gun", "laser", "flamethrower", "missile_launcher"]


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


## Altura do ponto sobre o chão, em pixels do mundo, para uma altura do modelo 3D.
static func height_px(units: float) -> float:
	return units * 39.2 * BUILDING_SCALE


## Posição na grade do centro da área.
static func center_of(area: Rect2i) -> Vector2:
	return Vector2(area.position) + Vector2(area.size - Vector2i.ONE) * 0.5


## Direções em que a torre é desenhada.
const TURRET_DIRECTIONS := 16


## Direção da torre (0..15) para olhar de um ponto a outro, em coordenadas de grade.
static func turret_direction(from: Vector2, to: Vector2) -> int:
	return posmod(roundi((to - from).angle() / (TAU / TURRET_DIRECTIONS)), TURRET_DIRECTIONS)


## Desenha a construção. time anima os efeitos; direction e recoil valem para torres.
static func draw_building(canvas: CanvasItem, area: Rect2i, tile: Vector2, type_id: String, alpha := 1.0,
		time := 0.0, direction := 2, recoil := 0.0) -> void:
	var ground := IsoProjection.grid_to_screen(center_of(area), tile)
	var accent := accent_color(category_for_type(type_id))
	var tint := Color(1, 1, 1, alpha)
	var active := alpha >= 1.0
	SpriteBook.glow(canvas, ground + Vector2(8, 6), Vector2(130, 66), Color(0, 0, 0, 0.45 * alpha))
	if active:
		SpriteBook.glow(canvas, ground, Vector2(150, 78), Color(accent, 0.13 + 0.05 * sin(time * 2.0 + ground.x)))
	SpriteBook.draw(canvas, "building_" + type_id, ground, BUILDING_SCALE, tint)
	if TOWER_TYPES.has(type_id):
		var back := Vector2.ZERO
		if recoil > 0.0:
			back = -IsoProjection.grid_to_screen(Vector2.from_angle(direction * TAU / TURRET_DIRECTIONS), tile).normalized() * 7.0 * recoil
		SpriteBook.draw(canvas, "turret_%s_%d" % [type_id, direction], ground + back, BUILDING_SCALE, tint)
	elif active:
		_effects(canvas, ground, type_id, time)


## Efeitos animados das instalações em funcionamento.
static func _effects(canvas: CanvasItem, ground: Vector2, type_id: String, time: float) -> void:
	var phase := time + ground.x * 0.013
	var pulse := 0.5 + 0.5 * sin(phase * 3.0)
	match type_id:
		"ore_extractor":
			var top := ground + Vector2(0, -height_px(1.9))
			SpriteBook.glow(canvas, top, Vector2(52, 52), Color(COLOR_ORE, 0.22 + 0.18 * pulse))
			_rising(canvas, ground + Vector2(0, -height_px(1.2)), Color(0.6, 0.9, 1.0), phase, 34.0, 70.0)
		"biomass_producer":
			SpriteBook.glow(canvas, ground + Vector2(0, -height_px(1.0)), Vector2(70, 60), Color(COLOR_BIOMASS, 0.15 + 0.12 * pulse))
			_rising(canvas, ground + Vector2(0, -height_px(0.9)), Color(0.7, 1.0, 0.6), phase, 30.0, 55.0)
		"generator":
			var core := ground + Vector2(0, -height_px(1.8))
			SpriteBook.glow(canvas, core, Vector2(48, 48) * (0.9 + 0.25 * pulse), Color(COLOR_ENERGY, 0.55))
			# Faíscas que mudam de lugar várias vezes por segundo.
			var tick := int(time * 12.0)
			for i in 3:
				var angle := float((tick * 7919 + i * 131 + int(ground.x)) % 628) * 0.01
				var mid := core + Vector2.from_angle(angle) * 14.0 + Vector2(0, float((tick + i) % 5) - 2.0)
				canvas.draw_polyline(PackedVector2Array([core, mid, core + Vector2.from_angle(angle + 0.35) * 30.0]), Color(1.0, 0.98, 0.75, 0.85), 1.5)
		"space_elevator":
			var base := ground + Vector2(0, -height_px(0.7))
			var sky := ground + Vector2(0, -height_px(7.0))
			canvas.draw_polyline_colors(PackedVector2Array([base, sky]), PackedColorArray([Color(0.5, 0.95, 1.0, 0.55), Color(0.5, 0.95, 1.0, 0.0)]), 7.0)
			for i in 3:
				var t := fposmod(time * 0.45 + i / 3.0, 1.0)
				var at := base.lerp(sky, t)
				canvas.draw_set_transform(at, 0.0, Vector2(1.0, 0.5))
				canvas.draw_arc(Vector2.ZERO, lerpf(22.0, 8.0, t), 0.0, TAU, 24, Color(0.7, 1.0, 1.0, 1.0 - t), 3.0)
				canvas.draw_set_transform(Vector2.ZERO)
		"recovery_station":
			var core := ground + Vector2(0, -height_px(1.5))
			SpriteBook.glow(canvas, core, Vector2(44, 44), Color(0.5, 1.0, 0.8, 0.25 + 0.2 * pulse))
			for i in 4:
				var a := time * 2.4 + i * PI * 0.5
				SpriteBook.glow(canvas, core + Vector2(cos(a) * 34.0, sin(a) * 26.0), Vector2(7, 7), Color(0.8, 1.0, 0.9, 0.9))
		"research_center":
			SpriteBook.glow(canvas, ground + Vector2(-14, -height_px(1.3)), Vector2(46, 40), Color(COLOR_AUXILIARY, 0.15 + 0.2 * pulse))
			if fposmod(time, 1.6) < 0.25:
				SpriteBook.glow(canvas, ground + Vector2(34, -height_px(2.2)), Vector2(14, 14), Color(0.9, 0.7, 1.0, 0.95))
		"matter_converter":
			SpriteBook.glow(canvas, ground + Vector2(0, -height_px(1.75)), Vector2(34, 34) * (0.85 + 0.3 * pulse), Color(0.85, 0.65, 1.0, 0.6))


## Pontinhos de luz subindo.
static func _rising(canvas: CanvasItem, from: Vector2, color: Color, phase: float, spread: float, height: float) -> void:
	for i in 5:
		var t := fposmod(phase * 0.5 + i * 0.2, 1.0)
		var x := sin(i * 12.9) * spread
		SpriteBook.glow(canvas, from + Vector2(x + sin(t * 6.0 + i) * 4.0, -height * t), Vector2(4.5, 4.5), Color(color, 1.0 - t))
