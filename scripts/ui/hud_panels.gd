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

const MARGIN := 10.0
const PANEL_BG := Color(0.04, 0.07, 0.10, 0.82)
const PANEL_EDGE := Color(0.20, 0.85, 0.95, 0.75)

const COLOR_WARNING := Color(1.00, 0.35, 0.30)

@export var feedback_path: NodePath = ^"Feedback"

var feedback: ConstructionFeedback
var conversions: ConversionList
var installation_list: InstallationList
var elevator_status: ElevatorStatus
var _creature_count: Label
var _wave_info: Label
var _next_info: Label
var _wave_bar: ProgressBar
var _pause_button: Button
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
var _tab_buttons: Array[Button] = []
var _tab_index := 0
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
	set_tab(0)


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
	for resource: String in _send_buttons:
		_send_buttons[resource].disabled = not has_elevator
	_refresh_convert(manager)
	if elevator_status != null:
		elevator_status.refresh(manager)
	if installation_list != null and installation_list.visible:
		installation_list.refresh(manager)
	if conversions != null and conversions.visible:
		conversions.refresh(manager)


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


func set_tab(index: int) -> void:
	_tab_index = index
	for i in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == index
	if feedback != null:
		# O andamento agora aparece na lista de instalações; aqui ficam só os avisos.
		feedback.set_operations_visible(false)
	if installation_list != null:
		installation_list.visible = index == 0
	if conversions != null:
		conversions.visible = index == 1


func current_tab() -> int:
	return _tab_index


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
		value.add_theme_color_override("font_color", Color.WHITE)
		value.add_theme_font_size_override("font_size", 19)
		_ship_values[resource] = value
		var bar := OrbBar.new()
		bar.color = _resource_color(resource)
		row.add_child(bar)
		row.move_child(bar, value.get_index())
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
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.set_border_width_all(0 if state == "disabled" else 2)
		style.border_color = _resource_color(resource)
		style.bg_color = Color(_resource_color(resource), {"normal": 0.18, "hover": 0.30, "pressed": 0.55, "disabled": 0.0}[state])
		button.add_theme_stylebox_override(state, style)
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
	_convert_info = _title("")
	box.add_child(_convert_info)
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
		var frame := StyleBoxFlat.new()
		frame.set_corner_radius_all(8)
		frame.set_border_width_all(2)
		frame.border_color = _resource_color("energy")
		frame.bg_color = Color(_resource_color("energy"), 0.18)
		result.add_theme_stylebox_override("panel", frame)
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
	_convert_info.text = "CONVERSOR  ·  na fila %d de %d" % [items.size(), limit]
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
		if box.get_child_count() > 0:
			box.add_child(VSeparator.new())
		box.add_child(row)


func _build_bottom_left_panel() -> void:
	var panel := _make_panel(PRESET_BOTTOM_LEFT, true)
	var box := _column(panel)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	box.add_child(tabs)
	for i in ["Instalações", "Conversões"]:
		var b := Button.new()
		b.text = i
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(150, 44)
		b.icon = UiStyle.icon("tower" if i == "Instalações" else "converter")
		b.add_theme_constant_override("icon_max_width", 22)
		var active := UiStyle.frame(Color(0.42, 0.29, 0.05), Color(0.20, 0.13, 0.02), UiStyle.GOLD)
		b.add_theme_stylebox_override("pressed", active)
		b.add_theme_stylebox_override("hover_pressed", active)
		var idx := _tab_buttons.size()
		b.pressed.connect(func(): set_tab(idx))
		tabs.add_child(b)
		_tab_buttons.append(b)
	if feedback != null:
		feedback.get_parent().remove_child(feedback)
		box.add_child(feedback)
	installation_list = InstallationList.new()
	box.add_child(installation_list)
	box.move_child(installation_list, 1)
	# Fila do elevador: fica à vista nas duas abas.
	elevator_status = ElevatorStatus.new()
	box.add_child(elevator_status)
	conversions = ConversionList.new()
	conversions.visible = false
	box.add_child(conversions)


func _build_wave_panel() -> void:
	var panel := _make_panel(PRESET_BOTTOM_RIGHT, true)
	var box := _column(panel)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)
	header.add_child(_icon("skull", 30))
	_wave_info = _info("")
	_wave_info.add_theme_font_size_override("font_size", 18)
	_wave_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_wave_info)
	_music_button = _command_button("Música", music_pressed)
	_effects_button = _command_button("Sons", effects_pressed)
	for button: Button in [_music_button, _effects_button]:
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(70, 36)
		button.add_theme_font_size_override("font_size", 13)
		header.add_child(button)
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


## Linha dentro de uma moldura fina.
func _boxed(row: Control, edge: Color) -> PanelContainer:
	var holder := PanelContainer.new()
	var style := UiStyle.frame(Color(0.05, 0.13, 0.20), Color(0.03, 0.08, 0.14), edge.darkened(0.45)).duplicate() as StyleBoxFlat
	style.set_content_margin_all(2)
	style.shadow_size = 0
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
	match resource:
		"biomass":
			return ConstructionArt.COLOR_BIOMASS
		"energy":
			return ConstructionArt.COLOR_ENERGY
	return ConstructionArt.COLOR_ORE


func _title(text: String) -> Label:
	var label := _info(text)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", PANEL_EDGE)
	return label


func _info(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.9, 0.97, 1.0))
	return label
