## Moldura dos painéis: fundo azul-escuro, filete ciano e cantoneiras douradas.
class_name PanelBox
extends StyleBox

const CUT := 9.0
const CORNER := 20.0

var edge := Color(0.18, 0.72, 0.90)


func _init() -> void:
	content_margin_left = 14.0
	content_margin_right = 14.0
	content_margin_top = 10.0
	content_margin_bottom = 12.0


func _draw(item: RID, rect: Rect2) -> void:
	var a := rect.position
	var b := rect.end
	var shape := PackedVector2Array([
		a + Vector2(CUT, 0), Vector2(b.x - CUT, a.y), Vector2(b.x, a.y + CUT), b - Vector2(0, CUT),
		b - Vector2(CUT, 0), Vector2(a.x + CUT, b.y), Vector2(a.x, b.y - CUT), a + Vector2(0, CUT)])
	RenderingServer.canvas_item_add_polygon(item, shape, PackedColorArray([Color(0.02, 0.07, 0.12, 0.93)]))
	shape.append(shape[0])
	RenderingServer.canvas_item_add_polyline(item, shape, PackedColorArray([Color(edge, 0.25)]), 6.0, true)
	RenderingServer.canvas_item_add_polyline(item, shape, PackedColorArray([edge]), 1.5, true)
	for corner: Vector2 in [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]:
		var dx := Vector2(1 if corner.x == a.x else -1, 0)
		var dy := Vector2(0, 1 if corner.y == a.y else -1)
		var bracket := PackedVector2Array([corner + dx * CORNER, corner + dx * CUT, corner + dy * CUT, corner + dy * CORNER])
		RenderingServer.canvas_item_add_polyline(item, bracket, PackedColorArray([UiStyle.GOLD]), 3.0, true)
