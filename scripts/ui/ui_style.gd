## Visual comum da interface: painéis escuros com borda neon, gerados em código.
class_name UiStyle
extends RefCounted

const EDGE := Color("38bdf8")
const GOLD := Color("facc15")
const BIOMASS := Color("22c55e")
const ORE := Color("3b82f6")
const ALERT := Color("f87171")
const TEXT := Color(0.90, 0.97, 1.0)

static var _theme: Theme
static var _bold: FontVariation
static var _boxes := {}
static var _icons := {}


## Moldura chanfrada (PanelBox) nas cores pedidas; usada em botões e caixas pequenas.
static func frame(top: Color, bottom: Color, edge: Color, margin := 10.0) -> PanelBox:
	var key := "%s%s%s%s" % [top, bottom, edge, margin]
	if not _boxes.has(key):
		_boxes[key] = make_box(top.lerp(bottom, 0.5), edge, margin)
	return _boxes[key]


static func make_box(bg: Color, edge: Color, margin := 10.0) -> PanelBox:
	var box := PanelBox.new()
	box.bg = bg
	box.edge = edge
	box.chamfer = 8.0
	box.glow = 0.6
	box.inner = false
	box.set_content_margin_all(maxf(margin, 8.0))
	if margin < 12.0:
		box.content_margin_left = 14.0
		box.content_margin_right = 14.0
	return box


static func resource_color(resource: String) -> Color:
	return {"biomass": BIOMASS, "energy": GOLD, "ore": ORE}[resource]


## Botão pressionado: o mesmo visual, 1 px abaixo.
static func sunk(box: PanelBox) -> PanelBox:
	var down := box.duplicate() as PanelBox
	for property in ["chamfer", "bg", "edge", "glow", "inner"]:
		down.set(property, box.get(property))
	down.press = 1.0
	down.content_margin_top += 1.0
	down.content_margin_bottom -= 1.0
	return down


## Ícone de art/ui/icons.
static func icon(name: String) -> Texture2D:
	# Guardado aqui: sem referência, a textura seria liberada antes do quadro ser desenhado.
	if not _icons.has(name):
		_icons[name] = load("res://art/ui/icons/%s.svg" % name)
	return _icons[name]


static func panel() -> StyleBox:
	if not _boxes.has("panel"):
		_boxes["panel"] = PanelBox.new()
	return _boxes["panel"]


## Fonte em negrito, sem arquivo novo: engrossa a fonte padrão.
static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold


## Título em forma de aba, em maiúsculas.
static func tab_title(label: Label, color := Color(0.85, 0.97, 1.0)) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.07, 0.24, 0.34, 0.95)
	box.border_color = EDGE.darkened(0.25)
	box.border_width_bottom = 2
	box.corner_radius_top_right = 12
	box.corner_radius_bottom_right = 12
	box.corner_detail = 1
	box.content_margin_left = 8.0
	box.content_margin_right = 18.0
	box.content_margin_top = 1.0
	box.content_margin_bottom = 2.0
	label.add_theme_stylebox_override("normal", box)
	label.add_theme_font_override("font", bold())
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", color)
	label.uppercase = true
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN


## Botão colorido (ciano, dourado, vermelho).
static func paint_button(button: Button, color: Color) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var lit := 0.0 if state == "normal" else 0.15
		var box := frame(color.darkened(0.68 - lit), color.darkened(0.8 - lit), color.lightened(lit * 2.0))
		button.add_theme_stylebox_override(state, sunk(box) if state.ends_with("pressed") else box)
	button.add_theme_font_override("font", bold())


static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.set_stylebox("normal", "Button", frame(Color(0.18, 0.34, 0.43), Color(0.07, 0.15, 0.22), EDGE.darkened(0.35)))
	_theme.set_stylebox("hover", "Button", frame(Color(0.24, 0.45, 0.55), Color(0.09, 0.20, 0.29), EDGE))
	_theme.set_stylebox("pressed", "Button", sunk(frame(Color(0.08, 0.30, 0.36), Color(0.14, 0.55, 0.60), Color(0.75, 1.0, 1.0))))
	_theme.set_stylebox("hover_pressed", "Button", sunk(frame(Color(0.08, 0.30, 0.36), Color(0.14, 0.55, 0.60), Color(0.75, 1.0, 1.0))))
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
