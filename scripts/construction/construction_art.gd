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
## Insígnias das construções que coletam recursos (GDD 9-A).
const COLOR_COLLECT := Color(1.00, 0.76, 0.20)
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
	return COLOR_COLLECT


## Altura do ponto sobre o chão, em pixels do mundo, para uma altura do modelo 3D.
static func height_px(units: float) -> float:
	return units * 39.2 * BUILDING_SCALE


## Posição na grade do centro da área.
static func center_of(area: Rect2i) -> Vector2:
	return Vector2(area.position) + Vector2(area.size - Vector2i.ONE) * 0.5


## Direções em que a torre é desenhada.
const TURRET_DIRECTIONS := 32


## Imagem da torre (0..31) para um ângulo na grade.
static func turret_frame(angle: float) -> int:
	return posmod(roundi(angle / (TAU / TURRET_DIRECTIONS)), TURRET_DIRECTIONS)


## Construções que já têm uma aparência por nível.
const LEVELED_TYPES: PackedStringArray = ["ore_extractor", "biomass_producer", "generator",
	"machine_gun", "laser", "flamethrower", "missile_launcher",
	"research_center", "matter_converter", "space_elevator", "recovery_station"]


static func building_sprite(type_id: String, level := 1) -> String:
	if LEVELED_TYPES.has(type_id):
		return "building_%s_n%d" % [type_id, clampi(level, 1, 4)]
	return "building_" + type_id


static func turret_sprite(type_id: String, direction: int, level := 1) -> String:
	if LEVELED_TYPES.has(type_id):
		return "turret_%s_n%d_%d" % [type_id, clampi(level, 1, 4), direction]
	return "turret_%s_%d" % [type_id, direction]


## Pontas dos canos do N1 ao N4, em unidades do modelo: (alcance, lado, altura). Vêm do make_art.py.
const MUZZLES := {
	"machine_gun": [
		[Vector3(1.47, 0.0, 1.22)],
		[Vector3(1.42, -0.17, 1.32), Vector3(1.42, 0.17, 1.32)],
		[Vector3(1.62, -0.175, 1.58), Vector3(1.62, 0.175, 1.58), Vector3(1.62, -0.175, 1.24), Vector3(1.62, 0.175, 1.24)],
		[Vector3(1.58, -0.44, 1.46), Vector3(1.58, 0.44, 1.46)],
	],
	"flamethrower": [
		[Vector3(1.2, 0.0, 1.28)],
		[Vector3(1.42, -0.2, 1.51), Vector3(1.42, 0.2, 1.51)],
		[Vector3(1.42, -0.2, 1.59), Vector3(1.42, 0.2, 1.59)],
		[Vector3(1.52, -0.22, 1.59), Vector3(1.52, 0.22, 1.59)],
	],
	"missile_launcher": [
		[Vector3(0.7, 0.0, 1.44)],
		[Vector3(0.68, 0.0, 1.59)],
		[Vector3(0.71, -0.47, 1.6), Vector3(0.71, 0.47, 1.6)],
		[Vector3(0.7, -0.54, 1.61), Vector3(0.7, 0.54, 1.61)],
	],
	"laser": [
		[Vector3(0.78, 0.0, 1.3)],
		[Vector3(1.07, 0.0, 1.58)],
		[Vector3(1.14, 0.0, 1.66)],
		[Vector3(1.52, 0.0, 1.7)],
	],
}
## Um bloco da grade é um pouco menor que uma unidade do modelo desenhado.
const GRID_PER_UNIT := BUILDING_SCALE


static func muzzles(type_id: String, level := 1) -> Array:
	return MUZZLES[type_id][clampi(level, 1, 4) - 1]


