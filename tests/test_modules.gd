## Testes da grade modular de construção, pré-visualização e entrada (toque, mouse, teclas). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_modules.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"

const VIEW := Vector2(1280, 720)
## Módulo livre (3,0): canto (12,0). Módulo de minério (1,0) e de biomassa (3,2) são de extração.
const FREE_MODULE := Vector2i(3, 0)
const FREE_ORIGIN := Vector2i(12, 0)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_module_grid()
	_test_module_rules()
	_test_preview_and_confirm()
	_test_preview_cancel_and_keys()
	_test_divider_tap_rejected()
	_test_touch_and_mouse_parity()
	_test_quick_key_preview_on_invalid_module()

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


# --- Grade modular (funções puras) ---------------------------------------------------

func _test_module_grid() -> void:
	_check(ModuleGrid.is_aligned(Vector2i(4, 8), 4), "canto (4,8) deve estar alinhado")
	_check(not ModuleGrid.is_aligned(Vector2i(4, 9), 4), "(4,9) não deve estar alinhado")
	_check(ModuleGrid.is_aligned(Vector2i(-4, 0), 4), "alinhamento vale também com coordenadas negativas")
	_check(ModuleGrid.module_of(Vector2i(7, 3), 4) == Vector2i(1, 0), "célula (7,3) pertence ao módulo (1,0)")
	_check(ModuleGrid.module_of(Vector2i(-1, 0), 4) == Vector2i(-1, 0), "célula (-1,0) pertence ao módulo (-1,0)")
	_check(ModuleGrid.origin_of(Vector2i(2, 1), 4) == Vector2i(8, 4), "origem do módulo (2,1) deve ser (8,4)")

	# Linhas divisórias: entre células 3 e 4 (em x = 3,5), com tolerância de 0,2.
	_check(ModuleGrid.is_on_divider(Vector2(3.5, 8.0), 4, 0.2), "ponto na divisória x=3,5 deve ser recusado")
	_check(ModuleGrid.is_on_divider(Vector2(3.65, 8.0), 4, 0.2), "a 0,15 da divisória deve ser recusado")
	_check(not ModuleGrid.is_on_divider(Vector2(3.0, 8.0), 4, 0.2), "centro de célula não é divisória")
	_check(not ModuleGrid.is_on_divider(Vector2(3.85, 8.0), 4, 0.2), "a 0,35 da divisória não é recusado")
	_check(ModuleGrid.is_on_divider(Vector2(-0.5, 0.0), 4, 0.2), "divisória também vale na borda do mapa")
	_check(not ModuleGrid.is_on_divider(Vector2(0.0, 0.5), 4, 0.2), "meio da célula não é divisória")


# --- Regras por módulo (manager) -------------------------------------------------------

func _test_module_rules() -> void:
	var m := _manager()
	var before: int = m.stock["ore"]
	m.validate_module(FREE_MODULE, "laser")
	_check(m.stock["ore"] == before, "validar não debita")

	_check(m.validate_module(FREE_MODULE, "laser") == "", "módulo livre deve aceitar torre")
	_check(m.validate_module(Vector2i(1, 1), "laser") == "footprint_on_path", "módulo da rota deve ser bloqueado")
	_check(m.validate_module(Vector2i(0, 1), "laser") == "footprint_on_path", "módulo da rota (0,1) deve ser bloqueado")
	# Minério no módulo (1,0); biomassa nos módulos (3,2) e (4,5).
	_check(m.validate_module(Vector2i(1, 0), "laser") == "type_not_allowed", "módulo de minério recusa instalação incompatível")
	_check(m.validate_module(Vector2i(1, 0), "ore_extractor") == "", "extrator deve ser aceito no módulo de minério")
	_check(m.validate_module(Vector2i(3, 2), "ore_extractor") == "type_not_allowed", "extrator não vai ao módulo de biomassa")
	_check(m.validate_module(Vector2i(3, 2), "biomass_producer") == "", "produtor deve ser aceito no módulo de biomassa")
	_check(m.validate_module(Vector2i(8, 0), "laser") == "footprint_out_of_grid", "módulo fora da grade deve ser bloqueado")
	_check(m.validate_module(Vector2i(-1, 0), "laser") == "footprint_out_of_grid", "módulo negativo deve ser bloqueado")

	_check(m.place_module(FREE_MODULE, "laser") == "", "construção no módulo livre deve iniciar")
	var inst := m.installation_at_cell(FREE_ORIGIN)
	_check(inst != null and inst.footprint == Rect2i(FREE_ORIGIN, Vector2i(4, 4)),
		"instalação deve ocupar exatamente o módulo (4×4 alinhado)")
	_check(m.validate_module(FREE_MODULE, "machine_gun") == "footprint_overlap", "módulo ocupado deve ser bloqueado")
	_check(m.place_module(FREE_MODULE, "machine_gun") == "footprint_overlap", "ocupado não pode ser instalado de novo")
	_check(m.installations.size() == 1, "a recusa não deve criar instalação")


