## Configuração do mapa (dados). Valores de rota vêm do GDD; o restante é visual/provisório.
class_name MapConfig
extends Resource

## Dimensões da grade lógica em blocos (GDD seção 4: 32×32).
@export var grid_size: Vector2i = Vector2i(32, 32)

## Waypoints aprovados do caminho, em coordenadas de grade (GDD seção 4). Imutáveis.
@export var waypoints: Array[Vector2i] = []

## Largura do corredor em blocos (GDD: largura de referência 4).
@export var path_width: int = 4

## Tamanho de um losango isométrico na tela, em pixels (largura, altura). PROVISIONAL: apenas renderização.
@export var tile_size: Vector2i = Vector2i(64, 32)

## Pontos de extração (âncoras). PROVISIONAL: quantidade e posição são pendência do GDD (seção 14, item 9).
@export var ore_points: Array[Vector2i] = []
@export var biomass_points: Array[Vector2i] = []

## Limites de zoom da câmera. PROVISIONAL.
@export var zoom_min: float = 0.5
@export var zoom_max: float = 2.0
@export var zoom_step: float = 1.15
@export var initial_zoom: float = 0.8

## Cores provisórias de visualização (sem assets definitivos nesta etapa).
@export var terrain_color_a: Color = Color(0.36, 0.42, 0.40)
@export var terrain_color_b: Color = Color(0.32, 0.38, 0.36)
@export var path_color: Color = Color(0.62, 0.36, 0.24)
@export var grid_line_color: Color = Color(0.0, 0.0, 0.0, 0.25)
@export var route_line_color: Color = Color(0.95, 0.85, 0.35)
@export var entrance_color: Color = Color(0.30, 0.75, 0.95)
@export var exit_color: Color = Color(0.85, 0.30, 0.30)
## PROVISIONAL: brilho da rota e extensão visual além da grade (não afetam regras).
@export var route_glow_color: Color = Color(1.0, 0.55, 0.15, 0.35)
@export var route_extension_cells: int = 6


## Retorna a lista de erros de configuração. Lista vazia = configuração válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()

	if grid_size.x <= 0 or grid_size.y <= 0:
		errors.append("grid_size deve ser positivo; recebido %s." % grid_size)
	if path_width < 1:
		errors.append("path_width deve ser >= 1; recebido %d." % path_width)
	if tile_size.x <= 0 or tile_size.y <= 0:
		errors.append("tile_size deve ser positivo; recebido %s." % tile_size)
	if zoom_min <= 0.0 or zoom_min > zoom_max:
		errors.append("Limites de zoom inválidos: min=%f max=%f." % [zoom_min, zoom_max])
	if zoom_step <= 1.0:
		errors.append("zoom_step deve ser > 1; recebido %f." % zoom_step)
	if initial_zoom < zoom_min or initial_zoom > zoom_max:
		errors.append("initial_zoom %f fora dos limites [%f, %f]." % [initial_zoom, zoom_min, zoom_max])

	for p in ore_points:
		if not _is_inside_grid(p):
			errors.append("Ponto de minério %s está fora da grade." % p)
	for p in biomass_points:
		if not _is_inside_grid(p):
			errors.append("Ponto de biomassa %s está fora da grade." % p)

	if waypoints.size() < 2:
		errors.append("São necessários ao menos 2 waypoints; recebido %d." % waypoints.size())
		return errors

	for i in waypoints.size():
		var wp := waypoints[i]
		if not _is_inside_grid(wp):
			errors.append("Waypoint %d %s está fora da grade %s." % [i, wp, grid_size])

	for i in waypoints.size() - 1:
		var a := waypoints[i]
		var b := waypoints[i + 1]
		if a == b:
			errors.append("Waypoints %d e %d são iguais (%s)." % [i, i + 1, a])
		elif a.x != b.x and a.y != b.y:
			errors.append("Segmento %d→%d não é horizontal nem vertical: %s → %s." % [i, i + 1, a, b])

	return errors


func _is_inside_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y
