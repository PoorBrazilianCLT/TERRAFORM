## Camada de construção: desenha pontos e instalações e encaminha os toques.
## Construção por módulo 4×4: toque no módulo → menu de tipos → pré-visualização (verde/vermelho) → Confirmar.
## Nada é debitado antes de Confirmar. Não contém regras: validação e execução são do ConstructionManager.
## Toque, clique de mouse e teclas passam pelo mesmo caminho (process_tap). Teclas são complemento.
class_name ConstructionLayer
extends Node2D

const CLICK_TOLERANCE := 10.0

const QUICK_KEYS := {
	KEY_1: "ore_extractor",
	KEY_2: "biomass_producer",
	KEY_3: "generator",
}

@export var map_config: MapConfig
@export var construction_config: ConstructionConfig
@export var economy_config: EconomyConfig

## Cores de apresentação das áreas (PROVISIONAL, sem assets).
@export var implanting_color := Color(0.60, 0.60, 0.60, 0.55)
@export var active_color := Color(0.30, 0.90, 1.00, 0.95)
@export var demolishing_color := Color(0.90, 0.35, 0.25, 0.70)
@export var inactive_color := Color(0.85, 0.65, 0.20, 0.70)
@export var outline_color := Color(0, 0, 0, 0.6)
@export var selection_color := Color(1, 1, 1, 0.9)
@export var valid_color := Color(0.30, 1.00, 0.45)
@export var invalid_color := Color(1.00, 0.30, 0.25)

var manager: ConstructionManager
## Alcance em blocos por (type_id, level), informado pela camada de combate. Vazio = sem círculo a proteger.
var range_lookup := Callable()
## Tipo definido por atalho de teclado. Vazio = toque sempre abre o menu.
var quick_type := ""
## Último aviso mostrado (também enviado ao painel de avisos do HUD).
var _message := ""

var _pressing := false
var _press_pos := Vector2.ZERO
var _hud: HudPanels
var _menu: ConstructionMenu
## Alvo do menu aberto: {kind: "point", index, module} | {kind: "terrain", cell, module} |
## {kind: "installation", id} | {kind: "preview"}. Vazio = nenhum.
var _target: Dictionary = {}
## Área destacada enquanto o menu está aberto (módulo ou instalação).
var _selection := Rect2i()
var _has_selection := false
var _selection_tint := Color.WHITE
## Pré-visualização: {module: Vector2i, type_id: String}. Vazio = nenhuma. Nada é debitado enquanto existir.
var _preview: Dictionary = {}


func _ready() -> void:
	manager = ConstructionManager.create(map_config, construction_config, economy_config)
	_hud = get_node_or_null("../Hud/HudPanels") as HudPanels
	_menu = get_node_or_null("../Hud/Menu") as ConstructionMenu
	if manager == null:
		_report_text("Erro de configuração: veja o console.")
	else:
		# Diferido: o painel de avisos é criado no _ready do HUD, que roda depois deste.
		call_deferred("_bind_feedback")
		if _hud != null:
			_hud.quick_send.connect(quick_send)
			_hud.quick_convert.connect(quick_convert)
		if _menu != null:
			_menu.action_chosen.connect(_on_action_chosen)
			_menu.closed.connect(_on_menu_closed)
	_refresh()


signal power_toggled(on: bool)
signal batch_queued


func _bind_feedback() -> void:
	var feedback := _feedback()
	if feedback != null and manager != null:
		feedback.bind(manager)


func _process(delta: float) -> void:
	if manager == null:
		return
	_time += delta
	for id: int in _recoil.keys():
		_recoil[id] -= delta * 6.0
		if _recoil[id] <= 0.0:
			_recoil.erase(id)
	for id: int in _aim:
		var now := tower_angle(id)
		var turn := wrapf(_aim[id] - now, -PI, PI)
		# Acelera e freia: rápido quando longe, suave ao chegar.
		_shown[id] = now + clampf(turn * minf(delta * 14.0, 1.0), -delta * TAU * 1.5, delta * TAU * 1.5)
	manager.advance(delta)
	_preload_turrets()
	_refresh()


var _preloaded := {}


## Carrega as 32 direções quando a torre é colocada (por tipo e nível), para não engasgar ao girar.
func _preload_turrets() -> void:
	for inst: Installation in manager.installations:
		if not ConstructionArt.TOWER_TYPES.has(inst.type_id):
			continue
		var key := ConstructionArt.turret_sprite(inst.type_id, 0, inst.level)
		if _preloaded.has(key):
			continue
		_preloaded[key] = true
		for direction in ConstructionArt.TURRET_DIRECTIONS:
			SpriteBook.texture(ConstructionArt.turret_sprite(inst.type_id, direction, inst.level))