## Desenha a construção. time anima os efeitos; direction e recoil valem para torres.
static func draw_building(canvas: CanvasItem, area: Rect2i, tile: Vector2, type_id: String, alpha := 1.0,
		time := 0.0, direction := 4, recoil := 0.0, level := 1) -> void:
	var ground := IsoProjection.grid_to_screen(center_of(area), tile)
	var accent := accent_color(category_for_type(type_id))
	var tint := Color(1, 1, 1, alpha)
	var active := alpha >= 1.0
	SpriteBook.glow(canvas, ground + Vector2(8, 6), Vector2(130, 66), Color(0, 0, 0, 0.45 * alpha))
	if active:
		SpriteBook.glow(canvas, ground, Vector2(150, 78), Color(accent, 0.13 + 0.05 * sin(time * 2.0 + ground.x)))
	SpriteBook.draw(canvas, building_sprite(type_id, level), ground, BUILDING_SCALE, tint)
	if TOWER_TYPES.has(type_id):
		var back := Vector2.ZERO
		if recoil > 0.0:
			back = -IsoProjection.grid_to_screen(Vector2.from_angle(direction * TAU / TURRET_DIRECTIONS), tile).normalized() * 7.0 * recoil
		SpriteBook.draw(canvas, turret_sprite(type_id, direction, level), ground + back, BUILDING_SCALE, tint)
	elif active:
		_effects(canvas, ground, type_id, time, level)


## Bocas das chaminés do gerador em cada nível, no espaço do modelo 3D.
const GENERATOR_SMOKE: Array = [
	[Vector3(0, 0.08, 1.9)],
	[Vector3(-0.56, 0.22, 1.86), Vector3(-0.12, 0.22, 1.86)],
	[Vector3(-0.6, 0.62, 1.94), Vector3(-0.12, 0.62, 1.94), Vector3(0.36, 0.62, 1.94)],
	[Vector3(-0.86, 0.1, 1.36), Vector3(0.12, 0.88, 1.36)],
]


## Ponto do modelo 3D (mesmas coordenadas do Blender) em pixels do mundo, a partir do chão.
static func model_px(p: Vector3) -> Vector2:
	return Vector2((p.x + p.y) * 35.84, (p.x - p.y) * 17.92 - height_px(p.z))


## Baforadas que sobem, crescem e somem.
static func _smoke(canvas: CanvasItem, from: Vector2, phase: float) -> void:
	for i in 4:
		var t := fposmod(phase * 0.35 + i * 0.25, 1.0)
		var at := from + Vector2(t * 14.0 + sin(t * 5.0 + i) * 2.0, -34.0 * t)
		canvas.draw_circle(at, 2.5 + 5.0 * t, Color(0.82, 0.84, 0.88, 0.4 * (1.0 - t)))


## Luzes das torres do elevador, N1 a N3.
const ELEVATOR_LAMPS: Array = [
	[],
	[Vector3(-0.66, 0.36, 2.75)],
	[Vector3(-0.2, 0.52, 3.22), Vector3(-0.86, -0.34, 2.5)],
]


