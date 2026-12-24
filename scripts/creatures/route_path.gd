## Rota medida em blocos: converte a distância percorrida em posição na grade. Lógica pura.
class_name RoutePath
extends RefCounted

var length: float = 0.0

var _points: Array[Vector2] = []
var _starts: Array[float] = []  # distância acumulada até cada ponto


static func create(waypoints: Array[Vector2i]) -> RoutePath:
	if waypoints.size() < 2:
		push_error("RoutePath: a rota precisa de ao menos 2 pontos.")
		return null
	var route := RoutePath.new()
	for wp in waypoints:
		var p := Vector2(wp)
		if not route._points.is_empty():
			route.length += route._points[-1].distance_to(p)
		route._points.append(p)
		route._starts.append(route.length)
	return route


## Posição na grade após percorrer a distância. Fora da rota, fica na ponta mais próxima.
func position_at(distance: float) -> Vector2:
	var i := _segment_at(distance)
	var segment := _starts[i + 1] - _starts[i]
	if segment <= 0.0:
		return _points[i]
	return _points[i].lerp(_points[i + 1], clampf((distance - _starts[i]) / segment, 0.0, 1.0))


## Direção do movimento na grade (vetor unitário).
func direction_at(distance: float) -> Vector2:
	var i := _segment_at(distance)
	return (_points[i + 1] - _points[i]).normalized()


## Distância percorrida até o ponto da rota mais próximo da posição dada. Empate: o primeiro da rota.
func nearest_distance(point: Vector2) -> float:
	var best := 0.0
	var best_gap := INF
	for i in _points.size() - 1:
		var on_route := Geometry2D.get_closest_point_to_segment(point, _points[i], _points[i + 1])
		var gap := on_route.distance_to(point)
		if gap < best_gap - 0.0001:
			best_gap = gap
			best = _starts[i] + _points[i].distance_to(on_route)
	return best


func _segment_at(distance: float) -> int:
	for i in range(1, _starts.size() - 1):
		if distance < _starts[i]:
			return i - 1
	return _starts.size() - 2
