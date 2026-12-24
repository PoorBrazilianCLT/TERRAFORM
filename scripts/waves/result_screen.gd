## Tela final da fase. Só apresentação.
class_name ResultScreen
extends ColorRect

signal restart_pressed

var title: Label
var details: Label
var restart_button: Button


func show_result(medal: int, sent: Dictionary, balance: Dictionary, goals: PackedInt32Array, reason := "") -> void:
	color = Color(0.0, 0.02, 0.04, 0.80)
	mouse_filter = Control.MOUSE_FILTER_STOP
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	title = _label("Fase concluída: %s!" % WaveConfig.MEDALS[medal - 1] if medal > 0 else "Fase não concluída", 32)
	box.add_child(title)
	var lines := PackedStringArray()
	if reason != "":
		lines.append(reason)
	for resource: String in ConstructionManager.RESOURCES:
		lines.append("%s enviado: %d   (nave-mãe: %d)" % [ConstructionConfig.RESOURCE_LABELS[resource].capitalize(), sent[resource], balance[resource]])
	lines.append("Metas por recurso: Bronze %d, Prata %d, Ouro %d" % [goals[0], goals[1], goals[2]])
	if medal == 0:
		lines.append("Os orbes enviados nesta fase foram descartados.")
	details = _label("\n".join(lines), 18)
	box.add_child(details)
	restart_button = Button.new()
	restart_button.text = "Jogar de novo"
	restart_button.custom_minimum_size = Vector2(220, 56)
	restart_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	restart_button.pressed.connect(func(): restart_pressed.emit())
	box.add_child(restart_button)


func _label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