# --- Pré-visualização e confirmação (camada) ---------------------------------------------

func _build_scene() -> Array:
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


func _press_label(menu: ConstructionMenu, label: String) -> bool:
	for b in menu._grid.get_children():
		if b is Button and b.text == label:
			b.pressed.emit()
			return true
	return false


func _module_center(layer: ConstructionLayer, module: Vector2i) -> Vector2:
	return layer.area_screen_center(Rect2i(ModuleGrid.origin_of(module, 4), Vector2i(4, 4)))


func _test_preview_and_confirm() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]
	var energy_before: int = layer.manager.stock["energy"]
	var ore_before: int = layer.manager.stock["ore"]

	layer.process_tap(_module_center(layer, FREE_MODULE))
	_check(menu.is_open() and layer._target.kind == "terrain", "tocar módulo livre abre o menu de terreno")
	_check(layer._selection == Rect2i(FREE_ORIGIN, Vector2i(4, 4)), "o módulo inteiro deve ser destacado")
	_check(layer._selection_tint == layer.valid_color, "módulo com opções válidas deve ficar verde")

	_check(_press_label(menu, "Laser"), "opção Laser deve existir no menu")
	_check(menu.is_open() and layer._preview.get("type_id", "") == "laser", "escolher tipo abre pré-visualização")
	_check(layer._preview.get("module", Vector2i(-1, -1)) == FREE_MODULE, "pré-visualização deve estar no módulo tocado")
	_check(layer.manager.installations.is_empty(), "pré-visualização não constrói")
	_check(layer.manager.stock["energy"] == energy_before and layer.manager.stock["ore"] == ore_before,
		"pré-visualização não debita recursos")
	var actions := menu._grid.get_children()
	_check(actions.size() == 2, "pré-visualização deve ter Confirmar e Cancelar")
	_check(not actions[0].disabled, "Confirmar deve estar habilitado em módulo válido")

	actions[0].pressed.emit()
	_check(layer.manager.installation_at_cell(FREE_ORIGIN) != null, "Confirmar deve construir o módulo")
	_check(layer.manager.stock["energy"] == energy_before - 50 and layer.manager.stock["ore"] == ore_before - 50,
		"Confirmar debita o custo (50 energia e 50 minério)")
	_check(layer._preview.is_empty() and not menu.is_open(), "após confirmar, pré-visualização e menu devem fechar")


func _test_preview_cancel_and_keys() -> void:
	# Cancelar pelo botão: nada é construído nem debitado.
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]
	var energy_before: int = layer.manager.stock["energy"]
	layer.process_tap(_module_center(layer, FREE_MODULE))
	_press_label(menu, "Laser")
	var buttons := menu._grid.get_children()
	buttons[buttons.size() - 1].pressed.emit()
	_check(layer.manager.installations.is_empty() and layer.manager.stock["energy"] == energy_before,
		"Cancelar a pré-visualização não constrói nem gasta")
	_check(layer._preview.is_empty() and not menu.is_open(), "Cancelar limpa a pré-visualização")

	# Escape cancela; Enter confirma (teclado como complemento).
	layer.process_tap(_module_center(layer, FREE_MODULE))
	_press_label(menu, "Laser")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	layer._unhandled_input(esc)
	_check(layer.manager.installations.is_empty() and layer._preview.is_empty(), "Escape cancela a pré-visualização")

	layer.process_tap(_module_center(layer, FREE_MODULE))
	_press_label(menu, "Laser")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	layer._unhandled_input(enter)
	_check(layer.manager.installation_at_cell(FREE_ORIGIN) != null, "Enter confirma a pré-visualização")

	# Toque fora com pré-visualização aberta cancela (nada gasto).
	var parts2 := _build_scene()
	var l2: ConstructionLayer = parts2[1]
	var m2: ConstructionMenu = parts2[2]
	var before2: int = l2.manager.stock["energy"]
	l2.process_tap(_module_center(l2, FREE_MODULE))
	_press_label(m2, "Laser")
	l2.process_tap(Vector2(5, 700))
	_check(l2.manager.installations.is_empty() and l2.manager.stock["energy"] == before2 and l2._preview.is_empty(),
		"tocar fora durante a pré-visualização cancela sem gastar")


