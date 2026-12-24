## Desenha o mapa isométrico com formas simples (sem assets). Não contém regras de jogo.
class_name IsoMapView
extends Node2D

const BACKGROUND := Color(0.03, 0.07, 0.07)
const MODULE_LINE := Color(0.45, 0.95, 0.80, 0.16)

@export var config: MapConfig

var layout: PathLayout


func _ready() -> void:
	layout = PathLayout.create(config)
	if layout == null:
		push_error("IsoMapView: mapa não pôde ser criado.")
		return
	queue_redraw()


func _draw() -> void:
	if layout == null:
		return
	var tile := Vector2(config.tile_size)
	var half := tile * 0.5
	RenderingServer.set_default_clear_color(BACKGROUND)
	_draw_scenery(tile)

	for y in config.grid_size.y:
		for x in config.grid_size.x:
			var cell := Vector2i(x, y)
			var center := IsoProjection.grid_to_screen(Vector2(cell), tile)
			var color: Color
			if layout.is_path_cell(cell):
				color = config.path_color.darkened(0.45)
			else:
				color = config.terrain_color_a if (x + y) % 2 == 0 else config.terrain_color_b
				# Variação leve e fixa, para o chão não parecer liso.
				color = color.darkened(float(_noise(x, y) % 7) * 0.018)
			_draw_diamond(center, half, color)
			_draw_diamond_outline(center, half, config.grid_line_color)

	# Divisões dos módulos (onde se constrói).
	var module := 4
	for i in range(0, config.grid_size.x + 1, module):
		_grid_line(Vector2(i, 0), Vector2(i, config.grid_size.y), tile)
	for i in range(0, config.grid_size.y + 1, module):
		_grid_line(Vector2(0, i), Vector2(config.grid_size.x, i), tile)

	# Corredor além da grade (entrada e saída estendidas): mesma faixa, mesma lógica da rota.
	for cell in layout.get_outside_path_cells():
		_draw_diamond(IsoProjection.grid_to_screen(Vector2(cell), tile), half, config.path_color.darkened(0.45))

	var route := PackedVector2Array()
	for wp in layout.get_route_waypoints():
		route.append(IsoProjection.grid_to_screen(Vector2(wp), tile))
	draw_polyline(route, Color(config.route_glow_color, 0.16), 26.0)
	draw_polyline(route, config.route_glow_color, 11.0)
	draw_polyline(route, config.route_line_color, 3.0)
	draw_polyline(route, Color(1.0, 0.96, 0.85), 1.0)
	_draw_arrows(route)

	_draw_marker(layout.get_entrance(), config.entrance_color, "E", tile)
	_draw_marker(layout.get_exit(), config.exit_color, "S", tile)


func _grid_line(from: Vector2, to: Vector2, tile: Vector2) -> void:
	var shift := Vector2(0.5, 0.5)
	draw_line(IsoProjection.grid_to_screen(from - shift, tile), IsoProjection.grid_to_screen(to - shift, tile), MODULE_LINE, 1.0)


## Número fixo por célula (mesmo desenho a cada partida).
static func _noise(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663))


## Rochas e vegetação alienígena ao redor do mapa. Só enfeite: fica fora da grade e do caminho.
func _draw_scenery(tile: Vector2) -> void:
	const RING := 7
	# De trás para a frente, para as peças mais baixas na tela cobrirem as de cima.
	for sum in range(-2 * RING, config.grid_size.x + config.grid_size.y + 2 * RING):
		for x in range(-RING, config.grid_size.x + RING):
			var y := sum - x
			if y < -RING or y >= config.grid_size.y + RING:
				continue
			var cell := Vector2i(x, y)
			if layout.is_inside(cell) or layout.is_path_cell(cell):
				continue
			var n := _noise(x, y)
			if n % 3 == 0:
				continue
			var at := IsoProjection.grid_to_screen(Vector2(cell) + Vector2((n % 5) * 0.1 - 0.2, (n % 7) * 0.06 - 0.2), tile)
			if n % 11 < 3:
				_draw_rock(at, tile.y * (0.6 + (n % 4) * 0.18))
			else:
				_draw_plant(at, tile.y * (0.42 + (n % 5) * 0.09), n)


