## Fundo chanfrado como nó, para cards com brilho animado.
class_name SciFiPanel
extends Control

var box := PanelBox.new()
@export var chamfer := 12.0:
	set(value):
		chamfer = value
		box.chamfer = value
		queue_redraw()
@export var bg_color := Color(0.03, 0.07, 0.12, 0.86):
	set(value):
		bg_color = value
		box.bg = value
		queue_redraw()
@export var border_color := Color(0.22, 0.74, 0.97, 0.95):
	set(value):
		border_color = value
		box.edge = value
		queue_redraw()
@export var border_width := 2.0:
	set(value):
		border_width = value
		box.border_width = value
		queue_redraw()
@export var glow_strength := 1.0:
	set(value):
		glow_strength = value
		box.glow = value
		queue_redraw()
@export var show_inner_line := true:
	set(value):
		show_inner_line = value
		box.inner = value
		queue_redraw()


func _init() -> void:
	box.bg = bg_color


func _draw() -> void:
	box.draw(get_canvas_item(), Rect2(Vector2.ZERO, size))
