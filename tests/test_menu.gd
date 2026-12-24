## Testes do menu contextual por toque e mouse. Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_menu.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"

const VIEW := Vector2(1280, 720)
## Canto do módulo de terreno livre usado nos testes (módulo (3,0)).
const TERRAIN_CELL := Vector2i(12, 0)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	# Adiado: nós adicionados em _initialize podem não receber _ready; a camada depende dele.
	_run.call_deferred()


func _run() -> void:
	_test_option_sets_by_location()
	_test_installation_actions()
	_test_dynamic_size()
	_test_menu_ui_choice_and_cancel()
	_test_layer_point_menu()
	_test_layer_terrain_menu()
	_test_layer_installation_menu()
	_test_layer_mouse_path_and_single_menu()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Configuração sem a exigência do Centro de Pesquisa: aqui se testa posição e interface. A exigência é coberta por test_upgrade.gd.
func _con_free() -> ConstructionConfig:
	var cfg := (load(CON_PATH) as ConstructionConfig).duplicate() as ConstructionConfig
	cfg.research_required_types = PackedStringArray()
	return cfg


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _manager() -> ConstructionManager:
	return ConstructionManager.create(load(MAP_PATH) as MapConfig, _con_free(),
		load(ECON_PATH) as EconomyConfig)


func _kinds(actions: Array[Dictionary]) -> Array:
	var out := []
	for a in actions:
		out.append(a.get("type_id", a.get("resource", a.get("kind", ""))))
	return out


func _build_types(actions: Array[Dictionary]) -> Array:
	var out := []
	for a in actions:
		if a.kind == "build":
			out.append(a.type_id)
	return out


# --- Opções por local ------------------------------------------------------------

func _test_option_sets_by_location() -> void:
	var m := _manager()

	var ore := ConstructionMenu.free_point_actions(m, 0)
	_check(_build_types(ore) == ["ore_extractor"], "ponto de minério deve oferecer somente o extrator")

	var bio := ConstructionMenu.free_point_actions(m, 2)
	_check(_build_types(bio) == ["biomass_producer", "generator"], "ponto de biomassa deve oferecer produtor e gerador")

	var terrain := ConstructionMenu.free_terrain_actions(m, TERRAIN_CELL)
	var types := _build_types(terrain)
	_check(types.size() == 8, "terreno livre deve oferecer 8 tipos (4 torres + 4 auxiliares), recebido %d" % types.size())
	_check(not types.has("ore_extractor") and not types.has("generator") and not types.has("biomass_producer"),
		"terreno livre não deve oferecer produção")
	_check(terrain.all(func(a): return a.enabled), "terreno livre com recursos deve ter todas as opções habilitadas")

	m.stock["ore"] = 0
	var poor := ConstructionMenu.free_terrain_actions(m, TERRAIN_CELL)
	_check(not poor[0].enabled and poor[0].reason == "insufficient_resources",
		"opção sem recursos deve aparecer desabilitada, com o motivo")


func _test_installation_actions() -> void:
	var m := _manager()
	_check(m.place_on_terrain(TERRAIN_CELL, "matter_converter") == "", "conversor deve ser construído")
	var id := m.installation_at_cell(TERRAIN_CELL).id
	_check(ConstructionMenu.installation_actions(m, id).is_empty(), "conversor implantando não tem ações")
	m.advance(10.0)
	var conv := ConstructionMenu.installation_actions(m, id)
	_check(conv.size() == 5 and conv[0].kind == "convert" and conv[1].kind == "convert", "conversor ativo: 2 conversões + evoluir + desligar + desmontar")
	_check(conv[4].kind == "demolish" and conv[4].enabled, "conversor vazio pode ser desmontado")

	m.converter_enqueue_by_id(id, "biomass")
	var pending := ConstructionMenu.installation_actions(m, id)
	_check(not pending[pending.size() - 1].enabled, "desmontar com fila pendente deve aparecer desabilitado")

	m.place_on_terrain(Vector2i(16, 0), "space_elevator")
	var eid := m.installation_at_cell(Vector2i(16, 0)).id
	m.advance(10.0)
	var elev := ConstructionMenu.installation_actions(m, eid)
	_check(elev.size() == 6 and elev[0].kind == "send", "elevador ativo: 3 envios + evoluir + desligar + desmontar")

	m.place(3, "generator")
	var gid := m.installation_at_cell(Vector2i(16, 20)).id
	m.advance(10.0)
	var gen := ConstructionMenu.installation_actions(m, gid)
	_check(gen.size() == 3 and gen[0].kind == "upgrade" and gen[1].kind == "power" and gen[2].kind == "demolish",
		"gerador ativo: evoluir + desligar + desmontar")


