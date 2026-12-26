## Lista da aba Conversões: lotes em processamento e na fila de cada conversor.
## Só lê o ConstructionManager (serviços dos conversores). Não altera regras.
class_name ConversionList
extends VBoxContainer

const RESOURCE_NAMES := {"biomass": "biomassa", "ore": "minério"}

var _rows: Array[Label] = []
var _empty: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	_empty = _make_label("Nenhum lote em conversão.")
	add_child(_empty)


## Recria as linhas conforme o estado atual. Chamar com frequência é barato (poucas linhas).
func refresh(manager: ConstructionManager) -> void:
	var lines := describe(manager)
	_empty.visible = lines.is_empty()
	for i in lines.size():
		if i >= _rows.size():
			var label := _make_label("")
			add_child(label)
			_rows.append(label)
		_rows[i].text = lines[i]
		_rows[i].visible = true
	for i in range(lines.size(), _rows.size()):
		_rows[i].visible = false


## Linhas de texto para o estado dado. Função pura para teste.
static func describe(manager: ConstructionManager) -> PackedStringArray:
	var lines := PackedStringArray()
	if manager == null:
		return lines
	for inst in manager.installations:
		var service = manager.service_for(inst.id)
		if not (service is MatterConverter):
			continue
		var queue: Array = service.queue
		if queue.is_empty():
			continue
		var batch: int = manager.economy.config.converter_batch_units
		var current: Dictionary = queue[0]
		var progress := 0
		if current.started:
			progress = int(clampf(1.0 - current.timer / manager.economy.config.converter_seconds_for(inst.level), 0.0, 1.0) * 100.0)
		var head := "Conversor %d: %s → energia, %s%%" % [
			inst.id,
			RESOURCE_NAMES[current.resource],
			str(progress) if current.started else "aguardando recurso",
		]
		lines.append("%s (%d unidades por lote)" % [head, batch])
		var waiting := queue.size() - 1
		if waiting > 0:
			lines.append("   %d lote(s) aguardando na fila" % waiting)
	return lines


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	return label
