## Quadrados da fila (elevador e conversor): sempre em duas fileiras, um por vaga.
class_name SlotGrid
extends GridContainer

const EMPTY := Color(1, 1, 1, 0.14)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns = 11
	add_theme_constant_override("h_separation", 3)
	add_theme_constant_override("v_separation", 3)


## items: recursos na ordem da fila; slots: total de vagas.
func show_queue(items: Array, slots: int) -> void:
	columns = maxi(1, ceili(slots / 2.0))
	while get_child_count() < slots:
		var cell := ColorRect.new()
		cell.custom_minimum_size = Vector2(6, 14)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cell)
	for i in get_child_count():
		var cell := get_child(i) as ColorRect
		cell.visible = i < slots
		cell.color = EMPTY if i >= items.size() else {"biomass": ConstructionArt.COLOR_BIOMASS,
			"energy": ConstructionArt.COLOR_ENERGY, "ore": ConstructionArt.COLOR_ORE}[items[i]]
