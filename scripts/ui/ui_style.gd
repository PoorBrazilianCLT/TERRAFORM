## Visual comum da interface: molduras metálicas com cantos chanfrados, geradas em código.
class_name UiStyle
extends RefCounted

const EDGE := Color(0.30, 0.86, 0.95)
const TEXT := Color(0.90, 0.97, 1.0)

static var _theme: Theme
static var _boxes := {}


## Moldura: degradê vertical, borda luminosa, cantos cortados e brilho no topo.
static func frame(top: Color, bottom: Color, edge: Color, margin := 10.0) -> StyleBoxTexture:
	var key := "%s%s%s%s" % [top, bottom, edge, margin]
	if not _boxes.has(key):
		const S := 64
		const CUT := 12
		var image := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
		for y in S:
			for x in S:
				var dx := mini(x, S - 1 - x)
				var dy := mini(y, S - 1 - y)
				# Distância até a borda, contando o chanfro.
				var d := mini(mini(dx, dy), dx + dy - CUT)
				if d < 0:
					continue
				var color := top.lerp(bottom, float(y) / (S - 1))
				if d < 2:
					color = edge
				elif d < 4:
					color = color.darkened(0.6)
				elif d == 4:
					color = color.lerp(edge, 0.22)
				if y >= 5 and y <= 7 and d >= 5:
					color = color.lerp(Color(1, 1, 1, color.a), 0.07)
				image.set_pixel(x, y, color)
		var box := StyleBoxTexture.new()
		box.texture = ImageTexture.create_from_image(image)
		box.set_texture_margin_all(16)
		box.set_content_margin_all(margin)
		_boxes[key] = box
	return _boxes[key]


static func panel() -> StyleBoxTexture:
	return frame(Color(0.10, 0.19, 0.25, 0.93), Color(0.02, 0.05, 0.09, 0.95), EDGE.darkened(0.15), 12.0)


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.set_stylebox("normal", "Button", frame(Color(0.18, 0.34, 0.43), Color(0.07, 0.15, 0.22), EDGE.darkened(0.35)))
	_theme.set_stylebox("hover", "Button", frame(Color(0.24, 0.45, 0.55), Color(0.09, 0.20, 0.29), EDGE))
	_theme.set_stylebox("pressed", "Button", frame(Color(0.08, 0.30, 0.36), Color(0.14, 0.55, 0.60), Color(0.75, 1.0, 1.0)))
	_theme.set_stylebox("hover_pressed", "Button", frame(Color(0.08, 0.30, 0.36), Color(0.14, 0.55, 0.60), Color(0.75, 1.0, 1.0)))
	_theme.set_stylebox("disabled", "Button", frame(Color(0.12, 0.14, 0.17, 0.92), Color(0.06, 0.07, 0.09, 0.92), Color(0.30, 0.34, 0.38)))
	_theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	_theme.set_color("font_color", "Button", TEXT)
	_theme.set_color("font_disabled_color", "Button", Color(0.55, 0.62, 0.68))
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.55)
	back.set_corner_radius_all(4)
	_theme.set_stylebox("background", "ProgressBar", back)
	var fill := StyleBoxFlat.new()
	fill.bg_color = EDGE
	fill.set_corner_radius_all(4)
	_theme.set_stylebox("fill", "ProgressBar", fill)
	_theme.set_stylebox("panel", "PanelContainer", panel())
	return _theme
