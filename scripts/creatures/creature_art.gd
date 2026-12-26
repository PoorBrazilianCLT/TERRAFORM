## Desenho das criaturas com as imagens de art/sprites (20 quadros de caminhada, 9 direções).
## A rota aprovada só anda para +x e +y: bastam as direções de 0 a 90 graus.
class_name CreatureArt
extends RefCounted

const BAR_BACK := Color(0.05, 0.05, 0.08, 0.85)
const BAR_HIGH := Color(0.35, 0.90, 0.40)
const BAR_MID := Color(0.98, 0.80, 0.25)
const BAR_LOW := Color(0.95, 0.30, 0.25)
const FRAMES := 20
const DIRECTIONS := 9
const SCALE := 1.2
## Passadas por bloco andado, medidas em cada modelo para o pé não deslizar.
const STRIDE := {"infiltrator": 2.06, "raider": 1.65, "brute": 1.33, "armored": 1.27, "predator": 1.43, "adaptive": 1.79}


## Direção (0..8) a partir do sentido na grade, de +x até +y.
static func direction_of(grid_dir: Vector2) -> int:
	return clampi(roundi(grid_dir.angle() / (PI * 0.5 / (DIRECTIONS - 1))), 0, DIRECTIONS - 1)


## Desenha a criatura em pos (chão). step: distância andada, que anima as pernas.
static func draw_creature(canvas: CanvasItem, data: CreatureData, pos: Vector2, direction: int, step: float, alpha := 1.0) -> void:
	var r := data.draw_radius
	SpriteBook.glow(canvas, pos, Vector2(r * 2.3, r * 1.2), Color(0, 0, 0, 0.55 * alpha))
	var frame := int(fposmod(step * float(STRIDE.get(data.type_id, 1.5)), 1.0) * FRAMES)
	SpriteBook.draw(canvas, "creature_%s_%d_%d" % [data.type_id, direction, frame], pos, SCALE, Color(1, 1, 1, alpha))


## Barra de vida sobre a criatura. O comprimento segue a vida restante.
static func draw_health_bar(canvas: CanvasItem, data: CreatureData, pos: Vector2, ratio: float) -> void:
	var size := Vector2(data.draw_radius * 2.4, 5.0)
	var origin := pos + Vector2(-size.x * 0.5, -data.draw_radius * 2.9 - size.y)
	canvas.draw_rect(Rect2(origin - Vector2.ONE, size + Vector2.ONE * 2.0), BAR_BACK)
	canvas.draw_rect(Rect2(origin, Vector2(size.x * clampf(ratio, 0.0, 1.0), size.y)), bar_color(ratio))


static func bar_color(ratio: float) -> Color:
	if ratio > 0.6:
		return BAR_HIGH
	return BAR_MID if ratio > 0.3 else BAR_LOW
