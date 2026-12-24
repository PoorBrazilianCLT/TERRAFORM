## Testes das criaturas (dados, rota, movimento, dano, morte, saída e camada visual). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_creatures.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CREATURES_PATH := "res://data/creatures/creature_config.tres"

var _checks := 0
var _failures := 0
var _events: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_config_matches_gdd()
	_test_config_rejects_invalid()
	_test_route_position()
	_test_movement_independent_of_fps()
	_test_speed_per_category()
	_test_exit()
	_test_damage_and_death()
	_test_invalid_creation()
	await _test_scene()
	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _manager() -> CreatureManager:
	var m := CreatureManager.create(load(MAP_PATH) as MapConfig, load(CREATURES_PATH) as CreatureConfig)
	_events.clear()
	m.creature_died.connect(func(c: Creature): _events.append("died %d" % c.id))
	m.creature_exited.connect(func(c: Creature): _events.append("exited %d" % c.id))
	return m


func _test_config_matches_gdd() -> void:
	var cfg := load(CREATURES_PATH) as CreatureConfig
	_check(cfg.validate().is_empty(), "catálogo deve ser válido")
	_check(cfg.creatures.size() == 6, "devem existir seis categorias")
	var expected := {
		"infiltrator": ["small", 300], "raider": ["medium", 500], "brute": ["large", 1000],
		"armored": ["large", 800], "predator": ["medium", 600], "adaptive": ["medium", 500],
	}
	for type_id: String in expected:
		var data := cfg.find(type_id)
		_check(data != null, "%s deve existir" % type_id)
		if data == null:
			continue
		_check(data.size_class == expected[type_id][0], "%s: porte do GDD" % type_id)
		_check(data.max_hp == expected[type_id][1], "%s: vida do GDD" % type_id)
		_check(is_equal_approx(data.speed, 1.0), "%s: velocidade de 1 bloco/s" % type_id)


func _test_config_rejects_invalid() -> void:
	var data := CreatureData.new()
	data.type_id = "x"
	_check(data.validate().is_empty(), "dados mínimos são válidos")
	data.max_hp = 0
	data.speed = 0.0
	data.size_class = "giant"
	_check(data.validate().size() == 3, "vida, velocidade e porte inválidos geram 3 erros")
	var cfg := CreatureConfig.new()
	_check(not cfg.validate().is_empty(), "catálogo vazio é inválido")
	var ok := CreatureData.new()
	ok.type_id = "x"
	cfg.creatures = [ok, ok]
	_check(cfg.validate().size() == 1, "categoria repetida é inválida")


func _test_route_position() -> void:
	var route := RoutePath.create([Vector2i(0, 0), Vector2i(4, 0), Vector2i(4, 2)] as Array[Vector2i])
	_check(is_equal_approx(route.length, 6.0), "comprimento é a soma dos trechos")
	_check(route.position_at(0.0) == Vector2(0, 0), "começa no primeiro ponto")
	_check(route.position_at(1.5).is_equal_approx(Vector2(1.5, 0)), "meio do primeiro trecho")
	_check(route.position_at(4.0).is_equal_approx(Vector2(4, 0)), "curva")
	_check(route.position_at(5.0).is_equal_approx(Vector2(4, 1)), "segundo trecho")
	_check(route.position_at(-1.0) == Vector2(0, 0), "antes do início fica no início")
	_check(route.position_at(99.0) == Vector2(4, 2), "depois do fim fica no fim")
	_check(route.direction_at(1.0) == Vector2(1, 0) and route.direction_at(5.0) == Vector2(0, 1), "direção acompanha a curva")


func _test_movement_independent_of_fps() -> void:
	var one := _manager()
	var many := _manager()
	var a := one.spawn("infiltrator")
	var b := many.spawn("infiltrator")
	_check(a.progress == 0.0, "nasce no início da rota")
	_check(one.grid_position(a) == Vector2(-5, 5), "nasce na entrada estendida")
	one.advance(10.0)
	for i in 600:
		many.advance(1.0 / 60.0)
	_check(is_equal_approx(a.progress, 10.0), "10 s a 1 bloco/s = 10 blocos")
	_check(absf(a.progress - b.progress) < 0.001, "mesma distância em 1 ou 600 quadros")
	one.advance(0.0)
	one.advance(-5.0)
	_check(is_equal_approx(a.progress, 10.0), "tempo zero ou negativo não move")
	# A criatura nunca sai do corredor e avança sempre para baixo na tela.
	var layout := PathLayout.create(load(MAP_PATH) as MapConfig)
	var walker := one.spawn("raider")
	var last_y := -INF
	var on_path := true
	var descending := true
	while walker.state == Creature.State.WALKING:
		var p := one.grid_position(walker)
		on_path = on_path and layout.is_path_cell(Vector2i(roundi(p.x), roundi(p.y)))
		descending = descending and p.x + p.y > last_y
		last_y = p.x + p.y
		one.advance(0.25)
	_check(on_path, "fica sempre dentro do caminho")
	_check(descending, "desce a tela o tempo todo")


