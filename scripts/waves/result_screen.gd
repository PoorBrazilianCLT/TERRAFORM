## Tela final da fase: medalha, resumo dos envios e botão para jogar de novo. Só apresentação.
class_name ResultScreen
extends ColorRect

signal restart_pressed
signal planets_pressed

const RIBBONS: Array[Color] = [Color(0.55, 0.30, 0.14), Color(0.13, 0.30, 0.70), Color(0.72, 0.12, 0.12)]
const MEDAL_COLORS: Array[Color] = [Color(0.86, 0.50, 0.28), Color(0.82, 0.88, 0.96), Color(1.0, 0.82, 0.25)]

var title: Label
var details: Label
var restart_button: Button
var planets_button: Button

var _medal := 0
var _time := 0.0
var _art: Control
var _bars: Array[Dictionary] = []


func show_result(medal: int, sent: Dictionary, balance: Dictionary, goals: PackedInt32Array, reason := "") -> void:
	_medal = medal
	color = Color(0, 0, 0, 0.65)
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = get_viewport_rect().size
	theme = UiStyle.theme()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	var frame := PanelBox.new()
	frame.edge = MEDAL_COLORS[medal - 1] if medal > 0 else UiStyle.ALERT
	frame.bg.a = 0.86
	frame.set_content_margin_all(0.0)
	panel.add_theme_stylebox_override("panel", frame)
	center.add_child(panel)
	var margins := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margins.add_theme_constant_override(side, 24)
	panel.add_child(margins)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margins.add_child(box)
	var brand := _label("Terraform", 18)
	UiStyle.tab_title(brand)
	brand.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(brand)
	title = _label("Fase concluída: %s!" % WaveConfig.MEDALS[medal - 1] if medal > 0 else "Fase não concluída", 34)
	title.add_theme_font_override("font", UiStyle.bold())
	title.uppercase = true
	title.add_theme_color_override("font_color", MEDAL_COLORS[medal - 1] if medal > 0 else Color(1.0, 0.5, 0.45))
	box.add_child(title)
	if medal > 0:
		title.custom_minimum_size = Vector2(600, 0)
		title.draw.connect(_draw_title_laurels)
	_art = Control.new()
	_art.custom_minimum_size = Vector2(560, 196)
	_art.draw.connect(_draw_art)
	box.add_child(_art)
	if reason != "":
		box.add_child(_label(reason, 17))
	# A barra vai até o dobro do Ouro (ou além, se enviou mais), com um risco em cada meta.
	var top := goals[goals.size() - 1] * 2
	for resource: String in ConstructionManager.RESOURCES:
		top = maxi(top, sent[resource])
	# Três colunas fixas: nome, barra e número.
	var table := GridContainer.new()
	table.columns = 3
	table.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	table.add_theme_constant_override("h_separation", 14)
	table.add_theme_constant_override("v_separation", 10)
	box.add_child(table)
	for resource: String in ConstructionManager.RESOURCES:
		var tint := UiStyle.resource_color(resource)
		var name_cell := HBoxContainer.new()
		name_cell.custom_minimum_size = Vector2(120, 0)
		var icon := TextureRect.new()
		icon.texture = UiStyle.icon(resource)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(20, 20)
		name_cell.add_child(icon)
		name_cell.add_child(_label(ConstructionConfig.RESOURCE_LABELS[resource].capitalize(), 17))
		var bar := SciFiProgressBar.new()
		bar.custom_minimum_size = Vector2(360, 18)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.fill_color = tint
		var marks: Array[float] = []
		for goal in goals:
			marks.append(float(goal) / top)
		bar.milestones = marks
		var value_cell := HBoxContainer.new()
		value_cell.custom_minimum_size = Vector2(92, 0)
		var value := _label("0", 17)
		value.custom_minimum_size = Vector2(60, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.add_theme_font_override("font", UiStyle.bold())
		value.add_theme_color_override("font_color", tint.lightened(0.3))
		var check := _label("✔" if sent[resource] >= goals[goals.size() - 1] else "", 17)
		check.custom_minimum_size = Vector2(22, 0)
		check.add_theme_color_override("font_color", MEDAL_COLORS[2])
		value_cell.add_child(value)
		value_cell.add_child(check)
		for node in [name_cell, bar, value_cell]:
			table.add_child(node)
		_bars.append({"bar": bar, "value": value, "sent": sent[resource], "top": top})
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
		var tint := UiStyle.resource_color(resource)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiStyle.frame(Color(tint.darkened(0.75), 0.95), Color(tint.darkened(0.85), 0.95), tint.darkened(0.2), 4.0))
		chip.add_child(_label("%s: %d" % [ConstructionConfig.RESOURCE_LABELS[resource].capitalize(), balance[resource]], 15))
		chips.add_child(chip)
	box.add_child(chips)
	restart_button = Button.new()
	restart_button.text = "Jogar de novo"
	UiStyle.paint_button(restart_button, UiStyle.EDGE)
	restart_button.custom_minimum_size = Vector2(240, 58)
	restart_button.add_theme_font_size_override("font_size", 20)
	restart_button.pressed.connect(func(): restart_pressed.emit())
	planets_button = Button.new()
	planets_button.text = "Planetas"
	UiStyle.paint_button(planets_button, UiStyle.GOLD)
	planets_button.custom_minimum_size = Vector2(200, 58)
	planets_button.add_theme_font_size_override("font_size", 20)
	planets_button.pressed.connect(func(): planets_pressed.emit())
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 16)
	actions.add_child(planets_button)
	actions.add_child(restart_button)
	box.add_child(actions)
	set_process(true)


