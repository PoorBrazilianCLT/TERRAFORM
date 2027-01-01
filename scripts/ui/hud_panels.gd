## Painéis fixos da interface: nave-mãe (topo esquerdo), estoque local (topo direito),
## instalações/conversões com avisos (base esquerda) e ondas (base direita).
## Só apresentação: lê o ConstructionManager e encaminha avisos. Não contém regras.
class_name HudPanels
extends Control

signal pause_pressed
signal speed_pressed
signal end_phase_pressed
signal quick_send(resource: String)
signal quick_convert(resource: String)
signal music_pressed
signal effects_pressed
signal planets_pressed

const MARGIN := 10.0
const PANEL_BG := Color(0.04, 0.07, 0.10, 0.82)
const PANEL_EDGE := Color(0.20, 0.85, 0.95, 0.75)

const COLOR_WARNING := UiStyle.ALERT

@export var feedback_path: NodePath = ^"Feedback"

var feedback: ConstructionFeedback
var installation_list: InstallationList
var elevator_status: ElevatorStatus
var _creature_count: Label
var _wave_info: Label
var _activity_panel: PanelContainer
var _elevator_panel: PanelContainer
var _column_left: VBoxContainer
var _convert_queue: Label
var _next_info: Label
var _wave_bar: ProgressBar
var _pause_button: Button
var _planets_button: Button
var _speed_button: Button
var _end_button: Button
var _loss_info: Label
var _send_buttons := {}
var _convert_buttons := {}
var _ship_panel: PanelContainer
var _convert_panel: PanelContainer
var _convert_info: Label
var _convert_bar: ProgressBar
var _music_button: Button
var _effects_button: Button
var _ship_values := {}
var _ship_bars := {}
var _convert_slots: SlotGrid
var _stock_values := {}
## Aviso de energia baixa já mostrado (evita repetir a cada quadro).
var _energy_low := false
var _panels: Array[PanelContainer] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiStyle.theme()
	# Sob um CanvasLayer o pai não tem tamanho próprio: ocupa a janela e acompanha o redimensionamento.
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)
	feedback = get_node_or_null(feedback_path) as ConstructionFeedback
	_build_ship_panel()
	_build_convert_panel()
	_build_stock_panel()
	_build_bottom_left_panel()
	_build_wave_panel()


# --- Atualização -------------------------------------------------------------------

## Atualiza os números a partir do gerenciador. phase_limit é o limite de envio por recurso (GDD: 1.000).
func refresh(manager: ConstructionManager, phase_limit: int) -> void:
	# Antes do _ready deste nó os painéis ainda não existem (a camada pode chamar cedo).
	if manager == null or _ship_values.is_empty():
		return
	for resource in ConstructionManager.RESOURCES:
		var sent: int = manager.ship_stock[resource]
		_ship_values[resource].text = str(sent)
		_ship_bars[resource].sent = mini(sent, phase_limit)
		_stock_values[resource].text = str(manager.stock[resource])
	_refresh_energy(manager)
	var has_elevator := manager.elevator_service() != null
	_elevator_panel.visible = has_elevator
	for resource: String in _send_buttons:
		_send_buttons[resource].disabled = not has_elevator
	_refresh_convert(manager)
	if elevator_status != null:
		elevator_status.refresh(manager)
	if installation_list != null:
		installation_list.refresh(manager)
		_refresh_activity(manager)


## Energia: estoque, saldo por ciclo e aviso antes de faltar.
func _refresh_energy(manager: ConstructionManager) -> void:
	var label: Label = _stock_values["energy"]
	label.text = str(manager.stock["energy"])
	var low := manager.economy.is_energy_low(manager.installations)
	label.add_theme_color_override("font_color", COLOR_WARNING if low else Color.WHITE)
	if low and not _energy_low:
		show_message("A energia vai acabar. Construa um gerador ou desligue algo.")
	_energy_low = low


func refresh_creatures(count: int) -> void:
	if _creature_count != null:
		_creature_count.text = "Criaturas em campo: %d" % count


