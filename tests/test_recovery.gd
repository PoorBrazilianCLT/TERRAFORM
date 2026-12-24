## Testes de roubo e recuperação de orbes. Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_recovery.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"
const CREATURES_PATH := "res://data/creatures/creature_config.tres"
const RECOVERY_PATH := "res://data/recovery/recovery_config.tres"
## Pontos de extração do mapa: 1 = biomassa em (12,8); 2 = biomassa em (16,20).
const FIRST := 1
const SECOND := 2

var _checks := 0
var _failures := 0
var con: ConstructionManager
var crs: CreatureManager
var orbs: OrbRecoveryManager
var events: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_config()
	_test_nearest_distance()
	_test_steals_by_category()
	_test_steals_once_and_only_when_passing()
	_test_limited_by_stock()
	_test_no_theft_without_building()
	_test_grace_after_construction()
	_test_exit_loses_orbs()
	_test_death_returns_orbs()
	_test_return_to_other_building_or_entrance()
	_test_station_bonus()
	_test_pick_up()
	_test_predator_stacks()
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


func _setup() -> void:
	con = ConstructionManager.create(load(MAP_PATH) as MapConfig, load(CON_PATH) as ConstructionConfig, load(ECON_PATH) as EconomyConfig)
	crs = CreatureManager.create(load(MAP_PATH) as MapConfig, load(CREATURES_PATH) as CreatureConfig)
	orbs = OrbRecoveryManager.create(load(RECOVERY_PATH) as RecoveryConfig, con, crs)
	events = []
	orbs.orbs_stolen.connect(func(_c, r, n): events.append("stolen %s %d" % [r, n]))
	orbs.orbs_recovered.connect(func(r, n, _p): events.append("recovered %s %d" % [r, n]))
	orbs.orbs_lost.connect(func(r, n): events.append("lost %s %d" % [r, n]))
	orbs.orbs_picked_up.connect(func(_c, r, n): events.append("picked %s %d" % [r, n]))
	_stock(1000, 1000)


func _stock(biomass: int, energy: int) -> void:
	con.stock["biomass"] = biomass
	con.stock["energy"] = energy
	con.stock["ore"] = 1000


## Constrói e deixa passar a carência de roubo. O estoque volta a 1.000 para facilitar as contas.
func _build(point: int, type_id: String) -> Installation:
	_check(con.place(point, type_id) == "", "%s deve ser construído" % type_id)
	con.advance(10.0)
	crs.advance(3.1)
	_stock(1000, 1000)
	return con.get_installation_at_point(point)


func _site(inst: Installation) -> float:
	return crs.route.nearest_distance(Vector2(inst.footprint.position) + Vector2(1.5, 1.5))


func _creature(type_id: String, progress: float) -> Creature:
	var c := crs.spawn(type_id)
	c.progress = progress
	c.previous_progress = progress
	return c


func _test_config() -> void:
	var cfg := load(CREATURES_PATH) as CreatureConfig
	_check(cfg.validate().is_empty(), "catálogo válido")
	var expected := {
		"infiltrator": [["biomass"], 1, 1, false], "raider": [["biomass", "energy"], 3, 3, false],
		"brute": [["biomass", "energy"], 5, 5, false], "armored": [["energy"], 5, 5, false],
		"predator": [["biomass", "energy"], 3, 4, true], "adaptive": [["biomass", "energy"], 3, 3, false],
	}
	for type_id: String in expected:
		var d := cfg.find(type_id)
		var e: Array = expected[type_id]
		_check(Array(d.steals) == e[0] and d.steal_amount == e[1] and d.carry_limit == e[2] and d.stacks_dropped_orbs == e[3], "%s: roubo aprovado" % type_id)
	var bad := CreatureData.new()
	bad.type_id = "x"
	bad.steals = ["ore"]
	bad.carry_limit = 0
	_check(bad.validate().size() == 2, "minério e carga inválida são recusados")
	var rec := load(RECOVERY_PATH) as RecoveryConfig
	_check(rec.validate().is_empty(), "configuração de recuperação válida")
	_check(rec.theft_grace_seconds == 3.0 and rec.return_speed == 0.5, "carência e velocidade aprovadas")
	_check(Array(rec.station_bonus_percent_by_level) == [10, 25, 50, 75], "bônus das estações do GDD")
	var wrong := RecoveryConfig.new()
	wrong.return_speed = 0.0
	wrong.theft_grace_seconds = -1.0
	_check(wrong.validate().size() == 2, "valores inválidos são apontados")