# --- Tamanho e posição dinâmicos -------------------------------------------------------

func _test_dynamic_size() -> void:
	_check(ConstructionMenu.BUTTON_MIN_WIDTH >= 48.0 and ConstructionMenu.BUTTON_HEIGHT >= 48.0,
		"botões devem ter no mínimo 48 px (área de toque)")
	_check(ConstructionMenu.columns_for(1, 1000.0) == 1, "um item deve usar 1 coluna")
	_check(ConstructionMenu.columns_for(9, 1280.0 - 56.0) >= 4, "muitos itens devem usar várias colunas")
	_check(ConstructionMenu.columns_for(9, 260.0) == 1, "largura estreita deve reduzir para 1 coluna")
	_check(ConstructionMenu.columns_for(3, 2000.0) == 3, "colunas nunca passam do número de itens")

	var few := _open_standalone(ConstructionMenu.free_point_actions(_manager(), 2))
	var many := _open_standalone(ConstructionMenu.free_terrain_actions(_manager(), TERRAIN_CELL))
	var few_size: Vector2 = few.size
	var many_size: Vector2 = many.size
	_check(many_size.x > few_size.x, "menu com mais opções deve ser mais largo (%s x %s)" % [many_size, few_size])
	_check(many_size.y > few_size.y, "menu com mais opções deve ser mais alto")
	_check(many.action_button_count() == 8 and few.action_button_count() == 2, "contagem de botões deve bater com as opções")
	_check(many_size.x <= VIEW.x and many_size.y <= VIEW.y, "menu não deve passar da área visível")
	few.queue_free()
	many.queue_free()


func _open_standalone(actions: Array[Dictionary]) -> ConstructionMenu:
	var menu := ConstructionMenu.new()
	root.add_child(menu)
	menu.open("Teste", actions, Vector2(640, 360), VIEW, [])
	return menu


# --- UI: escolha, cancelamento, fechamento -------------------------------------------

func _test_menu_ui_choice_and_cancel() -> void:
	var menu := ConstructionMenu.new()
	root.add_child(menu)
	var actions: Array[Dictionary] = [
		{"kind": "build", "type_id": "generator", "label": "Gerador de energia", "enabled": true, "reason": ""},
		{"kind": "build", "type_id": "biomass_producer", "label": "Produtor de biomassa", "enabled": false, "reason": "insufficient_resources"},
	]
	var chosen := []
	var closed_count := [0]
	menu.action_chosen.connect(func(a): chosen.append(a))
	menu.closed.connect(func(): closed_count[0] += 1)

	menu.open("Ponto de biomassa", actions, Vector2(400, 300), VIEW, [])
	_check(menu.is_open() and menu.visible, "menu deve abrir")
	var buttons := menu._grid.get_children()
	_check(buttons.size() == 3, "2 opções + Cancelar (3 botões), recebido %d" % buttons.size())
	_check(buttons[1].disabled, "opção sem recursos deve estar desabilitada")
	buttons[1].pressed.emit()
	_check(chosen.is_empty(), "botão desabilitado não pode disparar escolha")
	_check(menu.is_open(), "botão desabilitado não fecha o menu")

	buttons[0].pressed.emit()
	_check(chosen.size() == 1 and chosen[0].type_id == "generator", "escolher opção deve emitir a ação")
	_check(not menu.is_open() and not menu.visible, "escolher opção deve fechar o menu")
	_check(closed_count[0] == 0, "escolher opção não é cancelamento (sem sinal closed)")

	menu.open("Ponto de biomassa", actions, Vector2(400, 300), VIEW, [])
	buttons = menu._grid.get_children()
	buttons[buttons.size() - 1].pressed.emit()
	_check(not menu.is_open(), "Cancelar deve fechar o menu")
	_check(closed_count[0] == 1 and chosen.size() == 1, "Cancelar emite closed e não emite ação")

	menu.open("Ponto de biomassa", actions, Vector2(400, 300), VIEW, [])
	menu.position = Vector2(100, 100)
	_check(menu.contains_screen_point(menu.position + Vector2(5, 5)), "toque sobre o menu deve ser reconhecido")
	_check(not menu.contains_screen_point(Vector2(5, 5)), "toque fora do menu não é reconhecido como dentro")
	menu.close(true)
	_check(closed_count[0] == 2, "toque fora (fechar) deve emitir closed")
	menu.close(true)
	_check(closed_count[0] == 2, "fechar um menu já fechado não emite de novo")
	menu.queue_free()