## Relógio das animações (para na pausa).
var _time := 0.0
## Torres: id -> ângulo desejado (radianos na grade) e recuo do último tiro.
const REST_ANGLE := PI * 0.25
var _aim := {}
var _recoil := {}
## Ângulo desenhado, que gira aos poucos até o alvo.
var _shown := {}


## Vira a torre para o alvo (só apresentação; chamado pela camada de combate).
func aim_tower(inst: Installation, target: Vector2) -> void:
	_aim[inst.id] = (target - ConstructionArt.center_of(inst.footprint)).angle()


## No disparo, a arma vira na hora para o alvo (só apresentação).
func snap_tower(inst: Installation, target: Vector2) -> void:
	aim_tower(inst, target)
	_shown[inst.id] = _aim[inst.id]


## Recuo de um disparo (só apresentação).
func kick_tower(inst: Installation) -> void:
	_recoil[inst.id] = 1.0


func tower_angle(inst_id: int) -> float:
	return _shown.get(inst_id, REST_ANGLE)


func tower_direction(inst_id: int) -> int:
	return ConstructionArt.turret_frame(tower_angle(inst_id))


func _unhandled_input(event: InputEvent) -> void:
	if manager == null:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if QUICK_KEYS.has(key.keycode):
			quick_type = QUICK_KEYS[key.keycode]
			_report_text("Atalho ativo: %s. Toque em um módulo livre." % ConstructionConfig.TYPE_LABELS[quick_type])
		elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
			confirm_preview()
		elif key.keycode == KEY_ESCAPE:
			_cancel_all()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.index == 0:
			_handle_pointer(touch.pressed, touch.position)
		else:
			# Segundo dedo: é gesto de zoom, não toque de construção.
			_pressing = false
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		# Mouse emulado a partir do toque chega com device de emulação: o toque real já foi tratado acima.
		if button.device == InputEvent.DEVICE_ID_EMULATION or button.button_index != MOUSE_BUTTON_LEFT:
			return
		_handle_pointer(button.pressed, button.position)


## Toque ou clique: registra a pressão e, na soltura perto do ponto, dispara process_tap.
func _handle_pointer(pressed: bool, pos: Vector2) -> void:
	if pressed:
		_pressing = true
		_press_pos = pos
	elif _pressing:
		_pressing = false
		# Soltar longe do ponto de pressão é arraste da câmera, não toque.
		# Toque nos painéis (pausa, velocidade) não chega ao mapa.
		if pos.distance_to(_press_pos) <= CLICK_TOLERANCE and not _reserved_rects().any(func(r: Rect2) -> bool: return r.has_point(pos)):
			process_tap(pos)


## Fim da fase: fecha o menu e deixa de aceitar toques e teclas.
func stop_input() -> void:
	_cancel_all()
	set_process_unhandled_input(false)


## Ponto de entrada único para toque e clique. Coordenadas de tela do evento.
func process_tap(screen_pos: Vector2) -> void:
	if manager == null:
		return
	if _menu != null and _menu.contains_screen_point(screen_pos):
		return
	# Toque fora de um menu aberto só o fecha (e cancela a pré-visualização); o próximo toque abre outro local.
	if _menu != null and _menu.is_open():
		_menu.close(false)
		_cancel_all()
		return

	var grid := grid_at_screen(screen_pos)
	var cell := Vector2i(roundi(grid.x), roundi(grid.y))
	if not manager.is_inside_grid(cell):
		return

	# 1) Instalação que ocupa a célula (qualquer local). Não exige toque dentro do módulo.
	var inst := manager.installation_at_cell(cell)
	if inst != null:
		_open_installation_menu(inst)
		return

	# 2) Linha divisória: a construção não é iniciada.
	var size := manager.module_size()
	if ModuleGrid.is_on_divider(grid, size, manager.config.divider_tolerance):
		_report_text("Toque dentro de um módulo para construir.")
		return

	# 3) Módulo: ponto de extração ou terreno livre.
	var module := ModuleGrid.module_of(cell, size)
	if quick_type != "":
		_start_preview(module, quick_type)
		return
	var idx := manager.point_index_at_cell(cell)
	if idx >= 0:
		_open_point_menu(idx)
	else:
		_open_terrain_menu(ModuleGrid.origin_of(module, size))


