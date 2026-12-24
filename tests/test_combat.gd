## Testes do combate (dados, alcance, mira, dano, área, mísseis, energia, FPS e camada visual). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_combat.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"
const CREATURES_PATH := "res://data/creatures/creature_config.tres"
const COMBAT_PATH := "res://data/towers/combat_config.tres"
## Módulo encostado na rota: área (8,4)–(11,7), centro (9,5 ; 5,5).
const MODULE := Vector2i(2, 1)
const CENTER := Vector2(9.5, 5.5)

var _checks := 0
var _failures := 0
var con: ConstructionManager
var crs: CreatureManager
var com: CombatManager


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_config_matches_gdd()
	_test_config_rejects_invalid()
	_test_range_boundary()
	_test_every_tower_reaches_route()
	_test_damage_rate_per_level()
	_test_keeps_target_then_switches()
	_test_nearest_and_shared_target()
	_test_flamethrower_hits_all()
	_test_missile_flight()
	_test_missile_retarget()
	_test_missile_follows_out_of_range()
	_test_missile_vanishes_without_target()
	_test_only_operational_towers_fire()
	_test_independent_of_fps()
	_test_invalid_creation()
	await _test_scene()
	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


## Campo limpo. speed 0,000001 = criaturas praticamente paradas, para isolar o combate do movimento.
func _setup(speed := 0.000001) -> void:
	var cfg := (load(CON_PATH) as ConstructionConfig).duplicate() as ConstructionConfig
	cfg.research_required_types = PackedStringArray()
	con = ConstructionManager.create(load(MAP_PATH) as MapConfig, cfg, load(ECON_PATH) as EconomyConfig)
	var creature_cfg := CreatureConfig.new()
	var list: Array[CreatureData] = []
	for data in (load(CREATURES_PATH) as CreatureConfig).creatures:
		var copy := data.duplicate() as CreatureData
		copy.speed = speed
		list.append(copy)
	creature_cfg.creatures = list
	crs = CreatureManager.create(load(MAP_PATH) as MapConfig, creature_cfg)
	com = CombatManager.create(load(COMBAT_PATH) as CombatConfig, con, crs)


func _tower(type_id: String, level := 1, module := MODULE) -> Installation:
	for r in ConstructionManager.RESOURCES:
		con.stock[r] = 100000
	_check(con.place_module(module, type_id) == "", "torre %s deve ser construída" % type_id)
	con.advance(10.0)
	var inst := con.installation_at_cell(module * 4)
	inst.level = level
	return inst


## Criatura a uma distância percorrida. Progresso 14 = curva (5,9); 18 = curva (9,9), a 3,5 blocos do centro.
func _creature(type_id: String, progress: float) -> Creature:
	var c := crs.spawn(type_id)
	c.progress = progress
	return c


func _distance(c: Creature) -> float:
	return CENTER.distance_to(crs.grid_position(c))


func _test_config_matches_gdd() -> void:
	var cfg := load(COMBAT_PATH) as CombatConfig
	_check(cfg.validate().is_empty(), "configuração de combate válida")
	var expected := {
		"machine_gun": ["single", 0.5, [10, 30, 50, 80], 6.0],
		"laser": ["single", 0.5, [20, 60, 100, 160], 5.0],
		"flamethrower": ["area", 0.5, [10, 30, 50, 80], 5.0],
		"missile_launcher": ["missile", 1.5, [50, 90, 140, 200], 8.0],
	}
	_check(cfg.towers.size() == expected.size(), "quatro torres")
	for type_id: String in expected:
		var data := cfg.find(type_id)
		var e: Array = expected[type_id]
		_check(data != null and data.kind == e[0] and is_equal_approx(data.interval, e[1]), "%s: ataque e intervalo" % type_id)
		for level in range(1, 5):
			_check(data.damage_for(level) == e[2][level - 1], "%s N%d: dano" % [type_id, level])
		_check(is_equal_approx(cfg.range_for(type_id, 1), e[3]), "%s: alcance N1" % type_id)
	_check(is_equal_approx(cfg.range_for("machine_gun", 2), 6.6) and is_equal_approx(cfg.range_for("machine_gun", 3), 7.2), "alcance cresce 10% por nível")
	_check(cfg.range_for("generator", 1) == 0.0, "quem não é torre não tem alcance")


