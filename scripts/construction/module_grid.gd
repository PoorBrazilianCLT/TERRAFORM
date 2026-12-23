## Grade modular de construção: cada módulo é uma área exata de size × size blocos (4 × 4 no GDD).
## A célula (i, j) tem centro em (i, j) e ocupa [i − 0,5; i + 0,5]; as linhas divisórias ficam nas bordas
## entre módulos, em k·size − 0,5. Lógica pura (sem nós), sem números de balanceamento.
class_name ModuleGrid
extends RefCounted


## Verdadeiro se a célula é o canto de um módulo.
static func is_aligned(cell: Vector2i, size: int) -> bool:
	return size > 0 and posmod(cell.x, size) == 0 and posmod(cell.y, size) == 0


## Módulo (coluna, linha) que contém a célula.
static func module_of(cell: Vector2i, size: int) -> Vector2i:
	return Vector2i(floori(float(cell.x) / size), floori(float(cell.y) / size))


## Célula do canto superior esquerdo do módulo.
static func origin_of(module: Vector2i, size: int) -> Vector2i:
	return module * size


## Verdadeiro se a posição fracionária da grade está a menos de `tolerance` células de uma linha divisória.
static func is_on_divider(grid_pos: Vector2, size: int, tolerance: float) -> bool:
	if size <= 0:
		return false
	for v in [grid_pos.x, grid_pos.y]:
		var local := fposmod(v + 0.5, float(size))  # 0 na borda de um módulo
		if minf(local, size - local) < tolerance:
			return true
	return false