## Onda atual, contagem e botões de tempo. Só lê o WaveManager.
func refresh_phase(waves: WaveManager, paused: bool, fast: bool) -> void:
	if _wave_info == null:
		return
	var seconds := ceili(waves.timer)
	var clock := "%d:%02d" % [seconds / 60, seconds % 60]
	var next := ""
	var total := waves.config.first_wave_delay
	if waves.state == WaveManager.State.RUNNING:
		total = waves.config.wave_interval
	elif waves.state == WaveManager.State.FINAL_WINDOW:
		total = waves.config.final_window
	_loss_info.text = "Orbes perdidos: %d de %d" % [waves.lost_orbs, waves.config.orb_loss_limit]
	var danger := waves.lost_orbs * 2 >= waves.config.orb_loss_limit
	_loss_info.add_theme_color_override("font_color", COLOR_WARNING if danger else Color(0.9, 0.97, 1.0))
	_wave_bar.value = 100.0 * (1.0 - clampf(waves.timer / maxf(total, 0.001), 0.0, 1.0))
	match waves.state:
		WaveManager.State.PREPARATION:
			_wave_info.text = "Primeira onda em %s" % clock
		WaveManager.State.RUNNING:
			_wave_info.text = "Onda %d / %d" % [waves.current_wave, waves.total_waves()]
			_wave_info.text += "   ·   %s" % clock if waves.current_wave < waves.total_waves() else "   (última)"
		WaveManager.State.FINAL_WINDOW:
			_wave_info.text = "Fim da fase em %s. Envie o que falta." % clock
		WaveManager.State.FINISHED:
			_wave_info.text = "Fase encerrada."
	if waves.current_wave < waves.total_waves():
		next = "Próxima: %d criaturas" % waves.config.wave_sizes[waves.current_wave]
	_next_info.text = next
	_next_info.visible = next != ""
	_pause_button.text = "Continuar" if paused else "Pausar"
	_speed_button.text = "Velocidade 2x" if fast else "Velocidade 1x"
	_end_button.visible = waves.state == WaveManager.State.FINAL_WINDOW
	# Só na pausa: sair da partida pede dois toques, sem perdê-la por engano.
	_planets_button.visible = paused


## Botão aceso = ligado.
func refresh_audio(music_on: bool, effects_on: bool) -> void:
	if _music_button != null:
		_music_button.set_pressed_no_signal(music_on)
		_effects_button.set_pressed_no_signal(effects_on)


## As divisões das barras são as metas (Bronze, Prata e Ouro).
func show_goals(goals: PackedInt32Array) -> void:
	for bar: OrbBar in _ship_bars.values():
		bar.goals = goals
		bar.queue_redraw()


func show_message(text: String) -> void:
	if feedback != null:
		feedback.show_message(text)


func _fit_to_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size


## Áreas ocupadas pelos painéis, para o menu contextual não cobri-las.
func reserved_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for p in _panels:
		if p.is_visible_in_tree():
			rects.append(p.get_global_rect())
	return rects


## Obras e avisos só ocupam a tela quando há algo a mostrar.
func _refresh_activity(manager: ConstructionManager) -> void:
	var busy := manager.installations.any(func(i: Installation) -> bool:
		return i.state != Installation.State.ACTIVE and i.state != Installation.State.INACTIVE)
	installation_list.visible = busy
	_activity_panel.visible = busy or (feedback != null and feedback.toast_count() > 0)


# --- Painéis --------------------------------------------------------------------------