func _test_speed_per_category() -> void:
	var cfg := (load(CREATURES_PATH) as CreatureConfig).duplicate() as CreatureConfig
	var fast := cfg.creatures[0].duplicate() as CreatureData
	fast.speed = 2.5
	cfg.creatures = [fast, cfg.creatures[1]]
	var m := CreatureManager.create(load(MAP_PATH) as MapConfig, cfg)
	var a := m.spawn("infiltrator")
	var b := m.spawn("raider")
	m.advance(4.0)
	_check(is_equal_approx(a.progress, 10.0) and is_equal_approx(b.progress, 4.0), "cada categoria usa a própria velocidade")


func _test_exit() -> void:
	var m := _manager()
	var a := m.spawn("brute")
	m.advance(m.route.length - 0.5)
	_check(a.state == Creature.State.WALKING, "ainda anda antes do fim")
	var b := m.spawn("adaptive")
	m.advance(1.0)
	_check(a.state == Creature.State.EXITED and _events == ["exited %d" % a.id], "sai uma única vez no fim da rota")
	_check(m.creatures.size() == 1 and m.creatures[0] == b, "só a que saiu deixa o campo")
	_check(m.damage(a, 100) == 0, "criatura que saiu não recebe dano")
	# Muitos quadros pequenos também chegam ao fim.
	var frames := 0
	while b.state == Creature.State.WALKING and frames < 10000:
		m.advance(1.0 / 60.0)
		frames += 1
	_check(b.state == Creature.State.EXITED and absf(frames / 60.0 - (m.route.length - 1.0)) < 0.1, "sai no tempo certo a 60 FPS")


func _test_damage_and_death() -> void:
	var m := _manager()
	var a := m.spawn("infiltrator")
	var b := m.spawn("infiltrator")
	_check(m.damage(a, 100) == 100 and a.hp == 200, "dano reduz a vida")
	_check(is_equal_approx(a.hp_ratio(), 2.0 / 3.0), "proporção da barra de vida")
	_check(b.hp == 300, "dano não afeta outra criatura")
	_check(m.damage(a, 0) == 0 and m.damage(a, -50) == 0 and a.hp == 200, "dano zero ou negativo é ignorado")
	_check(m.damage(null, 10) == 0, "alvo nulo é ignorado")
	_check(m.damage(a, 999) == 200 and a.hp == 0, "dano excedente para em zero")
	_check(a.state == Creature.State.DEAD and m.creatures.size() == 1 and m.creatures[0] == b, "morta sai do campo")
	_check(m.damage(a, 10) == 0 and _events == ["died %d" % a.id], "morre uma única vez")
	m.advance(5.0)
	_check(a.progress == 0.0, "morta não anda")


func _test_invalid_creation() -> void:
	_check(CreatureManager.create(load(MAP_PATH) as MapConfig, null) == null, "sem configuração não cria")
	_check(CreatureManager.create(null, load(CREATURES_PATH) as CreatureConfig) == null, "sem mapa não cria")
	var m := _manager()
	_check(m.spawn("dragon") == null and m.creatures.is_empty(), "categoria desconhecida é recusada")


func _test_scene() -> void:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var layer := main.get_node("Creatures") as CreatureLayer
	var hud := main.get_node("Hud/HudPanels") as HudPanels
	layer.set_process(false)
	_check(layer.manager.creatures.is_empty(), "o campo começa vazio")
	hud.test_spawn_pressed.emit()
	layer.advance(0.0)
	_check(layer.manager.creatures.size() == 1, "a primeira entra na hora")
	layer.advance(3.0)
	_check(layer.manager.creatures.size() == 2, "a segunda entra após o intervalo")
	layer.advance(17.0)
	_check(layer.manager.creatures.size() == 6, "entram as seis categorias")
	var spaced := true
	for i in 6:
		spaced = spaced and is_equal_approx(layer.manager.creatures[i].progress, 20.0 - 2.0 * i)
	_check(spaced, "espaçamento não depende do tamanho do quadro")
	hud.test_damage_pressed.emit()
	_check(layer.manager.creatures[0].hp == 200, "botão de teste fere todas")
	hud.test_damage_pressed.emit()
	hud.test_damage_pressed.emit()
	_check(layer.manager.creatures.size() == 5, "a Infiltradora morre com 300 de dano")
	hud.refresh_creatures(5)
	_check(hud._creature_count.text.ends_with("5"), "painel mostra criaturas em campo")
	main.queue_free()
	await process_frame
