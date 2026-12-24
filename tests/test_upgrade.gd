## Testes de evolução e Centro de Pesquisa. Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_upgrade.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"
const CENTER := Vector2i(12, 0)
const TOWER := Vector2i(16, 0)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_research_required_for_towers()
	_test_upgrade_flow()
	_test_upgrade_limits()
	_test_refund_includes_upgrades()
	_test_center_off_does_not_stop_running_upgrade()
	_test_queue_resumes_after_upgrade()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _manager(amount := 5000) -> ConstructionManager:
	var m := ConstructionManager.create(load(MAP_PATH) as MapConfig, load(CON_PATH) as ConstructionConfig,
		load(ECON_PATH) as EconomyConfig)
	for resource in ConstructionManager.RESOURCES:
		m.stock[resource] = amount
	return m


## Constrói e devolve a instalação já ativa.
func _built(m: ConstructionManager, cell: Vector2i, type_id: String) -> Installation:
	_check(m.place_on_terrain(cell, type_id) == "", "%s deve ser construído" % type_id)
	m.advance(10.0)
	return m.installation_at_cell(cell)


func _test_research_required_for_towers() -> void:
	var m := _manager()
	for tower in ["machine_gun", "laser", "flamethrower", "missile_launcher"]:
		_check(m.validate_on_terrain(TOWER, tower) == "research_required_1", "%s exige Centro N1" % tower)
	for aux in ["research_center", "matter_converter", "space_elevator", "recovery_station"]:
		_check(m.validate_on_terrain(TOWER, aux) == "", "%s N1 não exige Centro" % aux)
	_check(m.validate_at_point(0, "ore_extractor") == "", "extrator N1 não exige Centro")
	_check(m.validate_at_point(2, "generator") == "", "gerador N1 não exige Centro")

	m.place_on_terrain(CENTER, "research_center")
	_check(m.validate_on_terrain(TOWER, "laser") == "research_required_1", "Centro em implantação ainda não libera")
	m.advance(10.0)
	_check(m.validate_on_terrain(TOWER, "laser") == "", "Centro N1 ativo libera torres")
	m.installation_at_cell(CENTER).state = Installation.State.INACTIVE
	_check(m.validate_on_terrain(TOWER, "laser") == "research_required_1", "Centro desligado bloqueia torres novas")


func _test_upgrade_flow() -> void:
	var m := _manager()
	var center := _built(m, CENTER, "research_center")
	var tower := _built(m, TOWER, "laser")
	_check(m.validate_upgrade(tower.id) == "research_required_2", "torre N2 exige Centro N2")

	var events := []
	m.upgrade_started.connect(func(i): events.append(["início", i.id]))
	m.upgrade_finished.connect(func(i): events.append(["fim", i.id, i.level]))
	var energy: int = m.stock["energy"]
	var ore: int = m.stock["ore"]
	_check(m.upgrade_by_id(center.id) == "", "Centro evolui sem depender de outro")
	_check(m.stock["energy"] == energy - 100 and m.stock["ore"] == ore - 100, "N2 custa 100 de cada")
	_check(center.state == Installation.State.UPGRADING and center.level == 1, "nível só sobe ao concluir")
	_check(not m.is_operational(center), "em evolução não opera")
	_check(m.upgrade_by_id(center.id) == "not_active", "não evolui duas vezes ao mesmo tempo")
	_check(m.demolish_by_id(center.id) == "not_active", "não desmonta durante a evolução")
	m.advance(5.0)
	_check(is_equal_approx(m.get_progress(center), 0.5), "progresso de 50% aos 5 s")
	m.advance(5.0)
	_check(center.level == 2 and center.state == Installation.State.ACTIVE, "Centro N2 após 10 s")
	_check(events == [["início", center.id], ["fim", center.id, 2]], "sinais de evolução: %s" % str(events))

	_check(m.upgrade_by_id(tower.id) == "", "Centro N2 libera torre N2")
	m.advance(10.0)
	_check(tower.level == 2, "torre deve ficar N2")
	_check(m.validate_upgrade(tower.id) == "research_required_3", "torre N3 exige Centro N3")


func _test_upgrade_limits() -> void:
	var m := _manager()
	_check(m.upgrade_by_id(99) == "no_installation", "id inexistente deve ser recusado")
	var center := _built(m, CENTER, "research_center")
	m.stock["ore"] = 99
	var energy: int = m.stock["energy"]
	_check(m.upgrade_by_id(center.id) == "insufficient_resources", "sem recursos não evolui")
	_check(m.stock["energy"] == energy and m.stock["ore"] == 99, "recusa não debita")
	m.stock["ore"] = 5000
	m.upgrade_by_id(center.id)
	m.advance(10.0)
	var before: int = m.stock["ore"]
	m.upgrade_by_id(center.id)
	_check(m.stock["ore"] == before - 150, "N3 custa 150")
	m.advance(10.0)
	_check(center.level == 3, "Centro chega ao N3")
	_check(m.validate_upgrade(center.id) == "max_level", "N4 não é alcançado por evolução")


func _test_refund_includes_upgrades() -> void:
	var m := _manager()
	var center := _built(m, CENTER, "research_center")
	m.upgrade_by_id(center.id)
	m.advance(10.0)
	var refund := {}
	m.demolition_finished.connect(func(_i, r): refund.merge(r, true))
	m.demolish_by_id(center.id)
	m.advance(10.0)
	_check(refund.get("energy") == 75 and refund.get("ore") == 75, "devolve 50%% de 50 + 100: %s" % refund)


func _test_center_off_does_not_stop_running_upgrade() -> void:
	var m := _manager()
	var center := _built(m, CENTER, "research_center")
	center.level = 2
	var tower := _built(m, TOWER, "laser")
	m.upgrade_by_id(tower.id)
	center.state = Installation.State.INACTIVE
	m.advance(10.0)
	_check(tower.level == 2, "evolução iniciada termina mesmo com o Centro desligado")


func _test_queue_resumes_after_upgrade() -> void:
	var m := _manager()
	_built(m, CENTER, "research_center").level = 2
	var elevator := _built(m, TOWER, "space_elevator")
	m.elevator_send_by_id(elevator.id, "ore")
	_check(m.upgrade_by_id(elevator.id) == "", "elevador com fila pode evoluir")
	m.advance(9.0)
	_check(m.ship_stock["ore"] == 0, "fila parada durante a evolução")
	m.advance(1.0)
	m.advance(5.0)
	_check(m.ship_stock["ore"] == 10, "fila continua após a evolução")
	m.elevator_send_by_id(elevator.id, "ore")
	m.advance(5.0)
	_check(m.ship_stock["ore"] == 25, "elevador N2 envia lotes de 15")
