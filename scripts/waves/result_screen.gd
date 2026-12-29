## Tela final da fase: medalha, resumo dos envios e botão para jogar de novo. Só apresentação.
class_name ResultScreen
extends ColorRect

signal restart_pressed

const MEDAL_COLORS: Array[Color] = [Color(0.95, 0.62, 0.35), Color(0.82, 0.88, 0.96), Color(1.0, 0.82, 0.25)]

var title: Label
var details: Label
var restart_button: Button

var _medal := 0
var _time := 0.0
var _art: Control
var _bars: Array[Dictionary] = []


func show_result(medal: int, sent: Dictionary, balance: Dictionary, goals: PackedInt32Array, reason := "") -> void:
	_medal = medal
	color = Color(0.0, 0.02, 0.04, 0.82)
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = get_viewport_rect().size
	theme = UiStyle.theme()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var frame := PanelBox.new()
	frame.edge = MEDAL_COLORS[medal - 1] if medal > 0 else Color(0.85, 0.30, 0.28)
	frame.set_content_margin_all(22.0)
	panel.add_theme_stylebox_override("panel", frame)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	title = _label("Fase concluída: %s!" % WaveConfig.MEDALS[medal - 1] if medal > 0 else "Fase não concluída", 34)
	title.add_theme_font_override("font", UiStyle.bold())
	title.uppercase = true
	title.add_theme_color_override("font_color", MEDAL_COLORS[medal - 1] if medal > 0 else Color(1.0, 0.5, 0.45))
	box.add_child(title)
	_art = Control.new()
	_art.custom_minimum_size = Vector2(560, 190)
	_art.draw.connect(_draw_art)
	box.add_child(_art)
	if reason != "":
		box.add_child(_label(reason, 17))
	# A barra vai até o dobro do Ouro (ou além, se enviou mais), com um risco em cada meta.
	var top := goals[goals.size() - 1] * 2
	for resource: String in ConstructionManager.RESOURCES:
		top = maxi(top, sent[resource])
	for resource: String in ConstructionManager.RESOURCES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var name_label := _label(ConstructionConfig.RESOURCE_LABELS[resource].capitalize(), 17)
		name_label.custom_minimum_size = Vector2(90, 0)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(340, 18)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = top
		bar.draw.connect(func():
			for goal in goals:
				var x: float = bar.size.x * goal / top
				bar.draw_line(Vector2(x, 2), Vector2(x, bar.size.y - 2), Color(1, 1, 1, 0.6), 2.0))
		bar.show_percentage = false
		var fill := StyleBoxFlat.new()
		fill.bg_color = {"biomass": ConstructionArt.COLOR_BIOMASS, "energy": ConstructionArt.COLOR_ENERGY, "ore": ConstructionArt.COLOR_ORE}[resource]
		fill.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("fill", fill)
		var value := _label("0", 17)
		value.custom_minimum_size = Vector2(60, 0)
		var icon := TextureRect.new()
		icon.texture = UiStyle.icon(resource)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		value.add_theme_font_override("font", UiStyle.bold())
		value.add_theme_color_override("font_color", fill.bg_color.lightened(0.3))
		var check := _label("✔" if sent[resource] >= goals[goals.size() - 1] else "", 17)
		check.custom_minimum_size = Vector2(22, 0)
		check.add_theme_color_override("font_color", MEDAL_COLORS[2])
		for node in [icon, name_label, bar, value, check]:
			row.add_child(node)
		box.add_child(row)
		_bars.append({"bar": bar, "value": value, "sent": sent[resource]})
	var lines := PackedStringArray()
	if reason != "":
		lines.append(reason)
	lines.append("Metas por recurso: Bronze %d, Prata %d, Ouro %d" % [goals[0], goals[1], goals[2]])
	var goals_line := lines[lines.size() - 1]
	var balance_text := "Saldo da nave-mãe: " + ", ".join(PackedStringArray(ConstructionManager.RESOURCES.map(
		func(r: String) -> String: return "%s %d" % [ConstructionConfig.RESOURCE_LABELS[r], balance[r]])))
	lines.append(balance_text)
	if medal == 0:
		lines.append("Os orbes enviados nesta fase foram descartados.")
	details = _label(goals_line if medal > 0 else goals_line + "\n" + lines[lines.size() - 1], 15)
	# O texto completo (com o motivo) fica disponível para leitura e testes.
	details.tooltip_text = "\n".join(lines)
	box.add_child(details)
	var chips := HBoxContainer.new()
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("separation", 8)
	chips.add_child(_label("SALDO DA NAVE-MÃE", 15))
	for resource: String in ConstructionManager.RESOURCES:
		var tint: Color = {"biomass": ConstructionArt.COLOR_BIOMASS, "energy": ConstructionArt.COLOR_ENERGY, "ore": ConstructionArt.COLOR_ORE}[resource]
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiStyle.frame(Color(tint.darkened(0.75), 0.95), Color(tint.darkened(0.85), 0.95), tint.darkened(0.2), 4.0))
		chip.add_child(_label("%s: %d" % [ConstructionConfig.RESOURCE_LABELS[resource].capitalize(), balance[resource]], 15))
		chips.add_child(chip)
	box.add_child(chips)
	restart_button = Button.new()
	restart_button.text = "Jogar de novo"
	UiStyle.paint_button(restart_button, UiStyle.EDGE)
	restart_button.custom_minimum_size = Vector2(240, 58)
	restart_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	restart_button.add_theme_font_size_override("font_size", 20)
	restart_button.pressed.connect(func(): restart_pressed.emit())
	box.add_child(restart_button)
	set_process(true)