func _test_nearest_distance() -> void:
	var route := RoutePath.create([Vector2i(0, 0), Vector2i(4, 0), Vector2i(4, 4)] as Array[Vector2i])
	_check(is_equal_approx(route.nearest_distance(Vector2(2, -3)), 2.0), "projeta no primeiro trecho")
	_check(is_equal_approx(route.nearest_distance(Vector2(9, 3)), 7.0), "projeta no segundo trecho")
	_check(route.nearest_distance(Vector2(-5, 0)) == 0.0, "antes do início")


func _test_steals_by_category() -> void:
	var amounts := {"infiltrator": 1, "raider": 3, "brute": 5, "armored": 5, "predator": 3, "adaptive": 3}
	for type_id: String in amounts:
		for building: String in ["biomass_producer", "generator"]:
			_setup()
			var inst := _build(FIRST, building)
			var resource := "biomass" if building == "biomass_producer" else "energy"
			var c := _creature(type_id, _site(inst) - 0.5)
			crs.advance(1.0)
			var allowed: bool = c.data.steals.has(resource)
			var expected: int = amounts[type_id] if allowed else 0
			_check(1000 - con.stock[resource] == expected and c.carried_amount == expected, "%s em %s leva %d" % [type_id, building, expected])
			_check(con.stock["ore"] == 1000, "%s nunca rouba minério" % type_id)


func _test_steals_once_and_only_when_passing() -> void:
	_setup()
	var a := _build(FIRST, "biomass_producer")
	var b := _build(SECOND, "biomass_producer")
	_check(_site(a) < _site(b), "cenário: a rota passa primeiro pelo ponto 1")
	var c := _creature("raider", _site(a) - 1.0)
	crs.advance(0.9)
	_check(con.stock["biomass"] == 1000, "antes de passar não rouba")
	crs.advance(_site(b) - _site(a) + 2.0)
	_check(con.stock["biomass"] == 997 and events == ["stolen biomass 3"], "rouba uma única vez, no primeiro prédio")
	_check(c.state == Creature.State.WALKING, "segue andando")


func _test_limited_by_stock() -> void:
	_setup()
	var a := _build(FIRST, "biomass_producer")
	var b := _build(SECOND, "biomass_producer")
	_stock(2, 1000)
	var c := _creature("brute", _site(a) - 0.5)
	crs.advance(1.0)
	_check(con.stock["biomass"] == 0 and c.carried_amount == 2, "leva só o que houver")
	var late := _creature("raider", _site(a) - 0.5)
	crs.advance(1.0)
	_check(late.carried_amount == 0 and not late.has_stolen and con.stock["biomass"] == 0, "estoque vazio: nada, e nunca negativo")
	_stock(10, 1000)
	crs.advance(_site(b) - _site(a) + 1.0)
	_check(late.carried_amount == 3, "sem ter roubado, tenta no próximo prédio")


func _test_no_theft_without_building() -> void:
	_setup()
	var extractor := _build(0, "ore_extractor")
	_check(extractor != null, "cenário: só um extrator")
	crs.spawn("brute")
	crs.advance(60.0)
	_check(con.stock["biomass"] == 1000 and con.stock["energy"] == 1000 and con.stock["ore"] == 1000, "sem produtor nem gerador não há roubo")
	_check(events.is_empty(), "nenhum aviso")


