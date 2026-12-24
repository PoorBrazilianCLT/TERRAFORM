## Visual comum da interface: molduras metálicas com cantos chanfrados, geradas em código.
class_name UiStyle
extends RefCounted

const EDGE := Color(0.30, 0.86, 0.95)
const TEXT := Color(0.90, 0.97, 1.0)

static var _theme: Theme
static var _boxes := {}
static var _metal: Image


## Moldura de metal: textura fotográfica (CC0), chanfro com luz e sombra, filete
## luminoso e rebites nos cantos. As laterais repetem a textura ao esticar.
static func frame(top: Color, bottom: Color, edge: Color, margin := 10.0) -> StyleBoxTexture:
	var key := "%s%s%s%s" % [top, bottom, edge, margin]
	if not _boxes.has(key):
		const S := 160
		const CUT := 13
		const M := 22
		# Botões usam aro fino e sem rebites, para sobrar espaço ao texto.
		var big := margin >= 12.0
		var rim_end := 7 if big else 4
		var metal := _metal_image()
		var image := Image.create_empty(S, S, false, Image.FORMAT_RGBA8)
		for y in S:
			for x in S:
				var dx := mini(x, S - 1 - x)
				var dy := mini(y, S - 1 - y)
				var d := mini(mini(dx, dy), dx + dy - CUT)
				if d < 0:
					continue
				var grain := metal.get_pixel(x % metal.get_width(), y % metal.get_height()).get_luminance()
				var color := top.lerp(bottom, smoothstep(0.0, 1.0, float(y) / (S - 1)))
				var shade := 1.0 + (grain - 0.62) * 1.5
				color = Color(color.r * shade, color.g * shade, color.b * shade, color.a)
				# Lado de cima e da esquerda recebem luz; os outros ficam na sombra.
				var lit := y < S / 2 if dy <= dx else x < S / 2
				if d < 2:
					color = Color(0.01, 0.02, 0.03, 0.95)
				elif d < rim_end:
					# Aro de metal polido.
					var rim := Color(0.34, 0.39, 0.44).lerp(edge, 0.18) * (0.5 + grain)
					rim = rim.lightened(0.28) if lit else rim.darkened(0.45)
					color = Color(rim.r, rim.g, rim.b, 0.98)
				elif d < rim_end + 2:
					color = Color(0.0, 0.01, 0.02, 0.9)
				elif d < rim_end + 4:
					color = color.lerp(edge, 0.55 if d == rim_end + 2 else 0.22)
				elif d < rim_end + 8:
					color = color.darkened(0.22 * (1.0 - (d - rim_end - 3) / 5.0))
				image.set_pixel(x, y, color)
		for corner in [Vector2(14, 14), Vector2(S - 15, 14), Vector2(14, S - 15), Vector2(S - 15, S - 15)] if big else []:
			for oy in range(-4, 5):
				for ox in range(-4, 5):
					var off := Vector2(ox, oy)
					if off.length() <= 3.6:
						var light := clampf(0.5 - (off.x + off.y) / 7.0, 0.0, 1.0)
						image.set_pixelv(Vector2i(corner + off), Color(0.12, 0.14, 0.17).lerp(Color(0.85, 0.9, 0.95), light))
		var box := StyleBoxTexture.new()
		box.texture = ImageTexture.create_from_image(image)
		box.set_texture_margin_all(M)
		box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		box.set_content_margin_all(maxf(margin, 8.0))
		if not big:
			box.content_margin_left = 14.0
			box.content_margin_right = 14.0
		_boxes[key] = box
	return _boxes[key]


static func _metal_image() -> Image:
	if _metal == null:
		_metal = (load("res://art/ui/metal.png") as Texture2D).get_image()
		if _metal.is_compressed():
			_metal.decompress()
	return _metal


static func panel() -> StyleBoxTexture:
	return frame(Color(0.13, 0.18, 0.22, 0.95), Color(0.05, 0.07, 0.10, 0.96), EDGE.darkened(0.15), 15.0)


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
