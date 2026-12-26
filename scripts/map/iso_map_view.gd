## Desenha o mapa isométrico: terreno pré-renderizado (art/terrain), divisões dos módulos,
## fluxo da rota e marcadores. Só apresentação: não contém regras de jogo.
class_name IsoMapView
extends Node2D

const BACKGROUND := Color(0.02, 0.05, 0.06)
## Área do mundo coberta pelas imagens do terreno e a divisão em partes (iguais às do gerador).
const TERRAIN_SIZE := Vector2(4608, 2592)
const TERRAIN_TILES := Vector2i(3, 2)

@export var config: MapConfig

var layout: PathLayout


func _ready() -> void:
	layout = PathLayout.create(config)
	if layout == null:
		push_error("IsoMapView: mapa não pôde ser criado.")
		return
	RenderingServer.set_default_clear_color(BACKGROUND)
	var tile := Vector2(config.tile_size)
	_add_ground(tile)
	_add_grid(tile)
	_add_route(tile)
	_add_fireflies(tile)
	var markers := Node2D.new()
	markers.draw.connect(func():
		_draw_marker(markers, layout.get_entrance(), config.entrance_color, "E", tile)
		_draw_marker(markers, layout.get_exit(), config.exit_color, "S", tile))
	add_child(markers)


func _add_ground(tile: Vector2) -> void:
	var origin := IsoProjection.grid_center_screen(config.grid_size, tile) - TERRAIN_SIZE * 0.5
	var part := TERRAIN_SIZE / Vector2(TERRAIN_TILES)
	for y in TERRAIN_TILES.y:
		for x in TERRAIN_TILES.x:
			var path := "res://art/terrain/terrain_%d_%d.png" % [x, y]
			if not ResourceLoader.exists(path):
				push_error("IsoMapView: imagem do terreno ausente: %s" % path)
				continue
			var sprite := Sprite2D.new()
			sprite.texture = load(path)
			sprite.centered = false
			sprite.position = origin + part * Vector2(x, y)
			sprite.scale = part / sprite.texture.get_size()
			add_child(sprite)


## Linhas discretas dos módulos (onde se constrói) e borda da área jogável.
func _add_grid(tile: Vector2) -> void:
	var lines := Node2D.new()
	lines.draw.connect(func():
		var half := Vector2(0.5, 0.5)
		var size := Vector2(config.grid_size)
		for i in config.grid_size.x:
			lines.draw_line(IsoProjection.grid_to_screen(Vector2(i, 0) - half, tile), IsoProjection.grid_to_screen(Vector2(i, size.y) - half, tile), Color(0.5, 0.9, 0.8, 0.07), 1.0)
			lines.draw_line(IsoProjection.grid_to_screen(Vector2(0, i) - half, tile), IsoProjection.grid_to_screen(Vector2(size.x, i) - half, tile), Color(0.5, 0.9, 0.8, 0.07), 1.0)
		for i in range(0, config.grid_size.x + 1, 4):
			var edge: bool = i == 0 or i == config.grid_size.x
			lines.draw_line(IsoProjection.grid_to_screen(Vector2(i, 0) - half, tile), IsoProjection.grid_to_screen(Vector2(i, size.y) - half, tile),
				Color(0.55, 1.0, 0.9, 0.45 if edge else 0.18), 2.0 if edge else 1.0, true)
		for i in range(0, config.grid_size.y + 1, 4):
			var edge: bool = i == 0 or i == config.grid_size.y
			lines.draw_line(IsoProjection.grid_to_screen(Vector2(0, i) - half, tile), IsoProjection.grid_to_screen(Vector2(size.x, i) - half, tile),
				Color(0.55, 1.0, 0.9, 0.45 if edge else 0.18), 2.0 if edge else 1.0, true))
	add_child(lines)


func _add_route(tile: Vector2) -> void:
	var line := Line2D.new()
	for wp in layout.get_route_waypoints():
		line.add_point(IsoProjection.grid_to_screen(Vector2(wp), tile))
	line.width = 26.0
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	var white := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	line.texture = ImageTexture.create_from_image(white)
	line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/map/route_flow.gdshader")
	material.set_shader_parameter("glow", config.route_line_color)
	line.material = material
	add_child(line)


## Vaga-lumes flutuando sobre o mapa.
func _add_fireflies(tile: Vector2) -> void:
	var flies := CPUParticles2D.new()
	flies.amount = 45
	flies.lifetime = 7.0
	flies.preprocess = 7.0
	flies.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	flies.emission_rect_extents = Vector2(config.grid_size.x * tile.x * 0.5, config.grid_size.y * tile.y * 0.5)
	flies.position = IsoProjection.grid_center_screen(config.grid_size, tile)
	flies.gravity = Vector2(0, -3)
	flies.spread = 180.0
	flies.initial_velocity_min = 3.0
	flies.initial_velocity_max = 14.0
	flies.scale_amount_min = 1.0
	flies.scale_amount_max = 2.6
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(0.5, 1.0, 0.9, 0.0), Color(0.6, 1.0, 0.85, 0.85), Color(0.7, 1.0, 0.6, 0.65), Color(0.5, 1.0, 0.9, 0.0)])
	flies.color_ramp = fade
	flies.z_index = 1
	add_child(flies)


## Portal hexagonal de entrada e saída.
func _draw_marker(canvas: Node2D, cell: Vector2i, color: Color, label: String, tile: Vector2) -> void:
	var center := IsoProjection.grid_to_screen(Vector2(cell), tile) + Vector2(0, -tile.y * 0.9)
	SpriteBook.glow(canvas, center + Vector2(0, tile.y * 0.9), Vector2(120, 62), Color(color, 0.6))
	var points := PackedVector2Array()
	for i in 6:
		points.append(center + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * tile.y * 0.8)
	SpriteBook.glow(canvas, center, Vector2.ONE * tile.y * 1.8, Color(color, 0.5))
	canvas.draw_colored_polygon(points, color.darkened(0.45))
	points.append(points[0])
	canvas.draw_polyline(points, color.lightened(0.45), 2.5)
	var font_size := int(tile.y * 0.8)
	canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-tile.y, font_size * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, tile.y * 2.0, font_size, Color.WHITE)
