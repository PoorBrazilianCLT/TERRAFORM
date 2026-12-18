## Rasteriza o corredor do caminho em células bloqueadas para construção.
## Lógica pura (sem nós): usada pela visualização e pelos testes.
class_name PathLayout
extends RefCounted

var grid_size: Vector2i
var waypoints: Array[Vector2i] = []
var path_width: int

var _path_cells: Dictionary = {}  # Vector2i -> true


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
	_rasterize()


## Para largura w, o corredor cobre offsets [lo, hi] em relação à linha central.
## Com w = 4: lo = -1, hi = 2 (células c-1 .. c+2).
func _offset_range() -> Vector2i:
	var lo := -((path_width - 1) / 2)
	var hi := lo + path_width - 1
	return Vector2i(lo, hi)


func _rasterize() -> void:
	_path_cells.clear()
	var off := _offset_range()
	for i in waypoints.size() - 1:
		var a := waypoints[i]
		var b := waypoints[i + 1]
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
		for y in range(maxi(rect_min.y, 0), mini(rect_max.y, grid_size.y - 1) + 1):
			for x in range(maxi(rect_min.x, 0), mini(rect_max.x, grid_size.x - 1) + 1):
				_path_cells[Vector2i(x, y)] = true


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size.x and cell.y < grid_size.y


func is_path_cell(cell: Vector2i) -> bool:
	return _path_cells.has(cell)


## Célula pode receber construção: dentro da grade e fora do corredor.
func is_buildable(cell: Vector2i) -> bool:
	return is_inside(cell) and not is_path_cell(cell)


func get_path_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell: Vector2i in _path_cells:
		cells.append(cell)
	return cells


func get_entrance() -> Vector2i:
	return waypoints[0]


func get_exit() -> Vector2i:
	return waypoints[waypoints.size() - 1]