func _test_config_rejects_invalid() -> void:
	var data := TowerData.new()
	data.type_id = "x"
	_check(data.validate().is_empty(), "dados mínimos válidos")
	data.kind = "missile"
	data.interval = 0.0
	data.base_range = 0.0
	data.damage_by_level = [1, 0, 1]
	_check(data.validate().size() == 5, "cinco erros apontados")
	_check(not CombatConfig.new().validate().is_empty(), "sem torres é inválido")


func _test_range_boundary() -> void:
	_setup()
	_tower("machine_gun")
	var far := _creature("brute", 0.0)
	crs.advance(2.0)
	_check(far.hp == 1000, "fora do alcance não recebe dano")
	# Anda na rota até encontrar os dois lados da borda dos 6 blocos.
	var p := 0.0
	while CENTER.distance_to(crs.route.position_at(p)) > 6.0:
		p += 0.01
	far.progress = p - 0.02
	crs.advance(1.0)
	_check(far.hp == 1000 and _distance(far) > 6.0, "logo além da borda não é atingida")
	far.progress = p
	crs.advance(0.05)
	_check(far.hp == 990, "logo dentro da borda é atingida na hora")


func _test_every_tower_reaches_route() -> void:
	_setup()
	var cfg := load(COMBAT_PATH) as CombatConfig
	for data in cfg.towers:
		var reached := false
		var p := 0.0
		while p < crs.route.length:
			reached = reached or CENTER.distance_to(crs.route.position_at(p)) <= cfg.range_for(data.type_id, 1)
			p += 0.1
		_check(reached, "%s N1 alcança a rota do módulo vizinho" % data.type_id)


func _test_damage_rate_per_level() -> void:
	for type_id: String in ["machine_gun", "laser", "flamethrower"]:
		for level in range(1, 4):
			_setup()
			_tower(type_id, level)
			var c := _creature("brute", 18.0)
			c.hp = 100000
			crs.advance(9.99)
			var expected: int = (load(COMBAT_PATH) as CombatConfig).find(type_id).damage_for(level) * 20
			_check(100000 - c.hp == expected, "%s N%d: 20 disparos em 10 s (dano %d, esperado %d)" % [type_id, level, 100000 - c.hp, expected])


func _test_keeps_target_then_switches() -> void:
	_setup()
	_tower("laser")
	var first := _creature("infiltrator", 15.0)
	crs.advance(0.1)
	var closer := _creature("infiltrator", 18.0)
	crs.advance(1.0)
	_check(_distance(closer) < _distance(first), "cenário: a segunda está mais perto")
	_check(first.hp < 300 and closer.hp == 300, "mantém o alvo enquanto ele estiver no alcance")
	first.progress = 0.0
	crs.advance(1.0)
	_check(closer.hp < 300, "troca quando o alvo sai do alcance")
	first.progress = 15.0
	crs.advance(20.0)
	_check(closer.state == Creature.State.DEAD and first.state == Creature.State.DEAD, "ao morrer o alvo, passa para outro")


func _test_nearest_and_shared_target() -> void:
	_setup()
	_tower("laser")
	_tower("machine_gun", 1, Vector2i(3, 2) + Vector2i(0, -1))
	var far := _creature("brute", 15.0)
	var near := _creature("brute", 18.0)
	crs.advance(0.05)
	_check(near.hp == 1000 - 30 and far.hp == 1000, "duas torres miram a mesma, a mais próxima")


func _test_flamethrower_hits_all() -> void:
	_setup()
	_tower("flamethrower")
	var a := _creature("brute", 17.0)
	var b := _creature("raider", 18.0)
	var out := _creature("raider", 0.0)
	crs.advance(0.05)
	_check(a.hp == 990 and b.hp == 490, "atinge todas dentro do alcance")
	_check(out.hp == 500, "não atinge fora do alcance")


func _test_missile_flight() -> void:
	_setup()
	_tower("missile_launcher")
	var c := _creature("brute", 18.0)
	crs.advance(0.1)
	_check(com.missiles.size() == 1 and c.hp == 1000, "dano só no impacto")
	crs.advance(0.5)
	_check(com.missiles.is_empty() and c.hp == 950, "míssil causa o dano ao chegar")
	c.hp = 100000
	crs.advance(15.0)
	_check(100000 - c.hp == 500, "um disparo a cada 1,5 s (dano %d)" % (100000 - c.hp))


func _test_missile_retarget() -> void:
	_setup()
	_tower("missile_launcher")
	var first := _creature("infiltrator", 18.0)
	var second := _creature("raider", 14.0)
	crs.advance(0.1)
	crs.damage(first, 999)
	crs.advance(1.0)
	_check(second.hp == 450, "alvo morto antes do impacto: o míssil procura outro")