func _build_ship_panel() -> void:
	var logo := HBoxContainer.new()
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.position = Vector2(MARGIN + 4, 4)
	logo.add_theme_constant_override("separation", 6)
	logo.add_child(_icon("planet", 36))
	var name_label := _info("TERRAFORM")
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_color", Color(0.45, 0.93, 1.0))
	name_label.add_theme_color_override("font_outline_color", Color(0.02, 0.10, 0.18))
	name_label.add_theme_constant_override("outline_size", 8)
	logo.add_child(name_label)
	add_child(logo)
	var panel := _make_panel(PRESET_TOP_LEFT, false)
	panel.offset_top = 48.0
	_ship_panel = panel
	var box := _column(panel)
	box.add_child(_title("ENVIO DE ORBES"))
	for resource in ConstructionManager.RESOURCES:
		var row := _resource_row(resource, false)
		var value: Label = row.get_child(row.get_child_count() - 1)
		value.custom_minimum_size = Vector2(46, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_theme_font_override("font", UiStyle.bold())
		value.add_theme_font_size_override("font_size", 24)
		_ship_values[resource] = value
		var bar := OrbBar.new()
		bar.fill_color = _resource_color(resource)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		var caption := _info(ConstructionConfig.RESOURCE_LABELS[resource].capitalize())
		column.add_child(caption)
		bar.custom_minimum_size = Vector2(150, 14)
		column.add_child(bar)
		row.add_child(column)
		row.move_child(column, value.get_index())
		_ship_bars[resource] = bar
		box.add_child(_boxed(row, _resource_color(resource)))
		_send_buttons[resource] = _make_row_button(row, resource, quick_send, "Enviar um lote para a nave")


## Transforma o ícone da linha em botão que emite o sinal com o recurso.
func _make_row_button(row: HBoxContainer, resource: String, clicked: Signal, hint: String) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(46, 34)
	button.tooltip_text = hint
	button.disabled = true
	var tint := _resource_color(resource)
	var normal := _slot_box(Color(tint, 0.18), tint)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", _slot_box(Color(tint, 0.30), tint.lightened(0.4)))
	button.add_theme_stylebox_override("pressed", UiStyle.sunk(_slot_box(Color(tint, 0.55), tint)))
	button.add_theme_stylebox_override("disabled", _slot_box(Color(tint, 0.0), Color(tint, 0.25)))
	button.pressed.connect(func(): clicked.emit(resource))
	var icon := row.get_child(0) as Control
	row.remove_child(icon)
	button.add_child(icon)
	icon.position = Vector2(11, 5)
	row.add_child(button)
	row.move_child(button, 0)
	return button


func send_button(resource: String) -> Button:
	return _send_buttons.get(resource)


func convert_button(resource: String) -> Button:
	return _convert_buttons.get(resource)


func convert_panel() -> PanelContainer:
	return _convert_panel


## Painel rápido do conversor, logo abaixo do painel da nave.
func _build_convert_panel() -> void:
	_convert_panel = _make_panel(PRESET_TOP_LEFT, false)
	_convert_panel.visible = false
	var box := _column(_convert_panel)
	box.add_theme_constant_override("separation", 4)
	var header := HBoxContainer.new()
	box.add_child(header)
	_convert_info = _title("Conversor")
	header.add_child(_convert_info)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_convert_queue = _info("")
	header.add_child(_boxed(_convert_queue, PANEL_EDGE))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	for resource in ["biomass", "ore"]:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.add_child(_icon(resource, 24))
		_convert_buttons[resource] = _make_row_button(cell, resource, quick_convert, "Enfileirar um lote no conversor")
		var arrow := _info("→")
		arrow.add_theme_color_override("font_color", _resource_color(resource))
		cell.add_child(arrow)
		var result := PanelContainer.new()
		result.custom_minimum_size = Vector2(46, 34)
		result.add_theme_stylebox_override("panel", _slot_box(Color(_resource_color("energy"), 0.18), _resource_color("energy")))
		result.add_child(_icon("energy", 24))
		cell.add_child(result)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(cell)
	_convert_slots = SlotGrid.new()
	box.add_child(_convert_slots)
	_convert_bar = ProgressBar.new()
	_convert_bar.show_percentage = false
	_convert_bar.custom_minimum_size = Vector2(0, 8)
	_convert_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_convert_bar)
	_ship_panel.resized.connect(_place_convert_panel)
	_place_convert_panel()


func _place_convert_panel() -> void:
	_convert_panel.position = Vector2(_ship_panel.position.x, _ship_panel.position.y + _ship_panel.size.y + 6)
	_convert_panel.size.x = _ship_panel.size.x