func _process(delta: float) -> void:
	if _art == null:
		return
	# A fase termina com o tempo parado (time_scale 0): a animação usa o tempo real do quadro.
	_time += 1.0 / maxf(Engine.get_frames_per_second(), 30.0)
	var t := clampf((_time - 0.3) / 1.6, 0.0, 1.0)
	for entry in _bars:
		var shown := roundi(entry.sent * t)
		entry.bar.progress = float(shown) / entry.top
		entry.value.text = str(shown)
	_art.queue_redraw()


## Três medalhas com fita, estrela e louros; as conquistadas aparecem uma a uma.
func _draw_art() -> void:
	var mid := Vector2(_art.size.x * 0.5, 82.0)
	if _medal > 0:
		var lit := mid + Vector2((_medal - 2) * 185.0, 0)
		for i in 14:
			var a := TAU * i / 14.0 + _time * 0.25
			_art.draw_colored_polygon(PackedVector2Array([lit, lit + Vector2.from_angle(a - 0.07) * 110.0, lit + Vector2.from_angle(a + 0.07) * 110.0]),
				Color(MEDAL_COLORS[_medal - 1], 0.10))
		SpriteBook.glow(_art, lit, Vector2(130, 100), Color(MEDAL_COLORS[_medal - 1], 0.4))
	for i in 3:
		var earned := i < _medal
		var appear := clampf((_time - 0.35 * i) / 0.35, 0.0, 1.0)
		var pop := 1.0 + sin(appear * PI) * 0.3
		var at := mid + Vector2((i - 1) * 185.0, 0)
		if appear > 0.0 or not earned:
			_draw_medal(at, (52.0 if i == _medal - 1 else 43.0) * (pop if earned else 1.0), i, 1.0 if earned else 0.35)
		var tint := MEDAL_COLORS[i].lightened(0.25) if earned else Color(0.45, 0.50, 0.56)
		var caption: String = ("✔ " if earned else "") + WaveConfig.MEDALS[i].to_upper()
		_art.draw_string(UiStyle.bold(), Vector2(at.x - 80, 168), caption, HORIZONTAL_ALIGNMENT_CENTER, 160, 20, tint)
		if i == _medal - 1:
			_art.draw_string(UiStyle.bold(), Vector2(at.x - 80, 188), "ALCANÇADO!", HORIZONTAL_ALIGNMENT_CENTER, 160, 14, tint)
	if _medal > 0:
		for i in 26:
			var t := fposmod(_time * 0.35 + i * 0.137, 1.0)
			var x := fposmod(i * 97.0, _art.size.x)
			SpriteBook.glow(_art, Vector2(x, t * _art.size.y), Vector2(5, 5), Color(MEDAL_COLORS[i % 3], 1.0 - t))


