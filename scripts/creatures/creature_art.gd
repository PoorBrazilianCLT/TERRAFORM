## Desenho das criaturas com as imagens de art/sprites (10 quadros de caminhada, 8 direções).
class_name CreatureArt
extends RefCounted

const BAR_BACK := Color(0.05, 0.05, 0.08, 0.85)
const BAR_HIGH := Color(0.35, 0.90, 0.40)
const BAR_MID := Color(0.98, 0.80, 0.25)
const BAR_LOW := Color(0.95, 0.30, 0.25)
const FRAMES := 10
const DIRECTIONS := 8
const SCALE := 1.2
## Passadas por bloco andado.
const STRIDE := 1.25


## Direção (0..7) a partir do sentido na grade, começando em +x.
static func direction_of(grid_dir: Vector2) -> int:
	return posmod(roundi(grid_dir.angle() / (TAU / DIRECTIONS)), DIRECTIONS)


## Desenha a criatura em pos (chão). step: distância andada, que anima as pernas.
static func draw_creature(canvas: CanvasItem, data: CreatureData, pos: Vector2, direction: int, step: float, alpha := 1.0) -> void:
	var r := data.draw_radius
	SpriteBook.glow(canvas, pos, Vector2(r * 2.3, r * 1.2), Color(0, 0, 0, 0.55 * alpha))
	var frame := int(fposmod(step * STRIDE, 1.0) * FRAMES)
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
