## Testes de ondas, vitória, derrota, pausa e velocidade. Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_waves.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"
const CREATURES_PATH := "res://data/creatures/creature_config.tres"
const WAVES_PATH := "res://data/waves/planet_01_waves.tres"

const TEST_SAVE := "user://teste_nave_mae.cfg"

var _checks := 0
var _failures := 0
var con: ConstructionManager
var crs: CreatureManager
var waves: WaveManager
var spawned: Array[String] = []
var medals: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_config()
	_test_preparation_and_spawn_timing()
	_test_full_phase()
	_test_medals()
	_test_end_now()
	_test_independent_of_fps()
	_test_invalid_creation()
	_test_save()
	GameLayer.save_path = TEST_SAVE
	GameAudio.save_path = "user://teste_audio.cfg"
	DirAccess.remove_absolute(TEST_SAVE)
	await _test_scene()
	await _test_pinch()
	await _test_theft_and_quick_send()
	DirAccess.remove_absolute(GameAudio.save_path)
	DirAccess.remove_absolute(TEST_SAVE)
	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _setup() -> void:
	con = ConstructionManager.create(load(MAP_PATH) as MapConfig, load(CON_PATH) as ConstructionConfig, load(ECON_PATH) as EconomyConfig)
	crs = CreatureManager.create(load(MAP_PATH) as MapConfig, load(CREATURES_PATH) as CreatureConfig)
	waves = WaveManager.create(load(WAVES_PATH) as WaveConfig, con, crs)
	spawned = []
	medals = []
	crs.creature_spawned.connect(func(c: Creature): spawned.append(c.data.type_id))
	waves.finished.connect(func(m: int): medals.append(m))


func _sent(biomass: int, energy: int, ore: int) -> Dictionary:
	return {"biomass": biomass, "energy": energy, "ore": ore}


func _test_config() -> void:
	var cfg := load(WAVES_PATH) as WaveConfig
	var creatures := load(CREATURES_PATH) as CreatureConfig
	_check(cfg.validate(creatures).is_empty(), "configuração válida")
	_check(Array(cfg.wave_sizes) == [2, 4, 6, 8, 10, 12, 14, 16, 18, 20], "quantidades do GDD")
	_check(cfg.first_wave_delay == 120.0 and cfg.wave_interval == 90.0 and cfg.spawn_interval == 2.0 and cfg.final_window == 60.0, "tempos aprovados")
	_check(Array(cfg.composition(0)) == ["infiltrator", "infiltrator"], "onda 1")
	_check(Array(cfg.composition(2)).count("raider") == 3, "onda 3 alterna com a Saqueadora")
	_check(not cfg.composition(5).has("armored") and cfg.composition(6).has("armored"), "Blindada entra na onda 7")
	_check(not cfg.composition(7).has("brute") and cfg.composition(8).has("brute"), "Brutamontes entra na onda 9")
	var bad := WaveConfig.new()
	bad.wave_sizes = [0]
	bad.wave_types = [PackedStringArray(["dragon"])]
	bad.fast_speed = 1.0
	bad.medal_thresholds = [300, 200, 1000]
	_check(bad.validate(creatures).size() == 4, "quatro erros apontados")


func _test_preparation_and_spawn_timing() -> void:
	_setup()
	waves.advance(119.9)
	_check(waves.state == WaveManager.State.PREPARATION and spawned.is_empty(), "60 s de preparação")
	waves.advance(0.1)
	_check(waves.current_wave == 1 and spawned.size() == 1, "a primeira entra aos 120 s")
	waves.advance(1.9)
	_check(spawned.size() == 1, "intervalo de 2 s")
	waves.advance(0.1)
	_check(spawned.size() == 2, "segunda criatura")
	_check(is_equal_approx(crs.creatures[0].progress - crs.creatures[1].progress, 2.0), "espaçadas pelo tempo")
	waves.advance(87.9)
	_check(waves.current_wave == 1, "segunda onda só 90 s depois")
	waves.advance(0.1)
	_check(waves.current_wave == 2 and spawned.size() == 3, "segunda onda aos 150 s")


func _test_full_phase() -> void:
	_setup()
	waves.advance(120.0 + 9 * 90.0)
	_check(waves.current_wave == 10 and waves.state == WaveManager.State.RUNNING, "décima onda aos 14,5 minutos")
	waves.advance(38.0 + waves.creatures.route.length - 1.0)
	_check(spawned.size() == 110 and waves.state == WaveManager.State.RUNNING, "110 criaturas, ainda há uma em campo")
	waves.advance(2.0)
	_check(waves.state == WaveManager.State.FINAL_WINDOW and crs.creatures.is_empty(), "janela final após a última sair")
	waves.advance(59.0)
	_check(medals.is_empty(), "ainda há tempo para enviar")
	waves.advance(2.0)
	_check(waves.state == WaveManager.State.FINISHED and medals == [0], "sem envios, fase não concluída")
	waves.advance(500.0)
	_check(spawned.size() == 110 and medals.size() == 1, "encerra uma única vez")


