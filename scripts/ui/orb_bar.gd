## Barra de orbes já enviados à nave: três blocos (as metas), um tom por bloco, do claro ao escuro.
## Só desenha; quem informa o total é o painel.
class_name OrbBar
extends Control

var color := Color.WHITE
var goals := PackedInt32Array([100, 200, 300])
var sent := 0:
	set(value):
		if value != sent:
			sent = value
			queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(160, 30)


## Preenchimento de cada bloco, de 0 a 1. Função pura para teste.
static func fills(total: int, marks: PackedInt32Array) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var from := 0
	for mark in marks:
		result.append(clampf(float(total - from) / maxf(mark - from, 1.0), 0.0, 1.0))
		from = mark
	return result


func _draw() -> void:
	var shades: Array[Color] = [color.lightened(0.35), color, color.darkened(0.3)]
	var width := size.x / goals.size()
	var parts := fills(sent, goals)
	draw_rect(Rect2(0, 3, size.x, size.y - 6), Color(color.darkened(0.75), 0.9))
	for i in parts.size():
		if parts[i] > 0.0:
			draw_rect(Rect2(i * width, 3, width * parts[i], size.y - 6), shades[mini(i, 2)])
		draw_rect(Rect2((i + 1) * width - 2, 0, 2, size.y), Color(0.8, 0.86, 0.9, 0.8))