## Coordenada de grade fracionária sob a posição de tela (pode estar fora do mapa).
func grid_at_screen(screen_pos: Vector2) -> Vector2:
	var world := get_viewport().get_canvas_transform().affine_inverse() * screen_pos
	return IsoProjection.screen_to_grid_f(to_local(world), Vector2(map_config.tile_size))


## Célula da grade sob a posição de tela (pode estar fora do mapa).
func cell_at_screen(screen_pos: Vector2) -> Vector2i:
	var g := grid_at_screen(screen_pos)
	return Vector2i(roundi(g.x), roundi(g.y))


## Posição de tela de um ponto da grade (coordenadas fracionárias).
func grid_point_screen(grid_pos: Vector2) -> Vector2:
	var world := IsoProjection.grid_to_screen(grid_pos, Vector2(map_config.tile_size))
	return get_viewport().get_canvas_transform() * to_global(world)


## Posição de tela do centro de uma área (em células).
func area_screen_center(area: Rect2i) -> Vector2:
	return grid_point_screen(Vector2(area.position) + Vector2(area.size - Vector2i.ONE) * 0.5)


func point_screen_center(idx: int) -> Vector2:
	return area_screen_center(manager.footprint_for(idx))


func _open_point_menu(idx: int) -> void:
	var actions := ConstructionMenu.free_point_actions(manager, idx)
	var kind := "minério" if manager.points[idx].kind == "ore" else "biomassa"
	var area := manager.footprint_for(idx)
	var module := ModuleGrid.module_of(manager.points[idx].anchor, manager.module_size())
	_open_menu({"kind": "point", "index": idx, "module": module}, "Ponto de %s" % kind, actions,
		area, _tint_for_actions(actions))


func _open_terrain_menu(origin: Vector2i) -> void:
	var actions := ConstructionMenu.free_terrain_actions(manager, origin)
	var area := Rect2i(origin, manager.config.footprint_size)
	var module := ModuleGrid.module_of(origin, manager.module_size())
	_open_menu({"kind": "terrain", "cell": origin, "module": module}, "Terreno livre", actions,
		area, _tint_for_actions(actions))


func _open_installation_menu(inst: Installation) -> void:
	var actions := ConstructionMenu.installation_actions(manager, inst.id)
	if actions.is_empty():
		_report_text("Em andamento: %d%%." % int(manager.get_progress(inst) * 100.0))
		return
	var title := "%s N%d (%s)" % [ConstructionConfig.TYPE_LABELS.get(inst.type_id, inst.type_id), inst.level, _state_text(inst)]
	_open_menu({"kind": "installation", "id": inst.id}, title, actions, inst.footprint, selection_color)


## Construção selecionada ou em pré-visualização: {type_id, level, footprint}. Vazio = nenhuma.
## Usado pela camada de combate para mostrar o alcance das torres.
func highlighted_building() -> Dictionary:
	if manager == null:
		return {}
	if not _preview.is_empty():
		var origin := ModuleGrid.origin_of(_preview.module, manager.module_size())
		return {"type_id": _preview.type_id, "level": 1, "footprint": Rect2i(origin, manager.config.footprint_size)}
	if _target.get("kind", "") == "installation":
		var inst := manager.installation_by_id(_target.id)
		if inst != null:
			return {"type_id": inst.type_id, "level": inst.level, "footprint": inst.footprint}
	return {}


## Retângulo de tela do círculo de alcance da torre destacada, para o menu não cobri-lo. Vazio = não é torre.
func _range_rect() -> Rect2:
	var building := highlighted_building()
	if building.is_empty() or not range_lookup.is_valid():
		return Rect2()
	var reach: float = range_lookup.call(building.type_id, building.level)
	if reach <= 0.0:
		return Rect2()
	var half := Vector2(map_config.tile_size) * 0.5 * reach * sqrt(2.0) * get_viewport().get_canvas_transform().get_scale()
	return Rect2(area_screen_center(building.footprint) - half, half * 2.0)


## Verde se algum tipo do módulo pode ser construído; vermelho se nenhum.
func _tint_for_actions(actions: Array[Dictionary]) -> Color:
	for a in actions:
		if a.get("enabled", false):
			return valid_color
	return invalid_color


