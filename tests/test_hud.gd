## Testes da interface refinada (painéis, abas, globos, ícones, conversões, layout do mapa). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_hud.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_categories_and_orbs()
	_test_point_layout()
	_test_conversion_list()
	await _test_hud_scene()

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


# 6) e 7) Cores dos globos e ícones por categoria (lógica pura).
func _test_categories_and_orbs() -> void:
	_check(ConstructionArt.category_for_type("laser") == "tower", "laser é torre")
	_check(ConstructionArt.category_for_type("recovery_station") == "auxiliary", "estação é auxiliar")
	_check(ConstructionArt.category_for_type("biomass_producer") == "producer", "produtor tem ícone de planta")
	_check(ConstructionArt.category_for_type("generator") == "generator", "gerador tem ícone de raio")
	_check(ConstructionArt.category_for_type("ore_extractor") == "extractor", "extrator tem ícone de cristal")
	_check(ConstructionArt.category_for_type("xyz") == "unknown", "tipo desconhecido não recebe categoria válida")
	_check(ConstructionArt.orb_color("") == ConstructionArt.COLOR_ORB_EMPTY, "globo antes da instalação é branco/cinza")
	_check(ConstructionArt.orb_color("biomass_producer") == ConstructionArt.COLOR_BIOMASS, "produtor → globo verde")
	_check(ConstructionArt.orb_color("generator") == ConstructionArt.COLOR_ENERGY, "gerador → globo amarelo")
	_check(ConstructionArt.COLOR_BIOMASS != ConstructionArt.COLOR_ENERGY, "verde e amarelo devem ser distintos")


# 5) Pontos de extração: mesma quantidade, perto do caminho, sem sobreposição com a rota.
func _test_point_layout() -> void:
	var map := load(MAP_PATH) as MapConfig
	var layout := PathLayout.create(map)
	_check(map.ore_points.size() + map.biomass_points.size() == 6, "o mapa 8×8 tem 6 pontos")
	var cells: Array[Vector2i] = []
	for a in map.ore_points:
		cells.append(a)
	for a in map.biomass_points:
		cells.append(a)
	for anchor in cells:
		var near := false
		# Janela = área 4×4 do ponto mais 2 blocos de margem em cada lado.
		for dy in range(-2, 6):
			for dx in range(-2, 6):
				if layout.is_path_cell(anchor + Vector2i(dx, dy)):
					near = true
		_check(near, "ponto %s deve ficar a no máximo 2 blocos da rota" % anchor)
		var fp := Rect2i(anchor, Vector2i(4, 4))
		var on_path := false
		for y in range(fp.position.y, fp.end.y):
			for x in range(fp.position.x, fp.end.x):
				if layout.is_path_cell(Vector2i(x, y)):
					on_path = true
		_check(not on_path, "área do ponto %s não pode cobrir a rota" % anchor)


# 10 (conversões) Lista da aba Conversões.
func _test_conversion_list() -> void:
	var m := ConstructionManager.create(load(MAP_PATH) as MapConfig, _con_free(),
		load(ECON_PATH) as EconomyConfig)
	_check(ConversionList.describe(m).is_empty(), "sem conversor não há linhas")
	m.place_on_terrain(Vector2i(12, 0), "matter_converter")
	m.advance(10.0)
	var conv_id := m.installation_at_cell(Vector2i(12, 0)).id
	m.converter_enqueue_by_id(conv_id, "biomass")
	m.converter_enqueue_by_id(conv_id, "ore")
	m.converter_enqueue_by_id(conv_id, "ore")
	m.advance(2.5)
	var lines := ConversionList.describe(m)
	_check(lines.size() == 2, "conversor com fila deve gerar 2 linhas, recebido %d" % lines.size())
	_check(lines[0].contains("biomassa") and lines[0].contains("%"), "linha deve mostrar recurso e progresso do lote atual")
	_check(lines[0].contains("10 unidades por lote"), "linha deve mostrar a quantidade do lote")
	_check(lines[1].contains("2 lote(s) aguardando"), "linha deve mostrar os lotes aguardando")


