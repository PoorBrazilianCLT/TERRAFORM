## Rasteriza o corredor do caminho em células bloqueadas para construção.
## A rota avança além da grade na entrada e na saída (route_extension_cells). Essa extensão faz parte da
## rota lógica, e não só do desenho: a movimentação futura das criaturas deve usar get_route_waypoints().
## Lógica pura (sem nós): usada pela visualização e pelos testes.
class_name PathLayout
extends RefCounted

var grid_size: Vector2i
var waypoints: Array[Vector2i] = []
var path_width: int
var extension: int = 0

var _path_cells: Dictionary = {}  # Vector2i -> true (pode incluir células fora da grade)
var _route: Array[Vector2i] = []  # waypoints com extensão de entrada e saída


## Cria o layout a partir de uma configuração válida. Retorna null se a configuração for inválida.
static func create(config: MapConfig) -> PathLayout:
	if config == null:
		push_error("PathLayout: configuração nula.")
		return null
	var errors := config.validate()
	if not errors.is_empty():
		push_error("PathLayout: configuração inválida: %s" % "; ".join(errors))
		return null
	var layout := PathLayout.new()
	layout._setup(config)
	return layout


func _setup(config: MapConfig) -> void:
	grid_size = config.grid_size
	waypoints = config.waypoints.duplicate()
	path_width = config.path_width
	extension = maxi(config.route_extension_cells, 0)
	_build_route()
	_rasterize()


## Para largura w, o corredor cobre offsets [lo, hi] em relação à linha central.
## Com w = 4: lo = -1, hi = 2 (células c-1 .. c+2).
func _offset_range() -> Vector2i:
	var lo := -((path_width - 1) / 2)
	var hi := lo + path_width - 1
	return Vector2i(lo, hi)


## Rota completa: entrada estendida, waypoints aprovados e saída estendida, na direção de cada trecho de borda.
func _build_route() -> void:
	_route.clear()
	var first := waypoints[0]
	var second := waypoints[1]
	var last := waypoints[waypoints.size() - 1]
	var before_last := waypoints[waypoints.size() - 2]
	var d_in := Vector2i(signi(second.x - first.x), signi(second.y - first.y))
	var d_out := Vector2i(signi(last.x - before_last.x), signi(last.y - before_last.y))
	_route.append(first - d_in * extension)
	for wp in waypoints:
		_route.append(wp)
	_route.append(last + d_out * extension)


func _rasterize() -> void:
	_path_cells.clear()
	var off := _offset_range()
	for i in _route.size() - 1:
		var a := _route[i]
		var b := _route[i + 1]
		var rect_min: Vector2i
		var rect_max: Vector2i
		if a.y == b.y:
			# Segmento horizontal: o corredor se estende também nas extremidades,
			# formando quadrado nas curvas de 90°.
			rect_min = Vector2i(mini(a.x, b.x) + off.x, a.y + off.x)
			rect_max = Vector2i(maxi(a.x, b.x) + off.y, a.y + off.y)
		else:
			rect_min = Vector2i(a.x + off.x, mini(a.y, b.y) + off.x)
			rect_max = Vector2i(a.x + off.y, maxi(a.y, b.y) + off.y)
		for y in range(rect_min.y, rect_max.y + 1):
			for x in range(rect_min.x, rect_max.x + 1):
				_path_cells[Vector2i(x, y)] = true


## Waypoints da rota incluindo a extensão além da grade. Use esta lista para a movimentação das criaturas.
func get_route_waypoints() -> Array[Vector2i]:
	return _route.duplicate()


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


func is_path_cell(cell: Vector2i) -> bool:
	return _path_cells.has(cell)


## Célula pode receber construção: dentro da grade e fora do corredor.
func is_buildable(cell: Vector2i) -> bool:
	return is_inside(cell) and not is_path_cell(cell)


## Células do corredor dentro da grade (o que a construção e a visualização usam).
func get_path_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _path_cells:
		if is_inside(cell):
			cells.append(cell)
	return cells


## Células do corredor fora da grade (entrada e saída estendidas).
func get_outside_path_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _path_cells:
		if not is_inside(cell):
			cells.append(cell)
	return cells


func get_entrance() -> Vector2i:
	return waypoints[0]


func get_exit() -> Vector2i:
	return waypoints[waypoints.size() - 1]
