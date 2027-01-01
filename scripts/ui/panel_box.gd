## Moldura sci-fi: cantos chanfrados em 45°, borda com brilho em camadas e filete interno.
## É o StyleBox de painéis e botões; o SciFiPanel usa o mesmo desenho.
class_name PanelBox
extends StyleBox

var chamfer := 12.0
var bg := Color(0.03, 0.07, 0.12, 0.80)
var edge := Color(0.22, 0.74, 0.97, 0.95)
var border_width := 2.0
var glow := 1.0
var inner := true
## Recuo do botão pressionado, em pixels.
var press := 0.0


func _init() -> void:
	content_margin_left = 14.0
	content_margin_right = 14.0
	content_margin_top = 12.0
	content_margin_bottom = 12.0


static func shape(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	var c := minf(cut, minf(rect.size.x, rect.size.y) * 0.25)
	return PackedVector2Array([
		a + Vector2(c, 0), Vector2(b.x - c, a.y), Vector2(b.x, a.y + c), b - Vector2(0, c),
		b - Vector2(c, 0), Vector2(a.x + c, b.y), Vector2(a.x, b.y - c), a + Vector2(0, c)])


func _draw(item: RID, rect: Rect2) -> void:
	rect.position.y += press
	var points := shape(rect, chamfer)
	RenderingServer.canvas_item_add_polygon(item, points, PackedColorArray([bg]))
	points.append(points[0])
	for layer: Vector2 in [Vector2(6.0, 0.10), Vector2(3.0, 0.24)]:
		RenderingServer.canvas_item_add_polyline(item, points,
			PackedColorArray([Color(edge, layer.y * glow)]), border_width + layer.x, true)
	RenderingServer.canvas_item_add_polyline(item, points, PackedColorArray([edge]), border_width, true)
	if inner and rect.size.x > 24.0 and rect.size.y > 24.0:
		var line := shape(rect.grow(-4.0), maxf(2.0, chamfer - 2.8))
		line.append(line[0])
		RenderingServer.canvas_item_add_polyline(item, line, PackedColorArray([Color(edge, 0.30)]), 1.0, true)
