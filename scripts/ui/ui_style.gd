## Visual comum da interface: painéis escuros com borda neon, gerados em código.
class_name UiStyle
extends RefCounted

const EDGE := Color(0.20, 0.80, 0.98)
const GOLD := Color(1.00, 0.76, 0.20)
const TEXT := Color(0.90, 0.97, 1.0)

static var _theme: Theme
static var _boxes := {}
static var _icons := {}


## Moldura no estilo da referência: fundo azul-escuro, filete neon com brilho e cantos chanfrados.
static func frame(top: Color, bottom: Color, edge: Color, margin := 10.0) -> StyleBoxFlat:
	var key := "%s%s%s%s" % [top, bottom, edge, margin]
	if not _boxes.has(key):
		var box := StyleBoxFlat.new()
		box.bg_color = top.lerp(bottom, 0.5)
		box.border_color = edge
		box.set_border_width_all(2)
		box.set_corner_radius_all(9)
		box.corner_detail = 1
		box.shadow_color = Color(edge, 0.28)
		box.shadow_size = 5
		box.set_content_margin_all(maxf(margin, 8.0))
		if margin < 12.0:
			box.content_margin_left = 14.0
			box.content_margin_right = 14.0
		_boxes[key] = box
	return _boxes[key]


## Ícone de art/ui/icons.
static func icon(name: String) -> Texture2D:
	# Guardado aqui: sem referência, a textura seria liberada antes do quadro ser desenhado.
	if not _icons.has(name):
		_icons[name] = load("res://art/ui/icons/%s.svg" % name)
	return _icons[name]


static func panel() -> StyleBoxFlat:
	return frame(Color(0.04, 0.11, 0.17, 0.94), Color(0.02, 0.05, 0.10, 0.94), EDGE.darkened(0.15), 12.0)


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