func _test_medals() -> void:
	var cfg := load(WAVES_PATH) as WaveConfig
	_check(cfg.medal_for(_sent(99, 1000, 1000)) == 0, "um recurso abaixo não vence")
	_check(cfg.medal_for(_sent(100, 100, 100)) == 1, "Bronze")
	_check(cfg.medal_for(_sent(200, 300, 250)) == 2, "Prata pelo menor")
	_check(cfg.medal_for(_sent(300, 300, 300)) == 3, "Ouro")


func _test_end_now() -> void:
	_setup()
	_check(not waves.end_now() and medals.is_empty(), "não encerra antes da janela final")
	waves.advance(120.0 + 9 * 90.0 + 115.0)
	for r: String in con.ship_stock:
		con.ship_stock[r] = 200
	_check(waves.end_now() and medals == [2], "encerrar avalia os envios")
	_check(not waves.end_now() and medals.size() == 1, "só uma vez")


func _test_independent_of_fps() -> void:
	var results: Array[String] = []
	for fps: float in [0.01, 10.0, 60.0]:
		_setup()
		for i in roundi(200.0 * fps):
			waves.advance(1.0 / fps)
		var positions := crs.creatures.map(func(c: Creature) -> int: return roundi(c.progress * 10.0))
		results.append("%d %s %s" % [waves.current_wave, spawned, positions])
	_check(results.all(func(r: String) -> bool: return r == results[0]), "mesmo resultado em qualquer FPS: %s" % [results])


func _test_invalid_creation() -> void:
	_setup()
	_check(WaveManager.create(null, con, crs) == null, "sem configuração não cria")
	_check(WaveManager.create(load(WAVES_PATH) as WaveConfig, con, null) == null, "sem criaturas não cria")


func _test_save() -> void:
	var path := "user://teste_saldo.cfg"
	DirAccess.remove_absolute(path)
	_check(GameLayer.load_balance(path) == _sent(0, 0, 0), "sem arquivo, saldo zero")
	GameLayer.save_balance(path, _sent(100, 200, 300))
	_check(GameLayer.load_balance(path) == _sent(100, 200, 300), "grava e lê o saldo")
	var bad := FileAccess.open(path, FileAccess.WRITE)
	bad.store_string("[nave]\nbiomass=\"muito\"\nore=-5\n")
	bad.close()
	_check(GameLayer.load_balance(path) == _sent(0, 0, 0), "valores inválidos são ignorados")
	DirAccess.remove_absolute(path)


func _touch(index: int, at: Vector2, pressed: bool) -> InputEventScreenTouch:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	return event


func _test_pinch() -> void:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var camera := main.get_node("Camera") as MapCamera
	var start := camera.zoom.x
	camera._input(_touch(0, Vector2(500, 300), true))
	camera._input(_touch(1, Vector2(600, 300), true))
	var drag := InputEventScreenDrag.new()
	drag.index = 1
	drag.position = Vector2(700, 300)
	camera._unhandled_input(drag)
	_check(is_equal_approx(camera.zoom.x, start * 2.0), "afastar os dedos aproxima o mapa")
	camera._input(_touch(1, Vector2(700, 300), false))
	drag.index = 0
	drag.position = Vector2(100, 300)
	camera._unhandled_input(drag)
	_check(is_equal_approx(camera.zoom.x, start * 2.0), "um dedo só não muda o zoom")
	main.queue_free()
	await process_frame