func _draw_rock(at: Vector2, size: float) -> void:
	var top := at + Vector2(0, -size)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-size, 0), top + Vector2(-size * 0.5, -size * 0.1), top + Vector2(0, size * 0.3), at + Vector2(0, size * 0.45)]), Color(0.16, 0.19, 0.22))
	draw_colored_polygon(PackedVector2Array([at + Vector2(size, 0), top + Vector2(size * 0.45, -size * 0.25), top + Vector2(0, size * 0.3), at + Vector2(0, size * 0.45)]), Color(0.10, 0.12, 0.15))
	draw_colored_polygon(PackedVector2Array([top + Vector2(-size * 0.5, -size * 0.1), top + Vector2(0, -size * 0.45), top + Vector2(size * 0.45, -size * 0.25), top + Vector2(0, size * 0.3)]), Color(0.27, 0.31, 0.34))


func _draw_plant(at: Vector2, size: float, n: int) -> void:
	var base := Color(0.07, 0.24, 0.14).lerp(Color(0.12, 0.34, 0.17), (n % 9) / 8.0)
	draw_circle(at + Vector2(0, size * 0.2), size, Color(0.02, 0.09, 0.07))
	for i in 5:
		var angle := TAU * i / 5.0 + (n % 6)
		var tip := at + Vector2(cos(angle), sin(angle) * 0.6 - 0.35) * size * 1.25
		var side := Vector2(-sin(angle), cos(angle) * 0.6) * size * 0.38
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -size * 0.3) + side, tip, at + Vector2(0, -size * 0.3) - side]), base.lightened(0.05 * i))
	if n % 13 == 0:
		draw_circle(at + Vector2(0, -size * 0.6), size * 0.45, Color(0.3, 0.9, 1.0, 0.18))
		draw_circle(at + Vector2(0, -size * 0.6), size * 0.17, Color(0.55, 0.95, 1.0))


## Setas na linha da rota, apontando o sentido das criaturas.
func _draw_arrows(route: PackedVector2Array) -> void:
	for i in route.size() - 1:
		var dir := (route[i + 1] - route[i]).normalized()
		var side := Vector2(-dir.y, dir.x)
		var at := route[i].lerp(route[i + 1], 0.5)
		draw_polyline(PackedVector2Array([at - dir * 7.0 + side * 7.0, at + dir * 4.0, at - dir * 7.0 - side * 7.0]), Color(1.0, 0.92, 0.7), 2.5)


func _draw_diamond(center: Vector2, half: Vector2, color: Color) -> void:
	draw_colored_polygon(_diamond_points(center, half), color)


func _draw_diamond_outline(center: Vector2, half: Vector2, color: Color) -> void:
	var points := _diamond_points(center, half)
	points.append(points[0])
	draw_polyline(points, color, 1.0)


func _diamond_points(center: Vector2, half: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		center + Vector2(0, -half.y),
		center + Vector2(half.x, 0),
		center + Vector2(0, half.y),
		center + Vector2(-half.x, 0),
	])


## Marcador hexagonal de entrada e saída.
func _draw_marker(cell: Vector2i, color: Color, label: String, tile: Vector2) -> void:
	var center := IsoProjection.grid_to_screen(Vector2(cell), tile) + Vector2(0, -tile.y * 0.5)
	var points := PackedVector2Array()
	for i in 6:
		points.append(center + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * tile.y * 0.7)
	draw_circle(center, tile.y, Color(color, 0.22))
	draw_colored_polygon(points, color.darkened(0.25))
	points.append(points[0])
	draw_polyline(points, color.lightened(0.45), 2.0)
	var font_size := int(tile.y * 0.75)
	draw_string(ThemeDB.fallback_font, center + Vector2(-tile.y, font_size * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, tile.y * 2.0, font_size, Color.WHITE)
