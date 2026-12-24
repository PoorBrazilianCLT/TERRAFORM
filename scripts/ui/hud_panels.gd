## Painéis fixos da interface: nave-mãe (topo esquerdo), estoque local (topo direito),
## instalações/conversões com avisos (base esquerda) e ondas (base direita).
## Só apresentação: lê o ConstructionManager e encaminha avisos. Não contém regras.
class_name HudPanels
extends Control

signal pause_pressed
signal speed_pressed
signal end_phase_pressed

const MARGIN := 10.0
const PANEL_BG := Color(0.04, 0.07, 0.10, 0.82)
const PANEL_EDGE := Color(0.20, 0.85, 0.95, 0.75)

const COLOR_WARNING := Color(1.00, 0.35, 0.30)

@export var feedback_path: NodePath = ^"Feedback"

var feedback: ConstructionFeedback
var conversions: ConversionList
var _creature_count: Label
var _wave_info: Label
var _next_info: Label
var _pause_button: Button
var _speed_button: Button
var _end_button: Button
var _goals: Label
var _ship_values := {}
var _stock_values := {}
var _tab_buttons: Array[Button] = []
var _tab_index := 0
## Aviso de energia baixa já mostrado (evita repetir a cada quadro).
var _energy_low := false
var _panels: Array[PanelContainer] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Sob um CanvasLayer o pai não tem tamanho próprio: ocupa a janela e acompanha o redimensionamento.
	_fit_to_viewport()
	get_viewport().size_changed.connect(_fit_to_viewport)
	feedback = get_node_or_null(feedback_path) as ConstructionFeedback
	_build_ship_panel()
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
		_ship_values[resource].text = "%d / %d" % [sent, phase_limit]
		_stock_values[resource].text = str(manager.stock[resource])
	_refresh_energy(manager)
	if conversions != null and conversions.visible:
		conversions.refresh(manager)


## Energia: estoque, saldo por ciclo e aviso antes de faltar.
func _refresh_energy(manager: ConstructionManager) -> void:
	var label: Label = _stock_values["energy"]
	label.text = "%d (%+d por ciclo)" % [manager.stock["energy"], manager.economy.energy_balance(manager.installations)]
	var low := manager.economy.is_energy_low(manager.installations)
	label.add_theme_color_override("font_color", COLOR_WARNING if low else _resource_color("energy"))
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
	match waves.state:
		WaveManager.State.PREPARATION:
			_wave_info.text = "Primeira onda em %s" % clock
		WaveManager.State.RUNNING:
			_wave_info.text = "Onda %d de %d" % [waves.current_wave, waves.total_waves()]
			_wave_info.text += "   Próxima em %s" % clock if waves.current_wave < waves.total_waves() else "   (última)"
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


func show_goals(goals: PackedInt32Array) -> void:
	if _goals != null:
		_goals.text = "Bronze %d · Prata %d · Ouro %d" % [goals[0], goals[1], goals[2]]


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
		feedback.set_operations_visible(index == 0)
	if conversions != null:
		conversions.visible = index == 1


func current_tab() -> int:
	return _tab_index


# --- Painéis --------------------------------------------------------------------------

func _build_ship_panel() -> void:
	var panel := _make_panel(PRESET_TOP_LEFT, false)
	var box := _column(panel)
	box.add_child(_title("Nave-mãe (enviado / limite)"))
	for resource in ConstructionManager.RESOURCES:
		var row := _resource_row(resource)
		_ship_values[resource] = row.get_child(row.get_child_count() - 1)
		box.add_child(row)
	_goals = _info("")
	box.add_child(_goals)


func _build_stock_panel() -> void:
	var panel := _make_panel(PRESET_TOP_RIGHT, false)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	for resource in ConstructionManager.RESOURCES:
		var row := _resource_row(resource)
		_stock_values[resource] = row.get_child(row.get_child_count() - 1)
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
		b.custom_minimum_size = Vector2(120, 44)
		var idx := _tab_buttons.size()
		b.pressed.connect(func(): set_tab(idx))
		tabs.add_child(b)
		_tab_buttons.append(b)
	if feedback != null:
		feedback.get_parent().remove_child(feedback)
		box.add_child(feedback)
	conversions = ConversionList.new()
	conversions.visible = false
	box.add_child(conversions)


func _build_wave_panel() -> void:
	var panel := _make_panel(PRESET_BOTTOM_RIGHT, true)
	var box := _column(panel)
	box.add_child(_title("Ondas"))
	_wave_info = _info("")
	box.add_child(_wave_info)
	_next_info = _info("")
	box.add_child(_next_info)
	_creature_count = _info("Criaturas em campo: 0")
	box.add_child(_creature_count)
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
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_EDGE
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(8)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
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


func _resource_row(resource: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(12, 12)
	dot.color = _resource_color(resource)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)
	var caption := _info(ConstructionConfig.RESOURCE_LABELS[resource].capitalize())
	row.add_child(caption)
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
