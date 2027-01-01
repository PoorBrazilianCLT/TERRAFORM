## Fundo chanfrado como nó, para cards com brilho animado.
class_name SciFiPanel
extends Control

var box := PanelBox.new()
var glow_strength := 1.0:
	set(value):
		glow_strength = value
		box.glow = value
		queue_redraw()
var border_color := Color(0.22, 0.74, 0.97, 0.95):
	set(value):
		border_color = value
		box.edge = value
		queue_redraw()


func _init() -> void:
	box.bg = Color(0.03, 0.07, 0.12, 0.86)


func _draw() -> void:
	box.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
