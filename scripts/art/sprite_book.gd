## Carrega e desenha as imagens de art/sprites (geradas por tools/art/render_sprites.gd).
## Só apresentação. A posição informada é a do chão, no centro do modelo.
class_name SpriteBook
extends RefCounted

## Ponto do chão dentro de cada imagem, em pixels da imagem (iguais aos do gerador).
const ANCHORS := {"building": Vector2(170, 320), "turret": Vector2(170, 320), "creature": Vector2(100, 138), "prop": Vector2(115, 200)}
## A imagem tem o dobro da resolução do mundo.
const BASE_SCALE := 0.5

static var _cache := {}


static func texture(name: String) -> Texture2D:
	if not _cache.has(name):
		var path := "res://art/sprites/%s.png" % name
		_cache[name] = load(path) as Texture2D if ResourceLoader.exists(path) else null
		if _cache[name] == null:
			push_error("SpriteBook: imagem ausente: %s" % path)
	return _cache[name]


static func rect_for(name: String, ground: Vector2, scale := 1.0) -> Rect2:
	var tex := texture(name)
	if tex == null:
		return Rect2()
	var s := BASE_SCALE * scale
	return Rect2(ground - ANCHORS[name.get_slice("_", 0)] * s, tex.get_size() * s)


static func draw(canvas: CanvasItem, name: String, ground: Vector2, scale := 1.0, modulate := Color.WHITE) -> void:
	var tex := texture(name)
	if tex != null:
		canvas.draw_texture_rect(tex, rect_for(name, ground, scale), false, modulate)


## Mancha de luz suave (brilhos e sombras).
static func glow(canvas: CanvasItem, center: Vector2, radius: Vector2, color: Color) -> void:
	var tex := _soft_dot()
	canvas.draw_texture_rect(tex, Rect2(center - radius, radius * 2.0), false, color)


static func _soft_dot() -> Texture2D:
	if not _cache.has("_dot"):
		var gradient := Gradient.new()
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		var tex := GradientTexture2D.new()
		tex.gradient = gradient
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_cache["_dot"] = tex
	return _cache["_dot"]
