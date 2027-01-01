## Tela inicial: escolha do planeta (modelo em referencias/fases). Só o planeta 1 está disponível.
extends Control

## A tela é montada nas medidas do modelo; a janela escala para o aparelho.
const DESIGN := Vector2i(2000, 1125)
const GAME_DESIGN := Vector2i(1280, 720)
const GAME_SCENE := "res://scenes/main/main.tscn"
const MAP := preload("res://data/map/planet_01_map.tres")
const DIFFICULTY_COLOR := {"EXTREMO": Color(1.0, 0.45, 0.36)}

## ore/generic dos planetas sem mapa vêm do modelo; o planeta 1 usa o mapa real. scene vazia = indisponível.
const PLANETS: Array[Dictionary] = [
	{"id": "veridia", "name": "VERIDIA", "biome": "Floresta Temperada", "level": "FÁCIL", "color": Color(0.45, 0.90, 0.45), "scene": GAME_SCENE},
	{"id": "kharak", "name": "KHARAK", "biome": "Deserto Árido", "level": "MÉDIO", "color": Color(0.95, 0.70, 0.35), "ore": 6, "generic": 2},
	{"id": "krios", "name": "KRIOS", "biome": "Tundra Congelada", "level": "MÉDIO", "color": Color(0.50, 0.80, 1.0), "ore": 3, "generic": 4},
	{"id": "ignis", "name": "IGNIS", "biome": "Mundo Vulcânico", "level": "DIFÍCIL", "color": Color(1.0, 0.45, 0.36), "ore": 6, "generic": 3},
	{"id": "sporos", "name": "SPOROS", "biome": "Pântano Alienígena", "level": "MÉDIO", "color": Color(0.75, 0.55, 1.0), "ore": 2, "generic": 6},
	{"id": "pelagos", "name": "PELAGOS", "biome": "Arquipélago Oceânico", "level": "FÁCIL", "color": Color(0.35, 0.85, 0.95), "ore": 2, "generic": 5},
	{"id": "prismia", "name": "PRISMIA", "biome": "Cânions de Cristal", "level": "DIFÍCIL", "color": Color(0.95, 0.55, 0.90), "ore": 7, "generic": 2},
	{"id": "miasma", "name": "MIASMA", "biome": "Pântano Corrosivo", "level": "EXTREMO", "color": Color(0.80, 0.90, 0.40), "ore": 5, "generic": 4},
	{"id": "stratos", "name": "STRATOS", "biome": "Planalto das Nuvens", "level": "MÉDIO", "color": Color(0.95, 0.88, 0.55), "ore": 2, "generic": 6},
	{"id": "noxis", "name": "NOXIS", "biome": "Estepes de Obsidiana", "level": "EXTREMO", "color": Color(1.0, 0.45, 0.36), "ore": 5, "generic": 2},
]

var audio: GameAudio
var buttons: Array[Button] = []
var cards: Array[SciFiPanel] = []
var selected := 0
var _pulse: Tween
var _leaving := false


func _ready() -> void:
	get_window().content_scale_size = DESIGN
	audio = GameAudio.new()
	audio.music_track = "planets"
	add_child(audio)
	var back := ColorRect.new()
	back.color = Color(0.035, 0.07, 0.11)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var page := Control.new()
	page.custom_minimum_size = Vector2(DESIGN)
	page.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	add_child(page)
	_label(page, "SELEÇÃO DE PLANETA", Rect2(500, 8, 1000, 52), 44, UiStyle.TEXT, true)
	_label(page, "ESCOLHA O DESTINO DA COLÔNIA — 10 ECOSSISTEMAS DISPONÍVEIS", Rect2(500, 66, 1000, 28), 20, UiStyle.EDGE)
	var line := ColorRect.new()
	line.color = Color(UiStyle.EDGE, 0.5)
	line.position = Vector2(60, 118)
	line.size = Vector2(1880, 2)
	page.add_child(line)
	_toggle(page, "Música", Rect2(1560, 30, 180, 62), func(): audio.toggle_music(), func(): return audio.music_on)
	_toggle(page, "Sons", Rect2(1760, 30, 180, 62), func(): audio.toggle_effects(), func(): return audio.effects_on)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.position = Vector2(62, 150)
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	page.add_child(grid)
	for i in PLANETS.size():
		_card(grid, i)
	_highlight(selected, UiStyle.EDGE)