func _refresh_convert(manager: ConstructionManager) -> void:
	var items: Array = []
	var limit := 0
	var progress := 0.0
	var found := false
	var active := false
	for inst in manager.installations:
		var service = manager.service_for(inst.id)
		if not (service is MatterConverter):
			continue
		found = true
		active = active or inst.state == Installation.State.ACTIVE
		items.append_array(service.queue.map(func(item): return item.resource))
		limit += manager.economy.config.converter_slots_for(inst.level)
		if not service.queue.is_empty() and service.queue[0].started:
			progress = maxf(progress, 1.0 - service.queue[0].timer / manager.economy.config.converter_seconds_for(inst.level))
	_convert_panel.visible = found
	# O painel do conversor ocupa altura: menos avisos embaixo para não cobri-lo.
	if feedback != null:
		feedback.max_notifications = 2 if found else 4
	if not found:
		return
	for resource: String in _convert_buttons:
		_convert_buttons[resource].disabled = not active
	_convert_queue.text = " FILA: %d / %d " % [items.size(), limit]
	_convert_slots.show_queue(items, limit)
	_convert_bar.value = progress * 100.0
	_place_convert_panel()


func _build_stock_panel() -> void:
	var panel := _make_panel(PRESET_TOP_RIGHT, false)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	for resource in ConstructionManager.RESOURCES:
		var row := _resource_row(resource, false)
		var value: Label = row.get_child(row.get_child_count() - 1)
		value.add_theme_color_override("font_color", Color.WHITE)
		value.add_theme_font_size_override("font_size", 19)
		_stock_values[resource] = value
		value.add_theme_font_override("font", UiStyle.bold())
		value.custom_minimum_size = Vector2(52, 30)
		value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(_boxed(row, _resource_color(resource).lightened(0.3)))


func _build_bottom_left_panel() -> void:
	_column_left = VBoxContainer.new()
	_column_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column_left.add_theme_constant_override("separation", 6)
	add_child(_column_left)
	_column_left.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	_column_left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# À direita, sob o estoque: na esquerda, obras + elevador cheios cobririam o conversor.
	_activity_panel = _panel_in(self)
	_activity_panel.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	_activity_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_activity_panel.offset_top = 78.0
	var box := _column(_activity_panel)
	installation_list = InstallationList.new()
	box.add_child(installation_list)
	if feedback != null:
		feedback.get_parent().remove_child(feedback)
		box.add_child(feedback)
		# O andamento aparece na lista de instalações; aqui ficam só os avisos.
		feedback.set_operations_visible(false)
	_activity_panel.visible = false
	_elevator_panel = _panel_in(_column_left)
	elevator_status = ElevatorStatus.new()
	_elevator_panel.add_child(elevator_status)
	_elevator_panel.visible = false


