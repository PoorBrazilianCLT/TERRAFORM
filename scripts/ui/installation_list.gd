## Aba Instalações: obras, evoluções e desmontagens em andamento (miniatura, nome, % e barra).
## Só lê o ConstructionManager. Não contém regras.
class_name InstallationList
extends VBoxContainer

const WIDTH := 340.0
const MAX_ROWS := 3

var _rows: Array[Dictionary] = []


func refresh(manager: ConstructionManager) -> void:
	var busy := manager.installations.filter(func(i: Installation) -> bool:
		return i.state != Installation.State.ACTIVE and i.state != Installation.State.INACTIVE)
	while _rows.size() < mini(busy.size(), MAX_ROWS):
		_rows.append(_make_row())
	for i in _rows.size():
		var row := _rows[i]
		row.box.visible = i < busy.size()
		if not row.box.visible:
			continue
		var inst: Installation = busy[i]
		var ratio := manager.get_progress(inst)
		var level := inst.level + 1 if inst.state == Installation.State.UPGRADING else inst.level
		var sprite := ConstructionArt.building_sprite(inst.type_id, inst.level)
		if row.type != sprite:
			row.type = sprite
			row.thumb.texture = ConstructionMenu.thumbnail(inst.type_id, inst.level)
		row.title.text = "%s N%d" % [ConstructionConfig.TYPE_LABELS.get(inst.type_id, inst.type_id), level]
		row.percent.text = "%d%%" % int(ratio * 100.0)
		row.bar.value = ratio * 100.0


func _make_row() -> Dictionary:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var thumb := TextureRect.new()
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(44, 40)
	box.add_child(thumb)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := _label()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	var percent := _label()
	head.add_child(percent)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(WIDTH - 60, 9)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.45, 0.95, 0.20)
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	column.add_child(bar)
	for node: Control in [box, thumb, column, head, bar]:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	return {"box": box, "thumb": thumb, "title": title, "percent": percent, "bar": bar, "type": ""}


func _label() -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 13)
	return label