func _test_missile_follows_out_of_range() -> void:
	_setup()
	_tower("missile_launcher")
	var c := _creature("raider", 18.0)
	crs.advance(0.1)
	c.progress = 40.0
	_check(_distance(c) > 8.0, "cenário: alvo fora do alcance")
	crs.advance(4.0)
	_check(c.hp == 450, "míssil continua mesmo com o alvo fora do alcance, e a torre não lança outro")


func _test_missile_vanishes_without_target() -> void:
	_setup()
	_tower("missile_launcher")
	var c := _creature("infiltrator", 18.0)
	var far := _creature("raider", 0.0)
	crs.advance(0.1)
	crs.damage(c, 999)
	crs.advance(0.05)
	_check(com.missiles.is_empty(), "sem outro alvo no alcance, o míssil some")
	crs.advance(5.0)
	_check(far.hp == 500, "e não causa dano a quem está longe")


func _test_only_operational_towers_fire() -> void:
	_setup()
	var tower := _tower("laser")
	var c := _creature("brute", 18.0)
	for state in [Installation.State.IMPLANTING, Installation.State.INACTIVE, Installation.State.DEMOLISHING, Installation.State.UPGRADING]:
		tower.state = state
		crs.advance(2.0)
		_check(c.hp == 1000, "torre no estado %d não atira" % state)
	tower.state = Installation.State.ACTIVE
	crs.advance(0.05)
	_check(c.hp == 980, "volta a atirar, com um só disparo e sem acumular os perdidos")
	con.installations.erase(tower)
	crs.advance(2.0)
	_check(c.hp == 980, "torre removida não atira")


## Partida curta com movimento real: mesmo resultado a 10, 30, 60 e 144 FPS e num quadro só.
func _test_independent_of_fps() -> void:
	var results: Array[int] = []
	for fps: float in [0.025, 10.0, 30.0, 60.0, 144.0]:
		_setup(1.0)
		_tower("machine_gun")
		_tower("missile_launcher", 1, Vector2i(3, 1))
		var c := _creature("brute", 0.0)
		for i in roundi(40.0 * fps):
			crs.advance(1.0 / fps)
		results.append(1000 - c.hp)
	_check(results.min() > 0, "houve dano")
	# Tolerância: um disparo a mais ou a menos na borda do alcance.
	_check(results.max() - results.min() <= 50, "dano igual em qualquer FPS: %s" % [results])


func _test_invalid_creation() -> void:
	_setup()
	_check(CombatManager.create(null, con, crs) == null, "sem configuração não cria")
	_check(CombatManager.create(load(COMBAT_PATH) as CombatConfig, null, crs) == null, "sem construção não cria")


func _test_scene() -> void:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var building := main.get_node("Construction") as ConstructionLayer
	var creature_layer := main.get_node("Creatures") as CreatureLayer
	var combat := main.get_node("Combat") as CombatLayer
	_check(combat.manager != null, "a cena principal cria o combate")
	_check(building.highlighted_building().is_empty(), "sem seleção não há círculo de alcance")
	for r in ConstructionManager.RESOURCES:
		building.manager.stock[r] = 1000
	building.manager.place_module(Vector2i(2, 0), "research_center")
	building.manager.advance(10.0)
	building._start_preview(MODULE, "laser")
	_check(building.highlighted_building().get("type_id", "") == "laser", "pré-visualização mostra o alcance")
	var circle := building._range_rect()
	_check(circle.has_area() and not circle.intersects(building._menu.get_global_rect()), "o menu não cobre o círculo de alcance")
	building.confirm_preview()
	building.manager.advance(10.0)
	building.process_tap(building.area_screen_center(Rect2i(MODULE * 4, Vector2i(4, 4))))
	_check(building.highlighted_building().get("level", 0) == 1, "torre tocada mostra o alcance")
	building._cancel_all()
	for data in creature_layer.creature_config.creatures:
		creature_layer.manager.spawn(data.type_id)
		creature_layer.manager.advance(2.0)
	creature_layer.manager.advance(13.0)
	_check(creature_layer.manager.creatures[0].hp < creature_layer.manager.creatures[0].data.max_hp
		or creature_layer.manager.creatures.size() < 6, "na cena real, a torre fere as criaturas")
	await process_frame
	main.queue_free()
	await process_frame