# --- Linhas divisórias -------------------------------------------------------------------

func _test_divider_tap_rejected() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]
	var stock_before: int = layer.manager.stock["energy"]
	# Ponto exatamente sobre a divisória entre x=11 e x=12 (x = 11,5), y = 2.
	layer.process_tap(layer.grid_point_screen(Vector2(11.5, 2.0)))
	_check(not menu.is_open(), "toque em linha divisória não abre menu")
	_check(layer._message.begins_with("Toque dentro de um módulo"), "toque na divisória deve avisar o jogador")
	_check(layer.manager.installations.is_empty() and layer.manager.stock["energy"] == stock_before,
		"toque na divisória não inicia construção")

	# Com atalho de teclado ativo, a divisória continua recusada (não cria pré-visualização).
	layer.quick_type = "laser"
	layer.process_tap(layer.grid_point_screen(Vector2(11.5, 2.0)))
	_check(layer._preview.is_empty(), "atalho não pode criar pré-visualização numa divisória")


# --- Toque e mouse: mesmo caminho --------------------------------------------------------

func _test_touch_and_mouse_parity() -> void:
	var pos := _module_center_pos()
	var parts := _build_scene()
	var l_touch: ConstructionLayer = parts[1]
	var m_touch: ConstructionMenu = parts[2]
	var touch_press := InputEventScreenTouch.new()
	touch_press.index = 0
	touch_press.pressed = true
	touch_press.position = pos
	var touch_release := InputEventScreenTouch.new()
	touch_release.index = 0
	touch_release.pressed = false
	touch_release.position = pos
	l_touch._unhandled_input(touch_press)
	l_touch._unhandled_input(touch_release)

	var parts2 := _build_scene()
	var l_mouse: ConstructionLayer = parts2[1]
	var m_mouse: ConstructionMenu = parts2[2]
	var mouse_press := InputEventMouseButton.new()
	mouse_press.button_index = MOUSE_BUTTON_LEFT
	mouse_press.pressed = true
	mouse_press.position = pos
	var mouse_release := InputEventMouseButton.new()
	mouse_release.button_index = MOUSE_BUTTON_LEFT
	mouse_release.pressed = false
	mouse_release.position = pos
	l_mouse._unhandled_input(mouse_press)
	l_mouse._unhandled_input(mouse_release)

	_check(m_touch.is_open() and m_mouse.is_open(), "toque e mouse devem abrir o menu")
	_check(l_touch._target.get("module") == l_mouse._target.get("module") and l_touch._target.get("module") == FREE_MODULE,
		"toque e mouse devem identificar o mesmo módulo")
	_check(m_touch.action_button_count() == m_mouse.action_button_count(), "toque e mouse devem oferecer as mesmas opções")

	# Emulação de mouse vinda do toque é ignorada (o toque real já foi tratado).
	var parts3 := _build_scene()
	var l3: ConstructionLayer = parts3[1]
	var emulated := InputEventMouseButton.new()
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = pos
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	l3._unhandled_input(emulated)
	emulated.pressed = false
	l3._unhandled_input(emulated)
	_check(not parts3[2].is_open(), "mouse emulado a partir do toque não abre menu duplicado")


func _module_center_pos() -> Vector2:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	return _module_center(layer, FREE_MODULE)


# --- Atalho de teclado em módulo inválido ------------------------------------------------

func _test_quick_key_preview_on_invalid_module() -> void:
	var parts := _build_scene()
	var layer: ConstructionLayer = parts[1]
	var menu: ConstructionMenu = parts[2]
	var energy_before: int = layer.manager.stock["energy"]
	# Atalho 1 = extrator de minério; o módulo (3,0) é terreno livre, onde o extrator não é permitido.
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	layer._unhandled_input(key)
	layer.process_tap(_module_center(layer, FREE_MODULE))
	_check(menu.is_open() and layer._preview.get("type_id", "") == "ore_extractor", "atalho abre pré-visualização")
	_check(layer._selection_tint == layer.invalid_color, "módulo inválido deve ficar vermelho")
	var buttons := menu._grid.get_children()
	_check(buttons[0].disabled, "Confirmar deve estar desabilitado em módulo inválido")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	layer._unhandled_input(enter)
	_check(layer.manager.installations.is_empty() and layer.manager.stock["energy"] == energy_before,
		"Enter não constrói nem debita em módulo inválido")