func _open_menu(target: Dictionary, title: String, actions: Array[Dictionary], area: Rect2i, tint: Color) -> void:
	if _menu == null:
		_report_text("Menu indisponível.")
		return
	_target = target
	_selection = area
	_has_selection = true
	_selection_tint = tint
	_menu.open(title, actions, area_screen_center(area), get_viewport().get_visible_rect().size, _reserved_rects(), _range_rect())
	_refresh()


## Inicia a pré-visualização: destaca o módulo e abre o menu com Confirmar e Cancelar. Não debita.
func _start_preview(module: Vector2i, type_id: String) -> void:
	if manager == null:
		return
	_preview = {"module": module, "type_id": type_id}
	var err := manager.validate_module(module, type_id)
	var actions: Array[Dictionary] = [ConstructionMenu.confirm_action(manager, module, type_id)]
	var origin := ModuleGrid.origin_of(module, manager.module_size())
	var area := Rect2i(origin, manager.config.footprint_size)
	var title := ConstructionMenu.preview_title(manager.config, type_id, err)
	var tint := valid_color if err == "" else invalid_color
	_open_menu({"kind": "preview"}, title, actions, area, tint)
	_report_text("Pré-visualização: %s. Confirme para construir." % ConstructionConfig.TYPE_LABELS.get(type_id, type_id)
		if err == "" else ConstructionMenu.error_text(err))


## Confirma a pré-visualização: única etapa que valida de novo e debita os recursos.
func confirm_preview() -> void:
	if _preview.is_empty() or manager == null:
		return
	var module: Vector2i = _preview.module
	var type_id: String = _preview.type_id
	_preview = {}
	if _menu != null:
		_menu.close(false)
	_clear_target()
	var err := manager.place_module(module, type_id)
	_report(err, "Construção iniciada: %s." % ConstructionConfig.TYPE_LABELS.get(type_id, type_id))


## Cancela a pré-visualização (nada é gasto) e fecha o menu, se estiver aberto.
func _cancel_all() -> void:
	_preview = {}
	if _menu != null and _menu.is_open():
		_menu.close(false)
	_clear_target()
	_refresh()


func _clear_target() -> void:
	_target = {}
	_has_selection = false


## Áreas que o menu não deve cobrir: painéis fixos do HUD.
func _reserved_rects() -> Array[Rect2]:
	if _hud != null:
		return _hud.reserved_rects()
	return []


func _on_action_chosen(action: Dictionary) -> void:
	if manager == null:
		return
	match action.get("kind", ""):
		"build":
			# Escolher o tipo abre a pré-visualização; a construção só começa na confirmação.
			if _target.has("module"):
				_start_preview(_target.module, action.type_id)
			return
		"confirm":
			confirm_preview()
			return
	if _target.is_empty():
		return
	var err := ""
	var ok := ""
	match action.get("kind", ""):
		"demolish":
			err = manager.demolish_by_id(action.inst_id)
			ok = "Desmontagem iniciada."
		"upgrade":
			err = manager.upgrade_by_id(action.inst_id)
			ok = "Evolução iniciada."
		"power":
			err = manager.set_power(action.inst_id, action.on)
			if err == "":
				power_toggled.emit(action.on)
			ok = "Instalação ligada." if action.on else "Instalação desligada. Ela só religa pelo seu comando."
		"convert":
			err = manager.converter_enqueue_by_id(action.inst_id, action.resource)
			ok = "Lote enfileirado no conversor."
		"send":
			err = manager.elevator_send_by_id(action.inst_id, action.resource)
			if err == "":
				batch_queued.emit()
			ok = "Lote enfileirado para envio."
		_:
			err = "unknown_action"
	_clear_target()
	_report(err, ok)


## Envio rápido pelo painel da nave: um lote do recurso, sem abrir o menu do elevador.
func quick_send(resource: String) -> void:
	for inst in manager.installations:
		if manager.service_for(inst.id) is SpaceElevator:
			var err := manager.elevator_send_by_id(inst.id, resource)
			if err == "":
				batch_queued.emit()
			_report(err, "Lote de %s na fila." % ConstructionConfig.RESOURCE_LABELS[resource])
			return
	_report("not_elevator")


## Conversão rápida: o lote vai para o conversor ativo com mais vagas livres.
func quick_convert(resource: String) -> void:
	var best: Installation = null
	var best_free := 0
	for inst in manager.installations:
		var service = manager.service_for(inst.id)
		if service is MatterConverter and inst.state == Installation.State.ACTIVE:
			var free: int = manager.economy.config.converter_slots_for(inst.level) - service.queue.size()
			if best == null or free > best_free:
				best = inst
				best_free = free
	if best == null:
		_report("not_active")
		return
	var err := manager.converter_enqueue_by_id(best.id, resource)
	_report(err, "Lote de %s no conversor." % ConstructionConfig.RESOURCE_LABELS[resource])