func _test_grace_after_construction() -> void:
	_setup()
	con.place(FIRST, "generator")
	var site := _site(con.get_installation_at_point(FIRST))
	_stock(1000, 1000)
	_creature("raider", site - 0.5)
	crs.advance(1.0)
	_check(con.stock["energy"] == 1000, "em obra não é roubado")
	con.advance(10.0)
	_stock(1000, 1000)
	_creature("raider", site - 2.8)
	crs.advance(2.9)
	_check(con.stock["energy"] == 1000, "nos 3 s após concluir não é roubado")
	_creature("raider", site - 0.2)
	crs.advance(0.4)
	_check(con.stock["energy"] == 997, "depois dos 3 s já pode ser roubado")


func _test_exit_loses_orbs() -> void:
	_setup()
	var a := _build(FIRST, "generator")
	_creature("armored", _site(a) - 0.5)
	crs.advance(60.0)
	_check(events == ["stolen energy 5", "lost energy 5"], "perda definitiva só na saída: %s" % [events])
	_check(con.stock["energy"] == 995 and orbs.groups.is_empty(), "o estoque não recebe de volta")


func _test_death_returns_orbs() -> void:
	_setup()
	var a := _build(FIRST, "generator")
	var c := _creature("raider", _site(a) - 0.5)
	crs.advance(4.5)
	crs.damage(c, 9999)
	_check(orbs.groups.size() == 1 and con.stock["energy"] == 997, "ao morrer, os orbes caem e ainda não voltaram")
	crs.advance(7.8)
	_check(orbs.groups.size() == 1, "4 blocos a 0,5 bloco/s: ainda a caminho aos 7,8 s")
	crs.advance(0.4)
	_check(con.stock["energy"] == 1000 and orbs.groups.is_empty(), "entregues no prédio aos 8 s")
	_check(events == ["stolen energy 3", "recovered energy 3"], "avisos na ordem")
	var clean := _creature("raider", 1.0)
	crs.damage(clean, 9999)
	_check(orbs.groups.is_empty(), "quem não carrega nada não deixa orbes")


func _test_return_to_other_building_or_entrance() -> void:
	_setup()
	var a := _build(FIRST, "generator")
	var b := _build(SECOND, "generator")
	_creature("raider", _site(b) - 0.5)
	crs.advance(1.0)
	crs.damage(crs.creatures[0], 9999)
	con.installations.erase(b)
	crs.advance((_site(b) - _site(a)) * 2.0 + 2.0)
	_check(con.stock["energy"] == 1000 and events[-1] == "recovered energy 3", "sem o prédio roubado, entrega no compatível seguinte")
	_setup()
	a = _build(FIRST, "generator")
	_creature("raider", _site(a) - 0.5)
	crs.advance(1.0)
	crs.damage(crs.creatures[0], 9999)
	con.installations.erase(a)
	con.place(FIRST, "biomass_producer")
	con.advance(10.0)
	_stock(1000, 997)
	crs.advance(_site(a) * 2.0 - 1.0)
	_check(orbs.groups.size() == 1, "prédio de outro recurso não recebe")
	crs.advance(3.0)
	_check(con.stock["energy"] == 1000 and orbs.groups.is_empty(), "sem compatível, volta ao estoque na entrada")


func _test_station_bonus() -> void:
	_setup()
	_check(is_equal_approx(orbs.current_return_speed(), 0.5), "sem estação: velocidade-base")
	con.place_module(Vector2i(3, 0), "recovery_station")
	_check(is_equal_approx(orbs.current_return_speed(), 0.5), "em obra não acelera")
	con.advance(10.0)
	_check(is_equal_approx(orbs.current_return_speed(), 0.55), "uma N1: +10%")
	con.place_module(Vector2i(4, 0), "recovery_station")
	con.advance(10.0)
	_check(is_equal_approx(orbs.current_return_speed(), 0.6), "duas N1: +20%, somando sobre a base")
	for inst in con.installations:
		inst.level = 3
	_check(is_equal_approx(orbs.current_return_speed(), 1.0), "duas N3: +100%")
	con.installations[0].state = Installation.State.INACTIVE
	_check(is_equal_approx(orbs.current_return_speed(), 0.75), "desligada não conta")


