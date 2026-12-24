## Câmera do mapa: zoom com roda do mouse e arraste com o botão esquerdo.
## Toque: com emulate_mouse_from_touch (padrão do Godot), o arraste com um dedo chega como
## arraste de mouse. Dois dedos aproximam e afastam (pinça).
class_name MapCamera
extends Camera2D

@export var config: MapConfig

var _dragging := false
var _bounds := Rect2()
## Dedos na tela: índice -> posição.
var _touches := {}


func _ready() -> void:
	if config == null:
		push_error("MapCamera: configuração ausente.")
		return
	enabled = true
	_bounds = IsoProjection.bounds_of_grid(config.grid_size, Vector2(config.tile_size))
	zoom = Vector2.ONE * config.initial_zoom
	position = IsoProjection.grid_center_screen(config.grid_size, Vector2(config.tile_size))
	_apply_clamp()


## Os dedos são acompanhados antes dos painéis, para nenhum ficar "preso" ao soltar sobre um botão.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_touches[touch.index] = touch.position
		else:
			_touches.erase(touch.index)


func _unhandled_input(event: InputEvent) -> void:
	if config == null:
		return
	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _touches.has(drag.index):
			var before := _pinch_distance()
			_touches[drag.index] = drag.position
			var after := _pinch_distance()
			if before > 0.0 and after > 0.0:
				set_zoom_level(zoom.x * after / before)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_WHEEL_UP and button.pressed:
			set_zoom_level(zoom.x * config.zoom_step)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN and button.pressed:
			set_zoom_level(zoom.x / config.zoom_step)
		elif button.button_index == MOUSE_BUTTON_LEFT:
			_dragging = button.pressed
	elif event is InputEventMouseMotion and _dragging and _touches.size() < 2:
		var motion := event as InputEventMouseMotion
		position -= motion.relative / zoom.x
		_apply_clamp()


## Distância entre os dois primeiros dedos; 0 se houver menos de dois.
func _pinch_distance() -> float:
	if _touches.size() < 2:
		return 0.0
	var points: Array = _touches.values()
	return (points[0] as Vector2).distance_to(points[1])


func set_zoom_level(value: float) -> void:
	if config == null:
		return
	zoom = Vector2.ONE * clamp_zoom(value, config.zoom_min, config.zoom_max)
	_apply_clamp()


func _apply_clamp() -> void:
	position = clamp_camera_position(position, _bounds, get_viewport_rect().size, zoom.x)


## Limita o zoom ao intervalo permitido.
static func clamp_zoom(value: float, zoom_min: float, zoom_max: float) -> float:
	return clampf(value, zoom_min, zoom_max)


## Mantém a câmera sobre o mapa. Se a área visível for maior que o mapa, centraliza.
static func clamp_camera_position(target: Vector2, bounds: Rect2, view_size: Vector2, zoom_value: float) -> Vector2:
	var half_view := view_size / (2.0 * zoom_value)
	var result := target
	if bounds.size.x <= half_view.x * 2.0:
		result.x = bounds.get_center().x
	else:
		result.x = clampf(target.x, bounds.position.x + half_view.x, bounds.end.x - half_view.x)
	if bounds.size.y <= half_view.y * 2.0:
		result.y = bounds.get_center().y
	else:
		result.y = clampf(target.y, bounds.position.y + half_view.y, bounds.end.y - half_view.y)
	return result