# --- Camada: toque em ponto, terreno e instalação ---------------------------------------

func _build_scene() -> Array:
	# Ordem igual à cena real: o HUD (com Menu) existe antes da camada entrar na árvore.
	var main := Node2D.new()
	var hud := CanvasLayer.new()
	hud.name = "Hud"
	var menu := ConstructionMenu.new()
	menu.name = "Menu"
	hud.add_child(menu)
	var layer := ConstructionLayer.new()
	layer.name = "Construction"
	layer.map_config = load(MAP_PATH) as MapConfig
	layer.construction_config = _con_free()
	layer.economy_config = load(ECON_PATH) as EconomyConfig
	main.add_child(layer)
	main.add_child(hud)
	root.add_child(main)
	return [main, layer, menu]


func _buttons(menu: ConstructionMenu) -> Array:
	return menu._grid.get_children()


func _layer_tap_point(layer: ConstructionLayer, idx: int) -> void:
	layer.process_tap(layer.point_screen_center(idx))


func _test_layer_point_menu() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]
	_check(layer.manager != null, "camada deve criar o gerenciador")

	_layer_tap_point(layer, 0)
	_check(menu.is_open(), "tocar em ponto livre deve abrir o menu")
	_check(_buttons(menu).size() == 2, "ponto de minério: extrator + Cancelar")

	layer.process_tap(Vector2(5, 700))
	_check(not menu.is_open(), "tocar fora do menu deve fechá-lo")

	# Escolher o tipo abre a pré-visualização; só Confirmar constrói e debita.
	var stock_before: int = layer.manager.stock["ore"]
	_layer_tap_point(layer, 0)
	_buttons(menu)[0].pressed.emit()
	_check(menu.is_open() and not layer._preview.is_empty(), "escolher o tipo deve abrir a pré-visualização")
	_check(layer.manager.get_installation_at_point(0) == null and layer.manager.stock["ore"] == stock_before,
		"pré-visualização não constrói nem debita")
	_buttons(menu)[0].pressed.emit()
	_check(layer.manager.get_installation_at_point(0) != null, "confirmar deve construir no ponto")
	_check(layer.manager.stock["ore"] == stock_before - 50, "construção confirmada debita o custo")

	# Cancelar não gasta nada.
	var parts2 := _build_scene()
	var l2: ConstructionLayer = parts2[1]
	var m2: ConstructionMenu = parts2[2]
	var before2: int = l2.manager.stock["ore"]
	_layer_tap_point(l2, 0)
	_buttons(m2)[_buttons(m2).size() - 1].pressed.emit()
	_check(l2.manager.installations.is_empty() and l2.manager.stock["ore"] == before2, "cancelar não constrói nem gasta")