func _card(grid: GridContainer, i: int) -> void:
	var data := PLANETS[i]
	var open: bool = data.has("scene")
	var card := SciFiPanel.new()
	card.custom_minimum_size = Vector2(364, 466)
	card.pivot_offset = card.custom_minimum_size / 2.0
	_rest(card)
	card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			select(i))
	card.mouse_entered.connect(_hover.bind(i, true))
	card.mouse_exited.connect(_hover.bind(i, false))
	grid.add_child(card)
	cards.append(card)
	_label(card, "%02d - %s" % [i + 1, data.name], Rect2(0, 8, 364, 40), 32, UiStyle.TEXT, true)
	var level_color: Color = DIFFICULTY_COLOR.get(data.level, data.color)
	_label(card, "%s (%s)" % [data.biome, data.level], Rect2(0, 50, 364, 26), 19, level_color)
	_picture(card, data.id, Rect2(24, 80, 316, 136))
	var ore: int = data.get("ore", MAP.ore_points.size())
	var generic: int = data.get("generic", MAP.biomass_points.size())
	_label(card, "GENÉRICOS: %d   |   MINÉRIO: %d" % [generic, ore], Rect2(0, 222, 364, 26), 18, UiStyle.TEXT)
	_picture(card, data.id + "_mapa", Rect2(28, 254, 308, 150))
	var button := Button.new()
	button.text = "SELECIONAR"
	button.position = Vector2(72, 408)
	button.size = Vector2(220, 48)
	button.theme = null
	button.add_theme_font_size_override("font_size", 22)
	UiStyle.paint_button(button, UiStyle.EDGE)
	button.add_theme_stylebox_override("pressed", UiStyle.sunk(UiStyle.frame(Color(0.40, 0.30, 0.08), Color(0.25, 0.18, 0.05), UiStyle.GOLD)))
	button.add_theme_stylebox_override("disabled", UiStyle.frame(Color(0.10, 0.12, 0.15), Color(0.07, 0.09, 0.12), Color(0.30, 0.36, 0.42)))
	button.disabled = not open
	# Bloqueado: o toque passa para o cartão, que responde com o som de recusa.
	button.mouse_filter = Control.MOUSE_FILTER_PASS if open else Control.MOUSE_FILTER_IGNORE
	button.pressed.connect(select.bind(i))
	card.add_child(button)
	buttons.append(button)


## Planeta escolhido: toca o som e abre a fase; indisponível só toca a recusa.
func select(i: int) -> void:
	if _leaving:
		return
	var data := PLANETS[i]
	if not data.has("scene"):
		audio.play("locked")
		return
	_leaving = true
	var previous := cards[selected]
	selected = i
	_rest(previous)
	_highlight(i, UiStyle.GOLD)
	audio.play("select")
	# Espera o som: a troca de cena o cortaria.
	await get_tree().create_timer(0.45).timeout
	get_window().content_scale_size = GAME_DESIGN
	get_tree().change_scene_to_file(data.scene)


func _rest(card: SciFiPanel) -> void:
	card.border_color = Color(UiStyle.EDGE, 0.35)
	card.glow_strength = 0.4
	card.scale = Vector2.ONE


## Card escolhido: borda acesa e brilho pulsando sem parar.
func _highlight(i: int, color: Color) -> void:
	if _pulse != null:
		_pulse.kill()
	var card := cards[i]
	card.border_color = Color(color, 0.95)
	card.glow_strength = 0.8
	_pulse = card.create_tween().set_loops()
	_pulse.tween_property(card, "glow_strength", 1.4, 0.9).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(card, "glow_strength", 0.8, 0.9).set_trans(Tween.TRANS_SINE)


func _hover(i: int, inside: bool) -> void:
	var card := cards[i]
	var tween := card.create_tween().set_parallel()
	tween.tween_property(card, "scale", Vector2.ONE * (1.025 if inside else 1.0), 0.15)
	if i == selected:
		return
	tween.tween_property(card, "glow_strength", 1.2 if inside else 0.4, 0.15)
	tween.tween_property(card, "border_color", Color(UiStyle.EDGE, 0.95 if inside else 0.35), 0.15)


func _toggle(page: Control, text: String, area: Rect2, action: Callable, state: Callable) -> void:
	var button := Button.new()
	button.position = area.position
	button.size = area.size
	button.add_theme_font_size_override("font_size", 24)
	button.text = text
	var refresh := func():
		var on: bool = state.call()
		var box := UiStyle.frame(Color(0.06, 0.24, 0.26), Color(0.04, 0.17, 0.20), Color(0.18, 0.90, 0.78)) if on \
			else UiStyle.frame(Color(0.10, 0.12, 0.15), Color(0.07, 0.09, 0.12), Color(0.30, 0.34, 0.38))
		for style in ["normal", "hover", "pressed"]:
			button.add_theme_stylebox_override(style, UiStyle.sunk(box) if style == "pressed" else box)
		button.queue_redraw()
	button.draw.connect(func():
		button.draw_circle(Vector2(26, button.size.y / 2.0), 7.0, Color(0.18, 0.90, 0.78) if state.call() else Color(0.30, 0.34, 0.38), true, -1.0, true))
	button.pressed.connect(func():
		action.call()
		refresh.call())
	refresh.call()
	page.add_child(button)


func _label(parent: Control, text: String, area: Rect2, font_size: int, color: Color, strong := false) -> void:
	var label := Label.new()
	label.text = text
	label.position = area.position
	label.size = area.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if strong:
		label.add_theme_font_override("font", UiStyle.bold())
	parent.add_child(label)


func _picture(parent: Control, id: String, area: Rect2) -> void:
	var picture := TextureRect.new()
	picture.texture = load("res://art/ui/planets/%s.png" % id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = area.position
	picture.size = area.size
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)