func _draw_medal(at: Vector2, r: float, index: int, alpha: float) -> void:
	var metal := Color(MEDAL_COLORS[index], alpha)
	var dark := Color(MEDAL_COLORS[index].darkened(0.45), alpha)
	var light := Color(MEDAL_COLORS[index].lightened(0.55), alpha)
	var ribbon := Color(RIBBONS[index], alpha)
	for side: float in [-1.0, 1.0]:
		var band := PackedVector2Array([at + Vector2(side * r * 0.85, -r * 1.55), at + Vector2(side * r * 0.25, -r * 1.55),
			at + Vector2(-side * r * 0.12, -r * 0.7), at + Vector2(side * r * 0.45, -r * 0.7)])
		_art.draw_colored_polygon(band, ribbon)
		_art.draw_line((band[0] + band[1]) * 0.5, (band[2] + band[3]) * 0.5, Color(ribbon.lightened(0.3), alpha), r * 0.14, true)
	_art.draw_circle(at, r, dark, true, -1.0, true)
	_art.draw_circle(at, r * 0.93, metal, true, -1.0, true)
	_art.draw_circle(at, r * 0.74, dark, true, -1.0, true)
	_art.draw_circle(at, r * 0.69, Color(MEDAL_COLORS[index].lightened(0.15), alpha), true, -1.0, true)
	_draw_laurel(_art, at, r * 0.54, dark, r * 0.13)
	var star := PackedVector2Array()
	for k in 10:
		star.append(at + Vector2.from_angle(TAU * k / 10.0 - PI / 2.0) * r * (0.42 if k % 2 == 0 else 0.18))
	for k in 10:
		# Metade de cada ponta clara e metade escura, para dar relevo.
		_art.draw_colored_polygon(PackedVector2Array([at, star[k], star[(k + 1) % 10]]), light if k % 2 == 0 else dark)
	_art.draw_arc(at, r * 0.84, PI * 1.05, PI * 1.6, 16, light, r * 0.07, true)
	if index == _medal - 1 and index == 2:
		_draw_laurel(_art, at, r * 1.18, metal, r * 0.2)


## Dois ramos de folhas, abertos no alto.
func _draw_laurel(canvas: CanvasItem, at: Vector2, radius: float, tint: Color, leaf: float) -> void:
	for side: float in [-1.0, 1.0]:
		for k in 7:
			var a := PI / 2.0 - side * (0.3 + k * 0.33)
			var p := at + Vector2.from_angle(a) * radius
			var along := Vector2.from_angle(a - side * PI / 2.0)
			var out := Vector2.from_angle(a)
			for lean: float in [-0.5, 0.6]:
				var d := (along + out * lean).normalized()
				canvas.draw_colored_polygon(PackedVector2Array([p, p + d * leaf * 0.8 + d.orthogonal() * leaf * 0.32,
					p + d * leaf * 1.7, p + d * leaf * 0.8 - d.orthogonal() * leaf * 0.32]), tint)


func _draw_title_laurels() -> void:
	var half := UiStyle.bold().get_string_size(title.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x * 0.5
	for side: float in [-1.0, 1.0]:
		_draw_laurel(title, Vector2(title.size.x * 0.5 + side * (half + 36.0), title.size.y * 0.5), 17.0, MEDAL_COLORS[2], 7.0)


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