func _test_layer_terrain_menu() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]

	# Toque na célula exata (1×1 no centro) para não cair numa vizinha.
	var center := layer.area_screen_center(Rect2i(TERRAIN_CELL, Vector2i.ONE))
	layer.process_tap(center)
	_check(menu.is_open() and layer._target.kind == "terrain", "tocar no terreno livre deve abrir menu de terreno")
	_check(_buttons(menu).size() == 9, "terreno livre: 8 tipos + Cancelar")
	_check(layer._selection == Rect2i(TERRAIN_CELL, layer.manager.config.footprint_size), "área tocada deve ficar selecionada")

	var tower_btn: Button = _buttons(menu)[0]
	tower_btn.pressed.emit()
	_check(menu.is_open() and not layer._preview.is_empty(), "escolher torre deve abrir a pré-visualização")
	_check(layer.manager.installation_at_cell(TERRAIN_CELL) == null, "pré-visualização não deve construir")
	_buttons(menu)[0].pressed.emit()
	_check(layer.manager.installation_at_cell(TERRAIN_CELL) != null, "confirmar deve construir no terreno livre")
	_check(not layer._has_selection and layer._preview.is_empty(), "após confirmar, seleção e pré-visualização devem ser limpas")

	# Terreno sobre o caminho: o menu não deve oferecer nada habilitado (todas bloqueadas pelo caminho).
	var path_center := layer.area_screen_center(Rect2i(Vector2i(3, 5), Vector2i.ONE))
	layer.process_tap(path_center)
	_check(menu.is_open() and _buttons(menu)[0].disabled, "terreno no caminho deve oferecer opções desabilitadas")
	layer.process_tap(Vector2(5, 700))
	_check(not menu.is_open(), "tocar fora fecha o menu de terreno")
	_check(not layer._has_selection, "fechar o menu limpa a seleção")


func _test_layer_installation_menu() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]
	layer.manager.place_on_terrain(TERRAIN_CELL, "laser")

	var center := layer.area_screen_center(Rect2i(TERRAIN_CELL, layer.manager.config.footprint_size))
	layer.process_tap(center)
	_check(not menu.is_open(), "torre em implantação não abre menu de ações")
	_check(layer._message.begins_with("Em andamento"), "torre em implantação deve informar o progresso")

	layer.manager.advance(10.0)
	layer.process_tap(center)
	_check(menu.is_open() and layer._target.kind == "installation", "torre ativa abre menu de ações")
	_check(_buttons(menu).size() == 4, "torre ativa: evoluir + desligar + desmontar + Cancelar")
	_check(_buttons(menu)[0].disabled and _buttons(menu)[0].text.contains("Requer Centro de Pesquisa N2"),
		"evoluir sem Centro deve aparecer desabilitado com o motivo no botão")
	_buttons(menu)[1].pressed.emit()
	_check(layer.manager.installation_at_cell(TERRAIN_CELL).manual_off, "Desligar pelo menu deve desligar a torre")
	layer.process_tap(center)
	_check(_buttons(menu)[1].text == "Ligar", "torre desligada deve oferecer Ligar")
	_buttons(menu)[1].pressed.emit()
	_check(layer.manager.installation_at_cell(TERRAIN_CELL).state == Installation.State.ACTIVE, "Ligar deve religar")
	layer.process_tap(center)
	_buttons(menu)[2].pressed.emit()
	_check(layer.manager.installation_at_cell(TERRAIN_CELL).state == Installation.State.DEMOLISHING,
		"desmontar pelo menu deve iniciar a desmontagem")


func _test_layer_mouse_path_and_single_menu() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]

	# Clique de mouse (press + release no mesmo lugar) pelo caminho de entrada da camada.
	var pos0 := layer.point_screen_center(0)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = pos0
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = pos0
	layer._unhandled_input(press)
	layer._unhandled_input(release)
	_check(menu.is_open() and layer._target.index == 0, "clique de mouse deve abrir o menu do ponto")

	# Arraste (release longe do press) não é toque.
	menu.close(false)
	layer._clear_target()
	var drag_end := InputEventMouseButton.new()
	drag_end.button_index = MOUSE_BUTTON_LEFT
	drag_end.pressed = false
	drag_end.position = pos0 + Vector2(80, 0)
	layer._unhandled_input(press)
	layer._unhandled_input(drag_end)
	_check(not menu.is_open(), "arraste não pode abrir menu")

	# Só um menu por vez: com menu aberto, tocar outro local só fecha; o toque seguinte abre o novo.
	layer.process_tap(pos0)
	var terrain_point := layer.area_screen_center(Rect2i(TERRAIN_CELL, Vector2i.ONE))
	layer.process_tap(terrain_point)
	_check(not menu.is_open(), "toque fora com menu aberto deve apenas fechá-lo")
	layer.process_tap(terrain_point)
	_check(menu.is_open() and layer._target.kind == "terrain", "toque seguinte deve abrir o novo local")
	_check(_buttons(menu).size() == 9 and not layer._target.is_empty(), "apenas um menu aberto por vez")
	menu.close(true)