func _panel_in(parent: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(panel)
	_panels.append(panel)
	return panel


func _build_wave_panel() -> void:
	var panel := _make_panel(PRESET_BOTTOM_RIGHT, true)
	var box := _column(panel)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	header.add_child(_icon("skull", 30))
	_wave_info = _info("")
	_wave_info.add_theme_font_override("font", UiStyle.bold())
	_wave_info.add_theme_font_size_override("font_size", 16)
	_wave_info.add_theme_color_override("font_color", Color(1.0, 0.62, 0.35))
	_wave_info.uppercase = true
	_wave_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wave_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_wave_info)
	var audio_row := HBoxContainer.new()
	audio_row.alignment = BoxContainer.ALIGNMENT_END
	audio_row.add_theme_constant_override("separation", 6)
	_music_button = _command_button("Música", music_pressed)
	_effects_button = _command_button("Sons", effects_pressed)
	for button: Button in [_music_button, _effects_button]:
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(70, 36)
		button.add_theme_font_size_override("font_size", 13)
		button.icon = UiStyle.icon("music" if button == _music_button else "sound")
		button.add_theme_constant_override("icon_max_width", 15)
		# Ligado = borda verde-ciano; mudo = cinza escuro.
		var on := UiStyle.frame(Color(0.06, 0.28, 0.28), Color(0.04, 0.20, 0.22), Color(0.18, 0.90, 0.78))
		button.add_theme_stylebox_override("normal", UiStyle.frame(Color(0.10, 0.12, 0.15), Color(0.07, 0.09, 0.12), Color(0.30, 0.34, 0.38)))
		button.add_theme_stylebox_override("pressed", on)
		button.add_theme_stylebox_override("hover_pressed", on)
		audio_row.add_child(button)
	_planets_button = _command_button("Planetas", planets_pressed)
	_planets_button.visible = false
	_planets_button.custom_minimum_size = Vector2(80, 36)
	_planets_button.add_theme_font_size_override("font_size", 13)
	UiStyle.paint_button(_planets_button, COLOR_WARNING)
	audio_row.add_child(_planets_button)
	audio_row.move_child(_planets_button, 0)
	box.add_child(audio_row)
	_wave_bar = ProgressBar.new()
	_wave_bar.show_percentage = false
	_wave_bar.custom_minimum_size = Vector2(0, 10)
	_wave_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.98, 0.70, 0.15)
	fill.set_corner_radius_all(4)
	_wave_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(_wave_bar)
	_next_info = _info("")
	box.add_child(_next_info)
	_creature_count = _info("Criaturas em campo: 0")
	box.add_child(_icon_row("creature", _creature_count))
	_loss_info = _info("")
	box.add_child(_icon_row("heart", _loss_info))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	_pause_button = _command_button("Pausar", pause_pressed)
	row.add_child(_pause_button)
	_speed_button = _command_button("Velocidade 1x", speed_pressed)
	row.add_child(_speed_button)
	_end_button = _command_button("Encerrar", end_phase_pressed)
	_end_button.visible = false
	row.add_child(_end_button)
	UiStyle.paint_button(_pause_button, PANEL_EDGE)
	UiStyle.paint_button(_speed_button, UiStyle.GOLD)
	UiStyle.paint_button(_end_button, COLOR_WARNING)


func _command_button(text: String, pressed_signal: Signal) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(110, 44)
	b.pressed.connect(func(): pressed_signal.emit())
	return b


# --- Construtores de peças ----------------------------------------------------------------

func _make_panel(preset: LayoutPreset, grow_up: bool) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel())
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	if grow_up:
		panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if preset == PRESET_BOTTOM_RIGHT or preset == PRESET_TOP_RIGHT:
		panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panels.append(panel)
	return panel


func _column(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	return box


func _icon(name: String, size: float) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = UiStyle.icon(name)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.custom_minimum_size = Vector2(size, size)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _icon_row(name: String, label: Label) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_icon(name, 18))
	row.add_child(label)
	return row


## Caixa pequena chanfrada, sem margem interna para não crescer.
func _slot_box(bg: Color, edge: Color) -> PanelBox:
	var box := UiStyle.make_box(bg, edge)
	box.set_content_margin_all(0)
	box.glow = 0.4
	return box


## Linha dentro de uma moldura fina.
func _boxed(row: Control, edge: Color) -> PanelContainer:
	var holder := PanelContainer.new()
	var style := UiStyle.make_box(Color(0.04, 0.10, 0.17, 0.90), edge.darkened(0.35))
	style.set_content_margin_all(3)
	style.glow = 0.0
	holder.add_theme_stylebox_override("panel", style)
	holder.add_child(row)
	return holder


func _resource_row(resource: String, with_caption := true) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_icon(resource, 24))
	if with_caption:
		row.add_child(_info(ConstructionConfig.RESOURCE_LABELS[resource].capitalize()))
	var value := _info("0")
	value.add_theme_color_override("font_color", _resource_color(resource))
	row.add_child(value)
	return row


func _resource_color(resource: String) -> Color:
	return UiStyle.resource_color(resource)


func _title(text: String) -> Label:
	var label := _info(text)
	UiStyle.tab_title(label)
	return label


func _info(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.9, 0.97, 1.0))
	return label