## Efeitos animados das instalações em funcionamento.
static func _effects(canvas: CanvasItem, ground: Vector2, type_id: String, time: float, level := 1) -> void:
	var phase := time + ground.x * 0.013
	var pulse := 0.5 + 0.5 * sin(phase * 3.0)
	match type_id:
		"biomass_producer":
			var dome: Vector3 = [Vector3(0, 0, 0.8), Vector3(0, 0.08, 0.85), Vector3(0, 0.2, 0.85), Vector3(0, 0.2, 1.8)][level - 1]
			var top := ground + model_px(dome)
			SpriteBook.glow(canvas, top, Vector2(52, 44), Color(COLOR_BIOMASS, 0.12 + 0.1 * pulse))
			_rising(canvas, top, Color(0.7, 1.0, 0.6), phase, 16.0, 40.0)
		"generator":
			for chimney: Vector3 in GENERATOR_SMOKE[level - 1]:
				_smoke(canvas, ground + model_px(chimney), time + chimney.x * 3.0)
			# Brilho só onde o modelo tem partes acesas: bobinas e chaminés (N3) e reator (N4).
			if level >= 3:
				var lit: Array = [Vector3(-0.2, -0.42, 0.66), Vector3(-0.12, 0.62, 1.46)] if level == 3 else [Vector3(0, -0.05, 0.95), Vector3(0, -0.05, 1.8)]
				for part: Vector3 in lit:
					SpriteBook.glow(canvas, ground + model_px(part), Vector2(34, 32) * (0.9 + 0.25 * pulse), Color(COLOR_ENERGY, 0.4))
		"space_elevator":
			if level < 4:
				# Foguete em preparação: vapor na plataforma e luzes nas torres.
				var pad: Vector3 = [Vector3(0, -0.3, 0.4), Vector3(0.18, -0.45, 0.4), Vector3(0.18, -0.65, 0.4)][level - 1]
				_smoke(canvas, ground + model_px(pad), time)
				for lamp: Vector3 in ELEVATOR_LAMPS[level - 1]:
					_blink(canvas, ground + model_px(lamp), time, Color(COLOR_AUXILIARY, 0.95))
			else:
				var base := ground + model_px(Vector3(0, 0, 2.6))
				var sky := ground + model_px(Vector3(0, 0, 7.0))
				var line := PackedVector2Array([base, sky])
				canvas.draw_polyline_colors(line, PackedColorArray([Color(COLOR_AUXILIARY, 0.55), Color(COLOR_AUXILIARY, 0.0)]), 12.0 + 3.0 * pulse)
				canvas.draw_polyline_colors(line, PackedColorArray([Color(1, 0.95, 1, 0.95), Color(1, 0.95, 1, 0.0)]), 5.0)
				for i in 3:
					var t := fposmod(time * 0.45 + i / 3.0, 1.0)
					canvas.draw_set_transform(base.lerp(sky, t), 0.0, Vector2(1.0, 0.5))
					canvas.draw_arc(Vector2.ZERO, lerpf(20.0, 8.0, t), 0.0, TAU, 24, Color(0.9, 0.75, 1.0, 1.0 - t), 3.0)
					canvas.draw_set_transform(Vector2.ZERO)
				SpriteBook.glow(canvas, ground + model_px(Vector3(0, 0, 0.4)), Vector2(60, 36), Color(COLOR_AUXILIARY, 0.25 + 0.2 * pulse))
		"recovery_station":
			var core := ground + model_px(Vector3(0, 0, [1.35, 1.75, 2.05, 2.72][level - 1]))
			var reach := 22.0 + 3.0 * level
			SpriteBook.glow(canvas, core, Vector2(reach, reach) * 1.5, Color(COLOR_AUXILIARY, 0.2 + 0.2 * pulse))
			for i in 4:
				var a := time * 2.4 + i * PI * 0.5
				SpriteBook.glow(canvas, core + Vector2(cos(a), sin(a) * 0.5) * reach, Vector2(6, 6), Color(0.92, 0.8, 1.0, 0.9))
		"research_center":
			var lab: Vector3 = [Vector3(0, -0.48, 0.84), Vector3(0.56, -0.12, 0.9), Vector3(-0.2, -0.66, 0.72), Vector3(0, 0.3, 1.55)][level - 1]
			SpriteBook.glow(canvas, ground + model_px(lab), Vector2(30, 24) * (1.0 + 0.3 * level), Color(COLOR_AUXILIARY, 0.12 + 0.18 * pulse))
			var antenna: Vector3 = [Vector3(0.36, 0.3, 1.4), Vector3(-0.1, 0.45, 1.94), Vector3(-0.1, 0.55, 2.71), Vector3(0.95, 0.42, 3.02)][level - 1]
			_blink(canvas, ground + model_px(antenna), time, Color(1.0, 0.6, 0.4, 0.95))
		"matter_converter":
			var chamber := ground + model_px(Vector3(0, 0, [1.2, 1.6, 1.78, 1.92][level - 1]))
			SpriteBook.glow(canvas, chamber, Vector2(30, 30) * (0.85 + 0.3 * pulse) * (1.0 + 0.2 * level), Color(0.85, 0.65, 1.0, 0.45))


## Luz que pisca.
static func _blink(canvas: CanvasItem, at: Vector2, time: float, color: Color) -> void:
	if fposmod(time, 1.6) < 0.25:
		SpriteBook.glow(canvas, at, Vector2(14, 14), color)


## Pontinhos de luz subindo.
static func _rising(canvas: CanvasItem, from: Vector2, color: Color, phase: float, spread: float, height: float) -> void:
	for i in 5:
		var t := fposmod(phase * 0.5 + i * 0.2, 1.0)
		var x := sin(i * 12.9) * spread
		SpriteBook.glow(canvas, from + Vector2(x + sin(t * 6.0 + i) * 4.0, -height * t), Vector2(4.5, 4.5), Color(color, 1.0 - t))