func _on_menu_closed() -> void:
	_preview = {}
	_clear_target()
	_refresh()


func _report(err: String, ok_text := "") -> void:
	_report_text(ok_text if err == "" else ConstructionMenu.error_text(err))


## Envia o aviso ao painel de avisos (base esquerda). Sem HUD, guarda só em _message.
func _report_text(text: String) -> void:
	_message = text
	if _hud != null and text != "":
		_hud.show_message(text)
	_refresh()


func _feedback() -> ConstructionFeedback:
	if _hud == null:
		return null
	return _hud.feedback


func _state_text(inst: Installation) -> String:
	match inst.state:
		Installation.State.ACTIVE:
			return "ativa"
		Installation.State.INACTIVE:
			return "desligada por você" if inst.manual_off else "sem energia"
		Installation.State.DEMOLISHING:
			return "desmontando"
		Installation.State.UPGRADING:
			return "evoluindo"
		_:
			return "implantando"


func _refresh() -> void:
	queue_redraw()
	if _hud != null and manager != null and economy_config != null:
		_hud.refresh(manager, economy_config.elevator_phase_limit)


func _draw() -> void:
	if manager == null or map_config == null:
		return
	var tile := Vector2(map_config.tile_size)

	# Pontos de extração: minério com cristal azul; biomassa/energia com globo (cor pela instalação).
	for i in manager.points.size():
		if manager.get_installation_at_point(i) != null:
			continue
		var area := manager.footprint_for(i)
		var center := IsoProjection.grid_to_screen(ConstructionArt.center_of(area), tile)
		var bob := sin(_time * 2.2 + i * 1.7) * 5.0
		if manager.points[i].kind == "ore":
			SpriteBook.glow(self, center, Vector2(105, 56), Color(ConstructionArt.COLOR_ORE, 0.28 + 0.1 * sin(_time * 2.0 + i)))
			SpriteBook.draw(self, "prop_ore_node", center, 1.25)
		else:
			SpriteBook.glow(self, center, Vector2(100, 52), Color(0.8, 0.95, 1.0, 0.18))
			SpriteBook.draw(self, "prop_bio_node", center, 1.25)
			SpriteBook.glow(self, center + Vector2(0, -52.0), Vector2(40, 40), Color(0.85, 0.95, 1.0, 0.3 + bob * 0.03))

	# Instalações, de trás para a frente, para as da frente cobrirem as de trás.
	var ordered := manager.installations.duplicate()
	ordered.sort_custom(func(a: Installation, b: Installation) -> bool:
		return a.footprint.position.x + a.footprint.position.y < b.footprint.position.x + b.footprint.position.y)
	for inst: Installation in ordered:
		if inst.state != Installation.State.ACTIVE:
			_draw_area(inst.footprint, tile, _state_color(inst))
		var building := inst.state != Installation.State.ACTIVE and inst.state != Installation.State.UPGRADING
		var alpha := 0.55 if building else (1.0 if inst.state == Installation.State.ACTIVE else 0.85)
		ConstructionArt.draw_building(self, inst.footprint, tile, inst.type_id, alpha, _time,
			tower_direction(inst.id), _recoil.get(inst.id, 0.0), inst.level)
	# Selos e andamento por cima de todos os prédios.
	for inst: Installation in ordered:
		var base := _base_point(inst.footprint, tile) + Vector2(0, -tile.y * 0.6)
		if inst.state != Installation.State.ACTIVE:
			_draw_progress(base + Vector2(0, -24), manager.get_progress(inst), _state_color(inst))
		_draw_badge(base, inst.type_id, tile.y * 0.55)
		draw_string_outline(ThemeDB.fallback_font, base + Vector2(tile.x * 0.3, 5), "N%d" % inst.level,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
		draw_string(ThemeDB.fallback_font, base + Vector2(tile.x * 0.3, 5), "N%d" % inst.level,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	# Pré-visualização: módulo verde (válido) ou vermelho (inválido), com o nome acima.
	if not _preview.is_empty():
		var module: Vector2i = _preview.module
		var origin := ModuleGrid.origin_of(module, manager.module_size())
		var area := Rect2i(origin, manager.config.footprint_size)
		var ok := manager.validate_module(module, _preview.type_id) == ""
		var color := valid_color if ok else invalid_color
		draw_colored_polygon(_area_corners(area, tile), Color(color.r, color.g, color.b, 0.30))
		_draw_area_outline(area, tile, Color(color.r, color.g, color.b, 1.0))
		var name_pos := _base_point(area, tile) + Vector2(-tile.x * 0.5, -tile.y * 2.6)
		draw_string(ThemeDB.fallback_font, name_pos,
			ConstructionConfig.TYPE_LABELS.get(_preview.type_id, _preview.type_id),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)

	# Seleção: módulo tocado (verde/vermelho conforme haja opção válida) e nome só da construção escolhida.
	if _has_selection and _target.get("kind", "") != "preview":
		_draw_area_outline(_selection, tile, _selection_tint)
	if _target.get("kind", "") == "installation":
		var sel := manager.installation_by_id(_target.id)
		if sel != null:
			var label_pos := _base_point(sel.footprint, tile) + Vector2(-tile.x, -tile.y * 2.2)
			var label_text: String = ConstructionConfig.TYPE_LABELS.get(sel.type_id, sel.type_id)
			draw_string(ThemeDB.fallback_font, label_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


## Barra de andamento de obra, evolução ou desmontagem.
func _draw_progress(center: Vector2, ratio: float, color: Color) -> void:
	var size := Vector2(72, 8)
	var origin := center - size * 0.5
	draw_rect(Rect2(origin - Vector2(2, 2), size + Vector2(4, 4)), Color(0.02, 0.05, 0.08, 0.9))
	draw_rect(Rect2(origin, Vector2(size.x * clampf(ratio, 0.0, 1.0), size.y)), Color(color, 1.0))


## Selo hexagonal com o ícone da construção, na frente do prédio.
func _draw_badge(at: Vector2, type_id: String, radius: float) -> void:
	var category := ConstructionArt.category_for_type(type_id)
	var color := ConstructionArt.accent_color(category)
	var points := PackedVector2Array()
	for i in 6:
		points.append(at + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * radius)
	draw_colored_polygon(points, color.darkened(0.62))
	points.append(points[0])
	draw_polyline(points, color.lightened(0.15), 2.0, true)
	var names := {"machine_gun": "machine_gun", "laser": "laser", "flamethrower": "flamethrower",
		"missile_launcher": "missile_launcher", "ore_extractor": "ore_extractor", "biomass_producer": "biomass", "generator": "energy", "research_center": "research",
		"matter_converter": "converter", "space_elevator": "elevator", "recovery_station": "recovery"}
	var size := Vector2.ONE * radius * 1.25
	draw_texture_rect(UiStyle.icon(names.get(type_id, "tower")), Rect2(at - size * 0.5, size), false)


func _state_color(inst: Installation) -> Color:
	match inst.state:
		Installation.State.ACTIVE:
			return active_color
		Installation.State.DEMOLISHING:
			return demolishing_color
		Installation.State.INACTIVE:
			return inactive_color
	return implanting_color


## Vértice inferior de uma área isométrica (onde fica o ícone).
func _base_point(area: Rect2i, tile: Vector2) -> Vector2:
	return IsoProjection.grid_to_screen(Vector2(area.end.x - 0.5, area.end.y - 0.5), tile) + Vector2(0, -tile.y * 0.1)


## Área com preenchimento translúcido e contorno na cor do estado.
func _draw_area(area: Rect2i, tile: Vector2, color: Color) -> void:
	draw_colored_polygon(_area_corners(area, tile), Color(color.r, color.g, color.b, 0.22))
	_draw_area_outline(area, tile, Color(color.r, color.g, color.b, 0.95))


func _draw_area_outline(area: Rect2i, tile: Vector2, color: Color) -> void:
	var outline := _area_corners(area, tile)
	outline.append(outline[0])
	draw_polyline(outline, color, 1.5)


func _area_corners(area: Rect2i, tile: Vector2) -> PackedVector2Array:
	var x0 := area.position.x - 0.5
	var y0 := area.position.y - 0.5
	var x1 := area.end.x - 0.5
	var y1 := area.end.y - 0.5
	return PackedVector2Array([
		IsoProjection.grid_to_screen(Vector2(x0, y0), tile),
		IsoProjection.grid_to_screen(Vector2(x1, y0), tile),
		IsoProjection.grid_to_screen(Vector2(x1, y1), tile),
		IsoProjection.grid_to_screen(Vector2(x0, y1), tile),
	])