func _process(delta: float) -> void:
	if _art == null:
		return
	# A fase termina com o tempo parado (time_scale 0): a animação usa o tempo real do quadro.
	_time += 1.0 / maxf(Engine.get_frames_per_second(), 30.0)
	var t := clampf((_time - 0.3) / 1.6, 0.0, 1.0)
	for entry in _bars:
		var shown := roundi(entry.sent * t)
		entry.bar.value = shown
		entry.value.text = str(shown)
	_art.queue_redraw()


## Três medalhas; as conquistadas aparecem uma a uma, com raios de luz.
func _draw_art() -> void:
	var mid := _art.size * 0.5
	if _medal > 0:
		for i in 14:
			var a := TAU * i / 14.0 + _time * 0.25
			_art.draw_colored_polygon(PackedVector2Array([mid, mid + Vector2.from_angle(a - 0.07) * 150.0, mid + Vector2.from_angle(a + 0.07) * 150.0]),
				Color(MEDAL_COLORS[_medal - 1], 0.10))
		SpriteBook.glow(_art, mid, Vector2(170, 100), Color(MEDAL_COLORS[_medal - 1], 0.45))
	for i in 3:
		var earned := i < _medal
		var appear := clampf((_time - 0.35 * i) / 0.35, 0.0, 1.0)
		var pop := 1.0 + sin(appear * PI) * 0.35
		var tex := SpriteBook.texture("medal_%d" % (i + 1))
		if tex == null or appear <= 0.0:
			continue
		var side := (170.0 if i == _medal - 1 else 130.0) * pop
		var at := mid + Vector2((i - 1) * 170.0, 0)
		var tint := Color.WHITE if earned else Color(0.18, 0.21, 0.26, 0.85)
		var ribbon: Color = [Color(0.55, 0.30, 0.15), Color(0.20, 0.35, 0.75), Color(0.75, 0.15, 0.15)][i]
		for side_x: float in [-1.0, 1.0]:
			var top_at := at + Vector2(side_x * side * 0.24, -side * 0.55)
			_art.draw_line(top_at, at + Vector2(side_x * side * 0.05, -side * 0.18), ribbon * tint, side * 0.13, true)
		_art.draw_texture_rect(tex, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, tint)
	if _medal > 0:
		for i in 26:
			var t := fposmod(_time * 0.35 + i * 0.137, 1.0)
			var x := fposmod(i * 97.0, _art.size.x)
			SpriteBook.glow(_art, Vector2(x, t * _art.size.y), Vector2(5, 5), Color(MEDAL_COLORS[i % 3], 1.0 - t))


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
