## Acompanhamento da fila do elevador: quantos lotes esperam, de que recurso, e o progresso do lote atual.
## Só lê o ConstructionManager. Não contém regras.
class_name ElevatorStatus
extends VBoxContainer

const WIDTH := 270.0

var title: Label
var detail: Label
var bar: ProgressBar
var _slots: SlotGrid
var _units := {}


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
	title.text = "%d de %d lotes na fila" % [data.count, data.slots]
	for resource: String in _units:
		_units[resource].box.visible = data.units.has(resource)
		_units[resource].value.text = str(data.units.get(resource, 0))
	if data.count == 0:
		detail.text = "Fila vazia"
	elif data.stopped:
		detail.text = "Parado: ligue o elevador"
	else:
		detail.text = "• faltam %d s" % data.seconds
	bar.value = data.progress * 100.0
	bar.visible = data.count > 0
	_slots.show_queue(data.items, data.slots)


func _ensure_ui() -> void:
	if title != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)
	var header := _label()
	header.text = "Elevador espacial"
	header.custom_minimum_size = Vector2.ZERO
	header.autowrap_mode = TextServer.AUTOWRAP_OFF
	UiStyle.tab_title(header)
	title = _label()
	title.uppercase = true
	title.add_theme_color_override("font_color", UiStyle.EDGE)
	_slots = SlotGrid.new()
	bar = ProgressBar.new()
	bar.custom_minimum_size = Vector2(WIDTH, 8)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	for resource in ConstructionManager.RESOURCES:
		var box := HBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := TextureRect.new()
		icon.texture = UiStyle.icon(resource)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(16, 16)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var value := _label()
		value.custom_minimum_size = Vector2.ZERO
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		box.add_child(icon)
		box.add_child(value)
		line.add_child(box)
		_units[resource] = {"box": box, "value": value}
	detail = _label()
	detail.custom_minimum_size = Vector2.ZERO
	detail.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(detail)
	for node in [header, title, _slots, bar, line]:
		add_child(node)


func _label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(WIDTH, 0)
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	return label
