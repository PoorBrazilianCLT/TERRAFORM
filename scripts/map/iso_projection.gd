## Conversão centralizada entre coordenadas de grade (lógica, inteiras) e de tela (isométricas).
## A célula (i, j) tem centro em grid_to_screen((i, j)); seu losango se estende metade de
## tile_size em cada direção. A origem (0,0) fica no vértice superior do losango de (0,0).
class_name IsoProjection
extends RefCounted


static func grid_to_screen(cell: Vector2, tile_size: Vector2) -> Vector2:
	var half := tile_size * 0.5
	return Vector2((cell.x - cell.y) * half.x, (cell.x + cell.y) * half.y)


## Coordenada de grade fracionária (sem arredondar) do ponto de tela.
static func screen_to_grid_f(point: Vector2, tile_size: Vector2) -> Vector2:
	var half := tile_size * 0.5
	var u := (point.x / half.x + point.y / half.y) * 0.5
	var v := (point.y / half.y - point.x / half.x) * 0.5
	return Vector2(u, v)


## Retorna a célula de grade cujo losango contém o ponto de tela.
static func screen_to_grid(point: Vector2, tile_size: Vector2) -> Vector2i:
	var g := screen_to_grid_f(point, tile_size)
	return Vector2i(roundi(g.x), roundi(g.y))


## Retângulo, em tela, que envolve todos os losangos da grade.
static func bounds_of_grid(grid_size: Vector2i, tile_size: Vector2) -> Rect2:
	var lo := Vector2(-0.5, -0.5)
	var hi := Vector2(grid_size.x - 0.5, grid_size.y - 0.5)
	var corners := [
		grid_to_screen(lo, tile_size),
		grid_to_screen(Vector2(hi.x, lo.y), tile_size),
		grid_to_screen(Vector2(lo.x, hi.y), tile_size),
		grid_to_screen(hi, tile_size),
	]
	var min_p: Vector2 = corners[0]
	var max_p: Vector2 = corners[0]
	for p: Vector2 in corners:
		min_p = min_p.min(p)
		max_p = max_p.max(p)
	return Rect2(min_p, max_p - min_p)


## Centro, em tela, da grade inteira.
static func grid_center_screen(grid_size: Vector2i, tile_size: Vector2) -> Vector2:
	return grid_to_screen(Vector2(grid_size) * 0.5 - Vector2(0.5, 0.5), tile_size)
