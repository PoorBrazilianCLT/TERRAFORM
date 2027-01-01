## Barra chanfrada com brilho e riscos nas metas (Bronze, Prata e Ouro).
class_name SciFiProgressBar
extends Control

@export var progress := 0.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()
@export var fill_color := Color.WHITE:
	set(value):
		fill_color = value
		queue_redraw()
@export var milestones: Array[float] = [0.33, 0.66, 1.0]:
	set(value):
		milestones = value
		queue_redraw()

var _target := 0.0
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(160, 14)


## Muda o valor com animação; repetir o mesmo valor não reinicia.
func animate_to(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if is_equal_approx(value, _target):
		return
	_target = value
	if not is_inside_tree():
		progress = value
		return
	if _tween != null:
		_tween.kill()
	# Anda mesmo com o jogo pausado (time_scale 0).
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "progress", value, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	draw_colored_polygon(PanelBox.shape(Rect2(Vector2.ZERO, size), 4.0), Color(0.05, 0.09, 0.14, 0.95))
	# Contorno na cor do recurso: a barra vazia continua visível sobre o painel escuro.
	var outline := PanelBox.shape(Rect2(Vector2.ZERO, size), 4.0)
	outline.append(outline[0])
	draw_polyline(outline, Color(fill_color, 0.45), 1.0, true)
	var width := size.x * progress
	if width >= 1.0:
		var fill := Rect2(0, 0, width, size.y)
		# Com menos de 8 px o polígono chanfrado se cruzaria.
		if width >= 8.0:
			draw_colored_polygon(PanelBox.shape(fill, 4.0), fill_color)
		else:
			draw_rect(fill, fill_color)
		draw_rect(Rect2(2, 1, maxf(width - 4.0, 0.0), size.y * 0.45), Color(1, 1, 1, 0.22))
		draw_rect(Rect2(maxf(width - 4.0, 0.0), 1, minf(4.0, width), size.y - 2), Color(1, 1, 1, 0.65))
	for mark in milestones:
		var x := minf(size.x * mark, size.x - 1.0)
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0.85, 0.92, 1.0, 0.75), 1.5)
