## Desenha o mapa isométrico: chão e caminho (shader), cenário ao redor, fluxo da rota e marcadores.
## Só apresentação: não contém regras de jogo.
class_name IsoMapView
extends Node2D

const BACKGROUND := Color(0.02, 0.05, 0.06)
## Faixa de cenário ao redor da grade, em blocos.
const RING := 10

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
	_add_route(tile)
	_add_scenery(tile)
	_add_fireflies(tile)
	var markers := Node2D.new()
	markers.draw.connect(func():
		_draw_marker(markers, layout.get_entrance(), config.entrance_color, "E", tile)
		_draw_marker(markers, layout.get_exit(), config.exit_color, "S", tile))
	add_child(markers)


func _add_ground(tile: Vector2) -> void:
	var margin := RING + 6
	var origin := Vector2i(-margin, -margin)
	var size := config.grid_size + Vector2i(margin, margin) * 2
	var mask := Image.create_empty(size.x, size.y, false, Image.FORMAT_L8)
	var cells: Array[Vector2i] = []
	for y in config.grid_size.y:
		for x in config.grid_size.x:
			if layout.is_path_cell(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	cells.append_array(layout.get_outside_path_cells())
	for cell in cells:
		var at := cell - origin
		if Rect2i(Vector2i.ZERO, size).has_point(at):
			mask.set_pixelv(at, Color.WHITE)

	var noise := FastNoiseLite.new()
	noise.seed = 2026
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var noise_image := noise.get_seamless_image(256, 256)
	noise_image.generate_mipmaps()

	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/map/ground.gdshader")
	material.set_shader_parameter("mask", ImageTexture.create_from_image(mask))
	material.set_shader_parameter("noise", ImageTexture.create_from_image(noise_image))
	material.set_shader_parameter("half_tile", tile * 0.5)
	material.set_shader_parameter("mask_origin", Vector2(origin))
	material.set_shader_parameter("mask_size", Vector2(size))
	material.set_shader_parameter("grid_size", Vector2(config.grid_size))
	material.set_shader_parameter("grass_a", config.terrain_color_a)
	material.set_shader_parameter("grass_b", config.terrain_color_b)
	material.set_shader_parameter("dirt", config.path_color.darkened(0.38))
	material.set_shader_parameter("glow", config.route_line_color)

	var lo := Vector2(origin) - Vector2(0.5, 0.5)
	var hi := Vector2(origin + size) - Vector2(0.5, 0.5)
	var ground := Polygon2D.new()
	ground.polygon = PackedVector2Array([
		IsoProjection.grid_to_screen(lo, tile), IsoProjection.grid_to_screen(Vector2(hi.x, lo.y), tile),
		IsoProjection.grid_to_screen(hi, tile), IsoProjection.grid_to_screen(Vector2(lo.x, hi.y), tile)])
	ground.material = material
	add_child(ground)


func _add_route(tile: Vector2) -> void:
	var line := Line2D.new()
	for wp in layout.get_route_waypoints():
		line.add_point(IsoProjection.grid_to_screen(Vector2(wp), tile))
	line.width = 34.0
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


## Número fixo por célula (mesmo desenho a cada partida).
static func _noise(x: int, y: int) -> int:
	return absi((x * 73856093) ^ (y * 19349663) ^ ((x + 57) * (y + 131) * 2654435))


## Rochas e vegetação alienígena ao redor do mapa. Só enfeite: fica fora da grade e do caminho.
func _add_scenery(tile: Vector2) -> void:
	var items: Array[Dictionary] = []
	for x in range(-RING, config.grid_size.x + RING):
		for y in range(-RING, config.grid_size.y + RING):
			var cell := Vector2i(x, y)
			if layout.is_inside(cell) or layout.is_path_cell(cell) or _near_path(cell):
				continue
			var n := _noise(x, y)
			if n % 10 >= 4:
				continue
			var roll := (n / 11) % 20
			var kind := "tree_a"
			var plant := true
			if roll >= 4:
				kind = ["tree_b", "tree_b", "tree_a", "fern_a", "fern_a", "fern_a", "fern_b", "fern_b",
					"mushroom", "crystal", "rock_a", "rock_a", "rock_b", "rock_c", "rock_c", "fern_a"][roll - 4]
				plant = not (kind.begins_with("rock") or kind == "crystal")
			# Junto à borda da grade, só peças baixas, para não cobrir o mapa.
			var near := x >= -2 and y >= -2 and x < config.grid_size.x + 2 and y < config.grid_size.y + 2
			if near and (kind.begins_with("tree") or kind == "rock_b"):
				kind = "fern_a"
				plant = true
			var jitter := Vector2((n % 7) * 0.09 - 0.27, (n % 13) * 0.05 - 0.3)
			items.append({"name": "prop_" + kind, "at": IsoProjection.grid_to_screen(Vector2(cell) + jitter, tile),
				"scale": 0.75 + (n % 6) * 0.09, "plant": plant,
				"shade": lerpf(1.0, 0.6, clampf((maxf(maxf(-x, x - config.grid_size.x), maxf(-y, y - config.grid_size.y)) - 1.0) / RING, 0.0, 1.0))})
	# De trás para a frente.
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.y < b.at.y)
	var scenery := Node2D.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/map/sway.gdshader")
	scenery.material = material
	scenery.draw.connect(func():
		for item in items:
			SpriteBook.glow(scenery, item.at, Vector2(44, 22) * item.scale, Color(0, 0, 0, 0.45))
			var shade: float = item.shade
			SpriteBook.draw(scenery, item.name, item.at, item.scale, Color(shade, shade, shade, 0.99 if item.plant else 1.0)))
	add_child(scenery)


## Nada de cenário encostado no corredor de entrada e saída.
func _near_path(cell: Vector2i) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if layout.is_path_cell(cell + Vector2i(dx, dy)):
				return true
	return false


## Vaga-lumes flutuando sobre o mapa.
func _add_fireflies(tile: Vector2) -> void:
	var flies := CPUParticles2D.new()
	flies.amount = 70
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
