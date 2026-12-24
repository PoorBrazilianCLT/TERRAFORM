## Desenho provisório das criaturas com formas simples (sem assets). Cada categoria tem silhueta própria.
class_name CreatureArt
extends RefCounted

const OUTLINE := Color(0.05, 0.05, 0.08, 0.9)
const EYE := Color(1.0, 0.95, 0.6)
const BAR_BACK := Color(0.05, 0.05, 0.08, 0.85)
const BAR_HIGH := Color(0.35, 0.90, 0.40)
const BAR_MID := Color(0.98, 0.80, 0.25)
const BAR_LOW := Color(0.95, 0.30, 0.25)


## Desenha a criatura em pos (chão). facing: +1 = olhando para a direita da tela; -1 = para a esquerda.
static func draw_creature(canvas: CanvasItem, data: CreatureData, pos: Vector2, facing: float, step: float, alpha := 1.0) -> void:
	var r := data.draw_radius
	var color := Color(data.body_color, alpha)
	var dark := Color(data.body_color.darkened(0.4), alpha)
	var line := Color(OUTLINE, OUTLINE.a * alpha)
	_ellipse(canvas, pos, Vector2(r, r * 0.45), Color(0, 0, 0, 0.35 * alpha))
	var c := pos + Vector2(0, -r * 0.8)
	# Pernas: balançam conforme a distância andada.
	for i in 3:
		var x := (i - 1) * r * 0.6
		var swing := sin(step * TAU + i * 2.1) * r * 0.2
		canvas.draw_line(c + Vector2(x, r * 0.3), pos + Vector2(x + swing, 0), dark, maxf(r * 0.2, 2.0))
	match data.type_id:
		"infiltrator":  # fina, com antenas
			_body(canvas, c, Vector2(r, r * 0.6), color, line)
			for s in [0.3, 0.7]:
				canvas.draw_line(c + Vector2(facing * r * s, -r * 0.4), c + Vector2(facing * r * (s + 0.5), -r * 1.3), dark, 2.0)
		"raider":  # redonda, com garras à frente
			_body(canvas, c, Vector2(r, r * 0.8), color, line)
			for s in [-0.3, 0.3]:
				_shape(canvas, c, r, facing, [Vector2(0.7, s - 0.2), Vector2(1.6, s), Vector2(0.7, s + 0.2)], dark, line)
		"brute":  # alta, com chifres
			_body(canvas, c + Vector2(0, -r * 0.15), Vector2(r, r * 0.95), color, line)
			for s in [-0.6, 0.6]:
				_shape(canvas, c, r, facing, [Vector2(s - 0.2, -0.8), Vector2(s * 1.5, -1.6), Vector2(s + 0.2, -0.8)], EYE.darkened(0.2), line)
		"armored":  # casco com placas
			_body(canvas, c, Vector2(r, r * 0.6), dark, line)
			_shape(canvas, c, r, facing, [Vector2(-1.1, 0.15), Vector2(-0.8, -0.6), Vector2(0, -1.0), Vector2(0.8, -0.6), Vector2(1.1, 0.15)], color, line)
			for s in [-0.4, 0.4]:
				canvas.draw_line(c + Vector2(r * s, -r * 0.8), c + Vector2(r * s, r * 0.15), line, 2.0)
		"predator":  # pontuda, com espinhos nas costas
			_shape(canvas, c, r, facing, [Vector2(-1.2, 0.0), Vector2(-0.3, -0.6), Vector2(1.4, 0.0), Vector2(-0.3, 0.5)], color, line)
			for s in [-0.6, -0.1, 0.4]:
				_shape(canvas, c, r, facing, [Vector2(s - 0.2, -0.35), Vector2(s - 0.25, -1.1), Vector2(s + 0.15, -0.35)], dark, line)
		_:  # adaptável: hexágono com manchas
			_shape(canvas, c, r, facing, [Vector2(-1, 0), Vector2(-0.5, -0.8), Vector2(0.5, -0.8), Vector2(1, 0), Vector2(0.5, 0.7), Vector2(-0.5, 0.7)], color, line)
			for s in [Vector2(-0.4, -0.2), Vector2(0.0, 0.3), Vector2(-0.1, -0.5)]:
				canvas.draw_circle(c + s * r, r * 0.17, dark)
	canvas.draw_circle(c + Vector2(facing * r * 0.55, -r * 0.1), maxf(r * 0.16, 2.0), Color(EYE, alpha))


## Barra de vida sobre a criatura. O comprimento segue a vida restante.
static func draw_health_bar(canvas: CanvasItem, data: CreatureData, pos: Vector2, ratio: float) -> void:
	var size := Vector2(data.draw_radius * 2.4, 5.0)
	var origin := pos + Vector2(-size.x * 0.5, -data.draw_radius * 2.6 - size.y)
	canvas.draw_rect(Rect2(origin - Vector2.ONE, size + Vector2.ONE * 2.0), BAR_BACK)
	canvas.draw_rect(Rect2(origin, Vector2(size.x * clampf(ratio, 0.0, 1.0), size.y)), bar_color(ratio))


static func bar_color(ratio: float) -> Color:
	if ratio > 0.6:
		return BAR_HIGH
	return BAR_MID if ratio > 0.3 else BAR_LOW


static func _body(canvas: CanvasItem, center: Vector2, radius: Vector2, color: Color, line: Color) -> void:
	_ellipse(canvas, center, radius, color, line)


static func _ellipse(canvas: CanvasItem, center: Vector2, radius: Vector2, color: Color, line := Color.TRANSPARENT) -> void:
	var points := PackedVector2Array()
	for i in 20:
		points.append(center + Vector2.from_angle(TAU * i / 20.0) * radius)
	_fill(canvas, points, color, line)


## Pontos relativos ao raio, com x para a frente da criatura.
static func _shape(canvas: CanvasItem, center: Vector2, r: float, facing: float, shape: Array, color: Color, line: Color) -> void:
	var points := PackedVector2Array()
	for p: Vector2 in shape:
		points.append(center + Vector2(p.x * facing, p.y) * r)
	_fill(canvas, points, color, line)


static func _fill(canvas: CanvasItem, points: PackedVector2Array, color: Color, line: Color) -> void:
	canvas.draw_colored_polygon(points, color)
	if line.a > 0.0:
		points.append(points[0])
		canvas.draw_polyline(points, line, 1.5)
