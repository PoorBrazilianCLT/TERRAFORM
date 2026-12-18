## Camada de construção: desenha pontos e instalações, converte cliques em comandos e mostra o estado.
## Não contém regras: delega tudo ao ConstructionManager. Textos e cores são de apresentação.
class_name ConstructionLayer
extends Node2D

const CLICK_TOLERANCE := 10.0

const TYPE_KEYS := {
	KEY_1: "ore_extractor",
	KEY_2: "biomass_producer",
	KEY_3: "generator",
}
const ERROR_TEXT := {
	"unknown_point": "Ponto inválido.",
	"type_not_allowed": "Este tipo não pode ser instalado neste ponto.",
	"point_occupied": "Este ponto já tem uma instalação.",
	"footprint_out_of_grid": "A área da instalação sairia do mapa.",
	"footprint_on_path": "A área da instalação invadiria o caminho.",
	"footprint_overlap": "A área da instalação sobrepõe outra instalação.",
	"insufficient_resources": "Recursos insuficientes.",
	"no_installation": "Não há instalação neste ponto.",
	"not_active": "Só é possível desmontar instalação ativa.",
}

@export var map_config: MapConfig
@export var construction_config: ConstructionConfig
@export var economy_config: EconomyConfig

## Cores de apresentação (PROVISIONAL, sem assets).
@export var ore_point_color := Color(0.95, 0.80, 0.30, 0.25)
@export var biomass_point_color := Color(0.35, 0.85, 0.40, 0.25)
@export var implanting_color := Color(0.60, 0.60, 0.60, 0.55)
@export var active_color := Color(0.25, 0.55, 0.95, 0.85)
@export var demolishing_color := Color(0.90, 0.35, 0.25, 0.70)
@export var inactive_color := Color(0.85, 0.65, 0.20, 0.70)
@export var outline_color := Color(0, 0, 0, 0.6)

var manager: ConstructionManager
var selected_type := "ore_extractor"

var _message := ""
var _pressing := false
var _press_pos := Vector2.ZERO
var _status_label: Label


func _ready() -> void:
	manager = ConstructionManager.create(map_config, construction_config, economy_config)
	_status_label = get_node_or_null("../Hud/Status") as Label
	if manager == null:
		_message = "Erro de configuração: veja o console."
	else:
		var feedback := get_node_or_null("../Hud/Feedback") as ConstructionFeedback
		if feedback != null:
			feedback.bind(manager)
	_refresh()


func _process(delta: float) -> void:
	if manager == null:
		return
	manager.advance(delta)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if manager == null:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and TYPE_KEYS.has(key.keycode):
			selected_type = TYPE_KEYS[key.keycode]
			_message = ""
			_refresh()
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		if button.pressed:
			_pressing = true
			_press_pos = button.position
		elif _pressing:
			_pressing = false
			# Soltar longe do ponto de pressão é arraste da câmera, não clique.
			if button.position.distance_to(_press_pos) <= CLICK_TOLERANCE:
				_on_click(button.position)


## Converte posição de tela do evento em célula de grade (usa o evento, não o cursor do sistema).
func _on_click(screen_pos: Vector2) -> void:
	var world := get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	var cell := IsoProjection.screen_to_grid(to_local(world), Vector2(map_config.tile_size))
	var idx := manager.point_index_at_cell(cell)
	if idx < 0:
		_message = "Nenhum ponto de extração aqui."
		_refresh()
		return
	var err: String
	if manager.get_installation_at_point(idx) == null:
		err = manager.place(idx, selected_type)
	else:
		err = manager.demolish(idx)
	# Sucesso é comunicado pelo painel de feedback; aqui só erros.
	_message = "" if err == "" else ERROR_TEXT.get(err, err)
	_refresh()


func _refresh() -> void:
	queue_redraw()
	if _status_label != null and manager != null:
		_status_label.text = _status_text()


func _status_text() -> String:
	var lines := PackedStringArray()
	lines.append("Selecionado: %s   [1 minério | 2 biomassa | 3 energia]" % ConstructionConfig.TYPE_LABELS[selected_type])
	lines.append("Biomassa %d   Energia %d   Minério %d" % [
		manager.stock["biomass"], manager.stock["energy"], manager.stock["ore"]])
	lines.append("Clique num ponto para construir; clique numa instalação ativa para desmontar.")
	if _message != "":
		lines.append(_message)
	return "\n".join(lines)


func _draw() -> void:
	if manager == null or map_config == null:
		return
	var tile := Vector2(map_config.tile_size)

	for i in manager.points.size():
		var color := ore_point_color if manager.points[i].kind == "ore" else biomass_point_color
		_draw_area(manager.footprint_for(i), tile, color)

	for inst in manager.installations:
		var color := implanting_color
		match inst.state:
			Installation.State.ACTIVE:
				color = active_color
			Installation.State.DEMOLISHING:
				color = demolishing_color
			Installation.State.INACTIVE:
				color = inactive_color
		_draw_area(inst.footprint, tile, color)


func _draw_area(area: Rect2i, tile: Vector2, color: Color) -> void:
	var x0 := area.position.x - 0.5
	var y0 := area.position.y - 0.5
	var x1 := area.end.x - 0.5
	var y1 := area.end.y - 0.5
	var corners := PackedVector2Array([
		IsoProjection.grid_to_screen(Vector2(x0, y0), tile),
		IsoProjection.grid_to_screen(Vector2(x1, y0), tile),
		IsoProjection.grid_to_screen(Vector2(x1, y1), tile),
		IsoProjection.grid_to_screen(Vector2(x0, y1), tile),
	])
	draw_colored_polygon(corners, color)
	var outline := corners.duplicate()
	outline.append(corners[0])
	draw_polyline(outline, outline_color, 1.5)