func _test_theft_and_quick_send() -> void:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var game := main.get_node("Game") as GameLayer
	var building := (main.get_node("Construction") as ConstructionLayer).manager
	var hud := main.get_node("Hud/HudPanels") as HudPanels
	var orbs := main.get_node("Orbs") as OrbLayer
	_check(game.audio.music.stream != null and game.audio.music_on, "a música carrega e começa ligada")
	game.audio.toggle_effects()
	game.audio.toggle_effects()
	_check(game.audio.effects_on, "sons ligam e desligam")
	_check(hud.send_button("ore").disabled, "sem elevador o envio rápido fica desligado")
	for resource: String in building.stock:
		building.stock[resource] = 5000
	_check(building.place_module(Vector2i(0, 4), "space_elevator") == "", "constrói o elevador")
	building.advance(20.0)
	await process_frame
	_check(not hud.send_button("ore").disabled, "com elevador o envio rápido liga")
	_check(not hud.convert_panel().visible, "sem conversor o painel dele não aparece")
	for cell: Vector2i in [Vector2i(0, 2), Vector2i(2, 1)]:
		_check(building.place_module(cell, "matter_converter") == "", "constrói o conversor")
	building.advance(20.0)
	await process_frame
	_check(hud.convert_panel().visible, "com conversor o painel aparece")
	hud.convert_button("ore").pressed.emit()
	hud.convert_button("biomass").pressed.emit()
	var queues: Array = building.installations.filter(func(i): return i.type_id == "matter_converter").map(
		func(i): return building.service_for(i.id).queue.size())
	_check(queues == [1, 1], "os toques se dividem entre os conversores (recebido %s)" % [queues])
	var before: int = building.stock["ore"]
	hud.send_button("ore").pressed.emit()
	_check(game.audio.last_played == "send", "o envio toca o som")
	_check(building.elevator_service().queue.size() == 1 and building.stock["ore"] < before, "um toque enfileira um lote")
	orbs.manager.orbs_lost.emit("ore", 9)
	game.manager.advance(0.1)
	_check(game.manager.state != WaveManager.State.FINISHED, "9 orbes perdidos ainda não encerram")
	building.ship_stock["biomass"] = 500
	building.ship_stock["energy"] = 500
	building.ship_stock["ore"] = 500
	orbs.manager.orbs_lost.emit("biomass", 1)
	game.manager.advance(200.0)
	_check(game.manager.state == WaveManager.State.FINISHED and game.manager.medal == 0, "10 orbes perdidos encerram sem medalha")
	_check(game.manager.current_wave <= 1, "nada avança depois da derrota")
	_check(game.audio.last_played == "defeat" and not game.audio.music.playing, "derrota para a música e toca o som")
	_check(game.result_screen.details.tooltip_text.contains("limite: 10"), "a tela explica o motivo")
	Engine.time_scale = 1.0
	main.queue_free()
	await process_frame


func _test_scene() -> void:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var game := main.get_node("Game") as GameLayer
	var hud := main.get_node("Hud/HudPanels") as HudPanels
	_check(game.manager != null, "a cena principal cria as ondas")
	_check(hud._wave_info.text.contains("Primeira onda"), "painel mostra a preparação")
	hud.pause_pressed.emit()
	_check(game.paused and Engine.time_scale == 0.0, "pausa para o relógio")
	# O quadro em andamento ainda usa o tempo anterior.
	await process_frame
	var before := game.manager.timer
	var building := (main.get_node("Construction") as ConstructionLayer).manager
	_check(building.place(2, "generator") == "", "dá para construir pausado")
	for i in 5:
		await process_frame
	_check(game.manager.timer == before and building.get_progress(building.get_installation_at_point(2)) == 0.0, "nada avança na pausa")
	hud.speed_pressed.emit()
	_check(Engine.time_scale == 0.0, "acelerar não tira da pausa")
	hud.pause_pressed.emit()
	_check(Engine.time_scale == 2.0, "velocidade dobrada")
	hud.speed_pressed.emit()
	_check(Engine.time_scale == 1.0, "velocidade normal")
	_check(not hud._end_button.visible, "Encerrar escondido durante as ondas")
	game.manager.advance(120.0 + 9 * 90.0 + 115.0)
	hud.refresh_phase(game.manager, false, false)
	_check(hud._end_button.visible, "Encerrar aparece na janela final")
	var kept := GameLayer.ship_balance.duplicate()
	for r: String in building.ship_stock:
		building.ship_stock[r] = 90
	hud.end_phase_pressed.emit()
	_check(game.result_screen != null and game.result_screen.title.text == "Fase não concluída", "tela de derrota")
	_check(GameLayer.ship_balance == kept, "sem Bronze, envios descartados e saldo preservado")
	_check(Engine.time_scale == 0.0, "o jogo para no fim")
	main.queue_free()
	await process_frame
	_check(Engine.time_scale == 1.0, "o relógio volta ao sair")

	main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	game = main.get_node("Game") as GameLayer
	game.manager.advance(120.0 + 9 * 90.0 + 115.0)
	var ship := (main.get_node("Construction") as ConstructionLayer).manager.ship_stock
	for r: String in ship:
		ship[r] = 100
	game.manager.end_now()
	_check(game.result_screen.title.text.contains("Bronze"), "tela de vitória")
	_check(GameLayer.ship_balance["ore"] == kept["ore"] + 100, "vitória credita a nave")
	game.restart()
	_check(Engine.time_scale == 1.0, "jogar de novo religa o relógio")
	main.queue_free()
	await process_frame
