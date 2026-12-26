## Acompanhamento da fila do elevador: quantos lotes esperam, de que recurso, e o progresso do lote atual.
## Só lê o ConstructionManager. Não contém regras.
class_name ElevatorStatus
extends VBoxContainer

const WIDTH := 340.0

var title: Label
var detail: Label
var bar: ProgressBar
var _slots: HBoxContainer


## Dados da fila, ou vazio se não houver elevador. Função pura para teste.
static func describe(manager: ConstructionManager) -> Dictionary:
	for inst in manager.installations:
		var service = manager.service_for(inst.id)
		if not (service is SpaceElevator):
			continue
		var config := manager.economy.config
		var queue: Array = service.queue
		var units := {}
		var items: Array[String] = []
		for item: Dictionary in queue:
			units[item.resource] = units.get(item.resource, 0) + item.units
			items.append(item.resource)
		var seconds := config.elevator_seconds_for(inst.level)
		var progress := 0.0
		if not queue.is_empty() and queue[0].started:
			progress = clampf(1.0 - queue[0].timer / seconds, 0.0, 1.0)
		return {"count": queue.size(), "slots": config.elevator_slots_for(inst.level), "items": items, "units": units,
			"progress": progress, "stopped": not manager.is_operational(inst),
			"seconds": ceili(maxf(queue.size() - progress, 0.0) * seconds)}
	return {}


func refresh(manager: ConstructionManager) -> void:
	_ensure_ui()
	var data := describe(manager)
	visible = not data.is_empty()
	if data.is_empty():
		return
	title.text = "Elevador: %d de %d lotes na fila" % [data.count, data.slots]
	var parts := PackedStringArray()
	for resource: String in data.units:
		parts.append("%s %d" % [ConstructionConfig.RESOURCE_LABELS[resource].capitalize(), data.units[resource]])
	if data.count == 0:
		detail.text = "Fila vazia. Toque nos ícones da nave-mãe para enviar."
	elif data.stopped:
		detail.text = "Parado: ligue o elevador. Aguardando: %s" % ", ".join(parts)
	else:
		detail.text = "%s · faltam %d s" % [", ".join(parts), data.seconds]
	bar.value = data.progress * 100.0
	bar.visible = data.count > 0
	# Um quadrado por vaga, na ordem da fila, com a cor do recurso.
	while _slots.get_child_count() < data.slots:
		var slot := ColorRect.new()
		slot.custom_minimum_size = Vector2(8, 14)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slots.add_child(slot)
	for i in _slots.get_child_count():
		var color := Color(1, 1, 1, 0.14)
		if i < data.items.size():
			color = {"biomass": ConstructionArt.COLOR_BIOMASS, "energy": ConstructionArt.COLOR_ENERGY, "ore": ConstructionArt.COLOR_ORE}[data.items[i]]
		(_slots.get_child(i) as ColorRect).color = color
		(_slots.get_child(i) as ColorRect).visible = i < data.slots


func _ensure_ui() -> void:
	if title != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	title = _label()
	_slots = HBoxContainer.new()
	_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots.add_theme_constant_override("separation", 3)
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(WIDTH, 10)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail = _label()
	for node in [title, _slots, bar, detail]:
		add_child(node)


func _label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(WIDTH, 0)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	return label
