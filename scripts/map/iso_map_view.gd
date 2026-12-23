## Desenha o mapa isométrico com formas simples (sem assets). Não contém regras de jogo.
class_name IsoMapView
extends Node2D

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

	for y in config.grid_size.y:
		for x in config.grid_size.x:
			var cell := Vector2i(x, y)
			var center := IsoProjection.grid_to_screen(Vector2(cell), tile)
			var color: Color
			if layout.is_path_cell(cell):
				color = config.path_color
			elif (x + y) % 2 == 0:
				color = config.terrain_color_a
			else:
				color = config.terrain_color_b
			_draw_diamond(center, half, color)
			_draw_diamond_outline(center, half, config.grid_line_color)

	# Corredor além da grade (entrada e saída estendidas): mesma faixa, mesma lógica da rota.
	for cell in layout.get_outside_path_cells():
		_draw_diamond(IsoProjection.grid_to_screen(Vector2(cell), tile), half, config.path_color)

	# Linha central da rota completa (com extensão) com brilho, para a sinalização.
	var entry := layout.get_entrance()
	var exit_cell := layout.get_exit()
	var route := PackedVector2Array()
	for wp in layout.get_route_waypoints():
		route.append(IsoProjection.grid_to_screen(Vector2(wp), tile))
	draw_polyline(route, config.route_glow_color, 8.0)
	draw_polyline(route, config.route_line_color, 2.0)

	_draw_marker(entry, config.entrance_color, "E", tile)
	_draw_marker(exit_cell, config.exit_color, "S", tile)


func _draw_diamond(center: Vector2, half: Vector2, color: Color) -> void:
	var points := _diamond_points(center, half)
	draw_colored_polygon(points, color)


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


func _draw_marker(cell: Vector2i, color: Color, label: String, tile: Vector2) -> void:
	var center := IsoProjection.grid_to_screen(Vector2(cell), tile)
	draw_circle(center, tile.y * 0.4, color)
	var font := ThemeDB.fallback_font
	var font_size := int(tile.y * 0.5)
	var text_pos := center + Vector2(-font_size * 0.3, font_size * 0.35)
	draw_string(font, text_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.BLACK)