## Grupo de orbes parado no caminho, sem prédios por perto.
func _drop(resource: String, amount: int, progress: float) -> OrbGroup:
	var group := OrbGroup.new(resource, amount, progress)
	orbs.groups.append(group)
	return group


func _test_pick_up() -> void:
	_setup()
	var group := _drop("biomass", 5, 20.0)
	var blind := _creature("armored", 19.0)
	crs.advance(1.0)
	_check(group.amount == 5 and blind.carried_amount == 0, "a Blindada não recolhe biomassa")
	var small := _creature("infiltrator", group.progress - 0.5)
	crs.advance(1.0)
	_check(small.carried_amount == 1 and group.amount == 4, "recolhe até o próprio limite; o resto segue voltando")
	var ahead := _creature("raider", group.progress + 1.0)
	crs.advance(1.0)
	_check(ahead.carried_amount == 0, "quem está à frente não volta para recolher")
	var raider := _creature("raider", group.progress - 0.5)
	crs.advance(1.0)
	_check(raider.carried_amount == 3 and group.amount == 1, "Saqueadora recolhe 3")
	_drop("biomass", 2, raider.progress + 0.5)
	crs.advance(1.0)
	_check(raider.carried_amount == 3, "já carregando, não acumula")
	crs.damage(raider, 9999)
	_check(orbs.groups.any(func(g: OrbGroup) -> bool: return g.amount == 3), "morta, devolve o que recolheu")
	_check(con.stock["biomass"] == 1000, "recolher não mexe no estoque")


func _test_predator_stacks() -> void:
	_setup()
	var a := _build(FIRST, "generator")
	var p := _creature("predator", _site(a) - 0.2)
	crs.advance(0.5)
	_check(p.carried_amount == 3, "Predadora rouba 3")
	_drop("biomass", 2, p.progress + 0.5)
	crs.advance(1.0)
	_check(p.carried_amount == 3 and p.carried_resource == "energy", "não mistura recursos")
	var group := _drop("energy", 2, p.progress + 0.5)
	crs.advance(1.0)
	_check(p.carried_amount == 4 and group.amount == 1, "acumula o mesmo recurso até 4")


func _test_independent_of_fps() -> void:
	var results: Array[String] = []
	for fps: float in [0.02, 10.0, 60.0, 144.0]:
		_setup()
		_build(FIRST, "biomass_producer")
		for type_id in ["infiltrator", "raider", "brute", "predator"]:
			crs.spawn(type_id)
		var frames := roundi(50.0 * fps)
		for i in frames:
			crs.advance(1.0 / fps)
		results.append("%d %s" % [con.stock["biomass"], events])
	_check(results.all(func(r: String) -> bool: return r == results[0]), "mesmo resultado em qualquer FPS: %s" % [results])
	_check(results[0].begins_with("988"), "cenário: 12 orbes levados")


func _test_invalid_creation() -> void:
	_setup()
	_check(OrbRecoveryManager.create(null, con, crs) == null, "sem configuração não cria")
	_check(OrbRecoveryManager.create(load(RECOVERY_PATH) as RecoveryConfig, con, null) == null, "sem criaturas não cria")


func _test_scene() -> void:
	var main := (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var layer := main.get_node("Orbs") as OrbLayer
	_check(layer.manager != null, "a cena principal cria a recuperação")
	con = (main.get_node("Construction") as ConstructionLayer).manager
	crs = (main.get_node("Creatures") as CreatureLayer).manager
	con.place(FIRST, "generator")
	con.advance(10.0)
	crs.advance(3.1)
	var before: int = con.stock["energy"]
	var site := _site(con.get_installation_at_point(FIRST))
	_creature("raider", site - 0.2)
	crs.advance(0.5)
	_check(con.stock["energy"] == before - 3, "na cena real, a criatura rouba")
	await process_frame
	crs.damage(crs.creatures[0], 9999)
	await process_frame
	crs.advance(2.0)
	_check(con.stock["energy"] == before, "e o recurso volta")
	_check(layer._texts.size() == 2, "textos de roubo e recuperação aparecem")
	main.queue_free()
	await process_frame
