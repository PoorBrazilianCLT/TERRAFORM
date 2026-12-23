## Painel discreto de feedback (canto inferior direito): início, progresso e fim de construções e desmontagens.
## Só observa o ConstructionManager (sinais e get_progress). Não altera tempos, custos nem estoque.
## Todos os controles ignoram o mouse/toque, para não bloquear o mapa.
class_name ConstructionFeedback
extends VBoxContainer

## Parâmetros de apresentação (não são regras de jogo).
@export var notification_seconds: float = 3.0
@export var max_notifications: int = 4
@export var panel_width: float = 340.0
@export var panel_margin: float = 12.0

var _manager: ConstructionManager
## Blocos internos: operações em andamento acima, avisos abaixo.
var _ops_box: VBoxContainer
var _toast_box: VBoxContainer
## installation id -> {box: VBoxContainer, label: Label, bar: ProgressBar, inst: Installation, verb: String}
var _operations: Dictionary = {}
## Lista de {label: Label, remaining: float}, do mais antigo para o mais novo.
var _toasts: Array = []


## Posição é definida pelo painel que hospeda este nó (HudPanels); aqui só o comportamento interno.
func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_blocks()


## Mostra ou esconde a lista de operações (aba Instalações). Os avisos continuam visíveis.
func set_operations_visible(shown: bool) -> void:
	_ensure_blocks()
	_ops_box.visible = shown


## Aviso curto e temporário no painel (mesmo tratamento dos avisos de construção).
func show_message(text: String) -> void:
	_add_toast(text)


## Cria os blocos internos na primeira necessidade. Não depende de _ready, que pode não rodar
## quando o nó é adicionado antes do loop principal (ex.: em testes).
func _ensure_blocks() -> void:
	if _ops_box != null:
		return
	_ops_box = _make_block()
	_toast_box = _make_block()
	add_child(_ops_box)
	add_child(_toast_box)


func _make_block() -> VBoxContainer:
	var block := VBoxContainer.new()
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.alignment = BoxContainer.ALIGNMENT_END
	return block


## Conecta-se aos sinais do gerenciador. Chamar uma vez; chamadas repetidas são ignoradas.
func bind(manager: ConstructionManager) -> void:
	if manager == null or manager == _manager:
		return
	_ensure_blocks()
	_manager = manager
	manager.construction_started.connect(_on_construction_started)
	manager.construction_finished.connect(_on_construction_finished)
	manager.upgrade_started.connect(_on_upgrade_started)
	manager.upgrade_finished.connect(_on_upgrade_finished)
	manager.demolition_started.connect(_on_demolition_started)
	manager.demolition_finished.connect(_on_demolition_finished)
	manager.installation_shut_down.connect(_on_shut_down)
	manager.installation_restarted.connect(_on_restarted)


func _process(delta: float) -> void:
	tick(delta)
	refresh()


## Atualiza a expiração dos avisos. Separado de _process para permitir teste.
func tick(delta: float) -> void:
	for toast in _toasts.duplicate():
		toast.remaining -= delta
		if toast.remaining <= 0.0:
			_toasts.erase(toast)
			_free_control(toast.label)


## Atualiza textos e barras de progresso de cada operação, de forma independente.
func refresh() -> void:
	if _manager == null:
		return
	for id in _operations:
		var op: Dictionary = _operations[id]
		var inst: Installation = op.inst
		var progress := _manager.get_progress(inst)
		op.bar.value = progress * 100.0
		op.label.text = "%s: %s N%d (%d s restantes)" % [
			op.verb, _type_name(inst), _shown_level(inst), ceili(inst.timer)]


func operation_count() -> int:
	return _operations.size()


func toast_count() -> int:
	return _toasts.size()


func last_toast_text() -> String:
	if _toasts.is_empty():
		return ""
	return _toasts[_toasts.size() - 1].label.text


func operation_bar_value(installation_id: int) -> float:
	if not _operations.has(installation_id):
		return -1.0
	return _operations[installation_id].bar.value


func _on_construction_started(inst: Installation) -> void:
	_add_operation(inst, "Construindo")
	_add_toast("Construção iniciada: %s (%d s)." % [_type_name(inst), int(inst.duration)])


func _on_construction_finished(inst: Installation) -> void:
	_remove_operation(inst)
	_add_toast("Construção concluída: %s." % _type_name(inst))


func _on_upgrade_started(inst: Installation) -> void:
	_add_operation(inst, "Evoluindo")
	_add_toast("Evolução iniciada: %s para N%d (%d s)." % [_type_name(inst), _shown_level(inst), int(inst.duration)])


func _on_upgrade_finished(inst: Installation) -> void:
	_remove_operation(inst)
	_add_toast("Evolução concluída: %s N%d." % [_type_name(inst), inst.level])


## Durante a evolução mostra o nível de destino.
func _shown_level(inst: Installation) -> int:
	return inst.level + 1 if inst.state == Installation.State.UPGRADING else inst.level


func _on_demolition_started(inst: Installation) -> void:
	_add_operation(inst, "Desmontando")
	_add_toast("Desmontagem iniciada: %s (%d s)." % [_type_name(inst), int(inst.duration)])


func _on_demolition_finished(inst: Installation, refund: Dictionary) -> void:
	_remove_operation(inst)
	_add_toast("Desmontagem concluída: %s. Devolvidos: %s." % [_type_name(inst), _describe_refund(refund)])


func _on_shut_down(inst: Installation) -> void:
	_add_toast("Desligado por falta de energia: %s." % _type_name(inst))


func _on_restarted(inst: Installation) -> void:
	_add_toast("Religado: %s." % _type_name(inst))


func _add_operation(inst: Installation, verb: String) -> void:
	if _operations.has(inst.id):
		return
	_ensure_blocks()
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label := _make_label()
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.show_percentage = true
	bar.custom_minimum_size = Vector2(panel_width, 16)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	box.add_child(bar)
	_ops_box.add_child(box)
	_operations[inst.id] = {"box": box, "label": label, "bar": bar, "inst": inst, "verb": verb}
	refresh()


func _remove_operation(inst: Installation) -> void:
	if not _operations.has(inst.id):
		return
	var box: Control = _operations[inst.id].box
	_operations.erase(inst.id)
	_free_control(box)


func _add_toast(text: String) -> void:
	_ensure_blocks()
	var label := _make_label()
	label.text = text
	_toast_box.add_child(label)
	_toasts.append({"label": label, "remaining": notification_seconds})
	while _toasts.size() > max_notifications:
		var oldest: Dictionary = _toasts.pop_front()
		_free_control(oldest.label)


func _make_label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(panel_width, 0)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", 14)
	return label


func _free_control(control: Control) -> void:
	var parent := control.get_parent()
	if parent != null:
		parent.remove_child(control)
	control.queue_free()


func _type_name(inst: Installation) -> String:
	return ConstructionConfig.TYPE_LABELS.get(inst.type_id, inst.type_id)


func _describe_refund(refund: Dictionary) -> String:
	var parts := PackedStringArray()
	for resource in ConstructionManager.RESOURCES:
		var amount: int = refund.get(resource, 0)
		if amount > 0:
			parts.append("%d %s" % [amount, ConstructionConfig.RESOURCE_LABELS[resource]])
	return "nada" if parts.is_empty() else ", ".join(parts)
