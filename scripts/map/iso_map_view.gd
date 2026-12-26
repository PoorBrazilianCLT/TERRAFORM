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
	_add_fireflies(tile)
	_add_arrows(tile)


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
		for i in range(0, config.grid_size.x + 1, 4):
			var edge: bool = i == 0 or i == config.grid_size.x
			lines.draw_line(IsoProjection.grid_to_screen(Vector2(i, 0) - half, tile), IsoProjection.grid_to_screen(Vector2(i, size.y) - half, tile),
				Color(0.55, 1.0, 0.9, 0.45 if edge else 0.18), 2.0 if edge else 1.0, true)
		for i in range(0, config.grid_size.y + 1, 4):
			var edge: bool = i == 0 or i == config.grid_size.y
			lines.draw_line(IsoProjection.grid_to_screen(Vector2(0, i) - half, tile), IsoProjection.grid_to_screen(Vector2(size.x, i) - half, tile),
				Color(0.55, 1.0, 0.9, 0.45 if edge else 0.18), 2.0 if edge else 1.0, true))
	add_child(lines)


## Três setas suaves fora da área jogável: por onde as criaturas entram e por onde saem.
func _add_arrows(tile: Vector2) -> void:
	var arrows := Node2D.new()
	arrows.draw.connect(func():
		var route := layout.get_route_waypoints()
		for end in [[route[0], route[1]], [route[-1], route[-2]]]:
			var outer := Vector2(end[0])
			var inward := (Vector2(end[1]) - outer).normalized()
			var into: bool = end[0] == route[0]
			var travel := inward if into else -inward
			# Primeira célula do caminho fora da grade, vindo de dentro.
			var edge := Vector2(end[1])
			while layout.is_inside(Vector2i(edge)):
				edge -= inward
			for i in 3:
				var at := edge - inward * (1.5 + 1.3 * i)
				var side := travel.orthogonal() * 0.55
				var points := PackedVector2Array()
				for p in [at - travel * 0.4 + side, at + travel * 0.3, at - travel * 0.4 - side]:
					points.append(IsoProjection.grid_to_screen(p, tile))
				arrows.draw_polyline(points, Color(1.0, 0.9, 0.65, 0.38), 3.0, true))
	add_child(arrows)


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