# 1–4, 8–12: cena de HUD completa.
func _test_hud_scene() -> void:
	var main := Node2D.new()
	var layer := ConstructionLayer.new()
	layer.name = "Construction"
	layer.map_config = load(MAP_PATH) as MapConfig
	layer.construction_config = _con_free()
	layer.economy_config = load(ECON_PATH) as EconomyConfig
	main.add_child(layer)
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "Hud"
	main.add_child(hud_layer)
	var hud := HudPanels.new()
	hud.name = "HudPanels"
	hud_layer.add_child(hud)
	var feedback := ConstructionFeedback.new()
	feedback.name = "Feedback"
	hud.add_child(feedback)
	hud.feedback_path = NodePath("Feedback")
	var menu := ConstructionMenu.new()
	menu.name = "Menu"
	hud_layer.add_child(menu)
	root.add_child(main)

	# Espera o _ready de todos os nós e a ligação diferida do feedback.
	await process_frame
	await process_frame
	var manager := layer.manager
	_check(manager != null, "camada deve ter gerenciador")

	# 2) Painel superior esquerdo: enviado / 1000, por recurso.
	layer.manager.place_on_terrain(Vector2i(12, 0), "space_elevator")
	layer.manager.advance(10.0)
	layer.manager.elevator_send(0, "ore")  # ponto vazio: deve ser recusado, sem efeito
	var eid := layer.manager.installation_at_cell(Vector2i(12, 0)).id
	layer.manager.elevator_send_by_id(eid, "energy")
	layer.manager.advance(5.0)
	layer.manager.advance(5.0)
	hud.refresh(manager, 1000)
	_check(hud._ship_values["energy"].text == "10", "nave deve mostrar a energia enviada (recebido '%s')" % hud._ship_values["energy"].text)
	_check(hud._ship_values["biomass"].text == "0", "nave sem envio de biomassa deve mostrar 0")
	_check(OrbBar.fills(150, PackedInt32Array([100, 200, 300])) == PackedFloat32Array([1.0, 0.5, 0.0]), "barra enche um bloco de cada vez")
	_check(OrbBar.fills(450, PackedInt32Array([100, 200, 300])) == PackedFloat32Array([1.0, 1.0, 1.0]), "barra cheia acima da maior meta")

	# 3) Painel superior direito: estoque local com os números do gerenciador.
	hud.refresh(manager, 1000)
	_check(hud._stock_values["ore"].text == str(manager.stock["ore"]), "estoque local de minério deve bater")
	_check(hud._stock_values["energy"].text == str(manager.stock["energy"]),
		"energia deve mostrar só o estoque (recebido '%s')" % hud._stock_values["energy"].text)
	var saved: int = manager.stock["energy"]
	manager.stock["energy"] = 2
	hud.refresh(manager, 1000)
	_check(feedback.last_toast_text().begins_with("A energia vai acabar"), "energia baixa deve gerar aviso")
	var toasts := feedback.toast_count()
	hud.refresh(manager, 1000)
	_check(feedback.toast_count() == toasts, "o aviso não se repete a cada quadro")
	manager.stock["energy"] = saved

	# 4) Base esquerda: painel do elevador; obras e avisos só quando há conteúdo.
	hud.refresh(manager, 1000)
	_check(hud._elevator_panel.visible, "com elevador, o painel dele aparece")

	for type_id in ["research_center", "matter_converter", "space_elevator", "recovery_station"]:
		_check(ConstructionArt.LEVELED_TYPES.has(type_id) and not ConstructionArt.TOWER_TYPES.has(type_id), "%s deve usar arte por nível e não é torre" % type_id)

	for type_id in ConstructionArt.LEVELED_TYPES:
		for level in range(1, 5):
			_check(SpriteBook.texture(ConstructionArt.building_sprite(type_id, level)) != null, "falta o sprite de %s N%d" % [type_id, level])

	for type_id in ConstructionArt.MUZZLES:
		for level in range(1, 5):
			for direction in ConstructionArt.TURRET_DIRECTIONS:
				var path := "res://art/sprites/%s.png" % ConstructionArt.turret_sprite(type_id, direction, level)
				_check(ResourceLoader.exists(path), "falta %s" % path)

	# Avisos vão ao painel inferior esquerdo (mesmo sem trocar de aba).
	var before := feedback.toast_count()
	layer.manager.place_on_terrain(Vector2i(16, 0), "laser")
	_check(feedback.toast_count() > before, "construção deve gerar aviso no painel inferior esquerdo")
	hud.show_message("Teste de aviso.")
	_check(feedback.last_toast_text() == "Teste de aviso.", "aviso manual deve aparecer no painel de avisos")

	# 12) Painel de ondas: tem os controles de tempo.
	var wave_text := _collect_text(hud)
	_check(wave_text.contains("Criaturas em campo"), "painel de ondas deve contar as criaturas")
	_check(hud._pause_button != null and hud._speed_button != null, "painel de ondas deve ter pausa e velocidade")

	# Fila do elevador: contagem, recursos e vagas.
	var queue := ElevatorStatus.describe(manager)
	_check(queue.slots == 10 and queue.count == queue.items.size(), "fila do elevador informa lotes e vagas")
	layer.manager.elevator_send_by_id(eid, "ore")
	layer.manager.elevator_send_by_id(eid, "biomass")
	hud.refresh(manager, 1000)
	var after := ElevatorStatus.describe(manager)
	_check(after.count == queue.count + 2 and after.items.has("ore") and after.units.biomass >= 10, "envios aparecem na fila")
	_check(hud.elevator_status.visible and hud.elevator_status.title.text.contains("%d de 10" % after.count), "painel mostra quantos lotes esperam")

	# 9) Painéis fixos não cobrem o centro da tela e não há barra de comandos centralizada embaixo.
	var viewport := Vector2(1280, 720)
	var rects := hud.reserved_rects()
	_check(rects.size() >= 4, "devem existir ao menos 4 painéis, recebido %d" % rects.size())
	for r in rects:
		var center_x := r.get_center().x
		var center_zone := center_x > viewport.x * 0.3 and center_x < viewport.x * 0.7
		_check(not (center_zone and r.position.y > viewport.y * 0.5), "nenhum painel deve ocupar a base central (barra de comandos)")

	# 8) O menu evita os painéis fixos.
	_check(layer._reserved_rects().size() >= 4, "menu deve receber as áreas dos painéis como reservadas")

	# Globo de biomassa muda de cor conforme a instalação escolhida.
	layer.manager.place(3, "generator")
	_check(ConstructionArt.orb_color(layer.manager.get_installation_at_point(3).type_id) == ConstructionArt.COLOR_ENERGY,
		"globo do ponto de biomassa deve ficar amarelo após escolher gerador")

	main.queue_free()


func _collect_text(node: Node) -> String:
	var text := ""
	if node is Label:
		text += (node as Label).text + "\n"
	for child in node.get_children():
		text += _collect_text(child)
	return text
