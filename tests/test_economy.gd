## Testes da etapa 4 (economia). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_economy.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const ECON_PATH := "res://data/economy/economy_config.tres"
const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"

var _checks := 0
var _failures := 0
var _next_id := 1


func _initialize() -> void:
	_test_config()
	_test_cycle_timing()
	_test_production_and_consumption()
	_test_inactive_states_do_not_operate()
	_test_level_table()
	_test_shortage_shutdown()
	_test_generator_never_shut_down()
	_test_shutdown_priority()
	_test_determinism_independent_of_list_order()
	_test_no_automatic_reactivation()
	_test_stock_never_negative()
	_test_integration_with_construction()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _econ_config() -> EconomyConfig:
	return (load(ECON_PATH) as EconomyConfig).duplicate(true) as EconomyConfig


func _economy(initial_energy := -1) -> EconomyManager:
	var cfg := _econ_config()
	if initial_energy >= 0:
		cfg.initial_energy = initial_energy
	return EconomyManager.create(cfg)


## Instalação de teste. order define a ordem de criação.
func _inst(type_id: String, order: int, state: Installation.State, level := 1) -> Installation:
	var i := Installation.new()
	i.id = _next_id
	_next_id += 1
	i.type_id = type_id
	i.order = order
	i.state = state
	i.level = level
	return i


# --- Configuração -----------------------------------------------------------

func _test_config() -> void:
	var cfg := _econ_config()
	_check(cfg.validate().is_empty(), "configuração aprovada deve ser válida: %s" % cfg.validate())
	_check(cfg.cycle_seconds == 10.0, "ciclo deve ser 10 s")
	_check(cfg.building_for("generator") != null and cfg.building_for("inexistente") == null,
		"busca de edifício por tipo")

	var bad_cycle := _econ_config()
	bad_cycle.cycle_seconds = 0.0
	_check(not bad_cycle.validate().is_empty(), "ciclo 0 deve ser inválido")

	var bad_table := _econ_config()
	bad_table.production_by_level = PackedInt32Array([10, 14])
	_check(not bad_table.validate().is_empty(), "tabela com tamanho errado deve ser inválida")

	var dup := _econ_config()
	dup.buildings.append(dup.building_for("generator"))
	_check(not dup.validate().is_empty(), "type_id duplicado deve ser inválido")

	_check(EconomyManager.create(bad_cycle) == null, "economia não deve ser criada com configuração inválida")
	_check(EconomyManager.create(null) == null, "economia não deve ser criada sem configuração")


# --- Relógio do ciclo --------------------------------------------------------

func _test_cycle_timing() -> void:
	var e := _economy()
	var list: Array = [_inst("ore_extractor", 1, Installation.State.ACTIVE)]
	e.advance(9.99, list)
	_check(e.cycles_run == 0, "nenhum ciclo antes de 10 s")
	e.advance(0.01, list)
	_check(e.cycles_run == 1, "primeiro ciclo aos 10 s")

	var many := _economy()
	for i in 1000:
		many.advance(0.01, list)
	_check(many.cycles_run == 1, "1000 passos de 0,01 s devem gerar exatamente 1 ciclo (recebido %d)" % many.cycles_run)

	var big := _economy()
	big.advance(25.0, list)
	_check(big.cycles_run == 2, "delta de 25 s deve executar 2 ciclos (recebido %d)" % big.cycles_run)

	var neg := _economy()
	neg.advance(-5.0, list)
	_check(neg.cycles_run == 0, "delta negativo deve ser ignorado")


# --- Produção e consumo -------------------------------------------------------

func _test_production_and_consumption() -> void:
	var e := _economy()
	var ore := _inst("ore_extractor", 1, Installation.State.ACTIVE)
	e.run_cycle([ore])
	_check(e.stock["ore"] == 310, "extrator N1 deve produzir 10 minério por ciclo (recebido %d)" % e.stock["ore"])
	_check(e.stock["energy"] == 299, "extrator N1 deve consumir 1 energia por ciclo (recebido %d)" % e.stock["energy"])

	var bio := _economy()
	bio.run_cycle([_inst("biomass_producer", 1, Installation.State.ACTIVE)])
	_check(bio.stock["biomass"] == 60, "produtor de biomassa N1 deve produzir 10")
	_check(bio.stock["energy"] == 299, "produtor de biomassa deve consumir 1 energia")

	var gen := _economy()
	gen.run_cycle([_inst("generator", 1, Installation.State.ACTIVE)])
	_check(gen.stock["energy"] == 309, "gerador N1 deve ter saldo +9 (300 + 10 - 1), recebido %d" % gen.stock["energy"])

	var report_received := {}
	var e2 := _economy()
	e2.cycle_completed.connect(func(r): report_received.merge(r, true))
	e2.run_cycle([_inst("ore_extractor", 1, Installation.State.ACTIVE)])
	_check(report_received.get("produced", {}).get("ore") == 10, "relatório deve informar 10 minério produzido")
	_check(report_received.get("consumed_energy") == 1, "relatório deve informar 1 energia consumida")
	_check(report_received.get("shutdowns") == 0, "relatório sem desligamento deve informar 0")


# --- Estados que não operam --------------------------------------------------

func _test_inactive_states_do_not_operate() -> void:
	var e := _economy()
	var list: Array = [
		_inst("ore_extractor", 1, Installation.State.IMPLANTING),
		_inst("biomass_producer", 2, Installation.State.DEMOLISHING),
		_inst("generator", 3, Installation.State.INACTIVE),
	]
	var before: Dictionary = e.stock.duplicate()
	e.run_cycle(list)
	_check(e.stock == before, "instalações em implantação, desmontagem ou desligadas não produzem nem consomem: %s" % e.stock)


# --- Nível ----------------------------------------------------------------------

func _test_level_table() -> void:
	# Tabelas GDD: produção 10/14/18/22; consumo 1/2/3/1.
	var expected_prod := [10, 14, 18, 22]
	var expected_cons := [1, 2, 3, 1]
	for lvl in range(1, 5):
		var e := _economy()
		e.run_cycle([_inst("generator", 1, Installation.State.ACTIVE, lvl)])
		var net: int = expected_prod[lvl - 1] - expected_cons[lvl - 1]
		_check(e.stock["energy"] == 300 + net, "gerador N%d deve ter saldo %+d" % [lvl, net])
	var e4 := _economy()
	e4.run_cycle([_inst("ore_extractor", 1, Installation.State.ACTIVE, 4)])
	_check(e4.stock["ore"] == 322, "extrator N4 deve produzir 22")


# --- Desligamento por falta de energia ------------------------------------------

func _test_shortage_shutdown() -> void:
	var e := _economy(0)
	var ore := _inst("ore_extractor", 1, Installation.State.ACTIVE)
	var shut_events := []
	e.installation_shut_down.connect(func(i): shut_events.append(i.id))
	e.run_cycle([ore])
	_check(ore.state == Installation.State.INACTIVE, "sem energia, o extrator deve ser desligado")
	_check(shut_events == [ore.id], "desligamento deve emitir sinal")
	_check(e.stock["energy"] == 0, "energia não pode ficar negativa (recebido %d)" % e.stock["energy"])
	_check(e.stock["ore"] == 300, "instalação desligada não pode produzir no ciclo")


func _test_generator_never_shut_down() -> void:
	var e := _economy(0)
	var list: Array = [_inst("generator", 1, Installation.State.ACTIVE)]
	for i in 12:
		list.append(_inst("ore_extractor", 2 + i, Installation.State.ACTIVE))
	e.run_cycle(list)
	# Consumo 13, geração 10 (disponível = 0 + 10): desliga 3 extratores, os mais recentes.
	_check(list[0].state == Installation.State.ACTIVE, "gerador nunca pode ser desligado")
	var shut_orders := []
	for inst in list.slice(1):
		if inst.state == Installation.State.INACTIVE:
			shut_orders.append(inst.order)
	shut_orders.sort()
	_check(shut_orders == [11, 12, 13], "devem ser desligados os 3 extratores mais recentes (recebido %s)" % str(shut_orders))
	_check(e.stock["energy"] == 0, "saldo final deve ser 0 (10 gerados - 10 consumidos), recebido %d" % e.stock["energy"])


func _test_shutdown_priority() -> void:
	# Torre (rank 1) deve ser desligada antes do extrator (rank 3), mesmo sendo mais recente.
	var cfg := _econ_config()
	var tower := BuildingData.new()
	tower.type_id = "tower"
	tower.output_resource = ""
	tower.shutdown_rank = 1
	cfg.buildings.append(tower)
	var e := EconomyManager.create(cfg)
	e.stock["energy"] = 1
	var extractor := _inst("ore_extractor", 1, Installation.State.ACTIVE)
	var t := _inst("tower", 2, Installation.State.ACTIVE)
	e.run_cycle([extractor, t])
	# Consumo 2, disponível 1: desliga a torre (rank 1) e sobra consumo 1 ≤ 1.
	_check(t.state == Installation.State.INACTIVE, "torre (rank 1) deve ser desligada primeiro")
	_check(extractor.state == Installation.State.ACTIVE, "extrator não deve ser desligado se a torre já resolve")
	_check(e.stock["energy"] == 0, "energia final deve ser 0")


# --- Determinismo -------------------------------------------------------------

func _test_determinism_independent_of_list_order() -> void:
	var a := _economy(0)
	var b := _economy(0)
	var list_a: Array = [
		_inst("generator", 1, Installation.State.ACTIVE),
		_inst("ore_extractor", 2, Installation.State.ACTIVE),
		_inst("biomass_producer", 3, Installation.State.ACTIVE),
	]
	var list_b: Array = [list_a[2], list_a[1], list_a[0]]
	a.run_cycle(list_a)
	b.run_cycle(list_b)
	_check(a.stock == b.stock, "resultado não pode depender da ordem da lista: %s vs %s" % [a.stock, b.stock])
	for i in 3:
		_check(list_a[i].state == list_b[2 - i].state, "estados devem ser iguais independentemente da ordem")


# --- Sem religamento automático -------------------------------------------------

func _test_no_automatic_reactivation() -> void:
	var e := _economy(0)
	var ore := _inst("ore_extractor", 1, Installation.State.ACTIVE)
	e.run_cycle([ore])
	_check(ore.state == Installation.State.INACTIVE, "pré-condição: desligado")
	e.stock["energy"] = 500
	e.run_cycle([ore])
	e.run_cycle([ore])
	_check(ore.state == Installation.State.INACTIVE, "desligada não pode religar sozinha, mesmo com energia disponível")


# --- Estoque nunca negativo ----------------------------------------------------

func _test_stock_never_negative() -> void:
	var e := _economy(5)
	var list: Array = []
	for i in 10:
		list.append(_inst("ore_extractor", i + 1, Installation.State.ACTIVE))
	e.run_cycle(list)
	_check(e.stock["energy"] >= 0, "energia nunca pode ser negativa (recebido %d)" % e.stock["energy"])
	var active := 0
	for inst in list:
		if inst.state == Installation.State.ACTIVE:
			active += 1
	# Disponível 5, consumo por extrator 1: exatamente 5 continuam ativos.
	_check(active == 5, "devem continuar 5 extratores ativos com 5 de energia (recebido %d)" % active)
	_check(e.stock["energy"] == 0, "saldo deve zerar: 5 disponíveis - 5 consumidos")


# --- Integração com a construção ------------------------------------------------

func _test_integration_with_construction() -> void:
	var map := (load(MAP_PATH) as MapConfig).duplicate() as MapConfig
	var con := load(CON_PATH) as ConstructionConfig
	var m := ConstructionManager.create(map, con, _econ_config())
	_check(m != null, "gerenciador com economia deve ser criado")
	if m == null:
		return
	var shut := []
	m.installation_shut_down.connect(func(i): shut.append(i.id))

	_check(m.place(0, "ore_extractor") == "", "construção deve iniciar")
	m.advance(10.0)  # ativa e primeiro ciclo (instalação já ativa)
	var inst := m.get_installation_at_point(0)
	_check(inst.state == Installation.State.ACTIVE, "instalação deve estar ativa em 10 s")
	# 300 - 50 (custo) + 10 (primeiro ciclo, com a instalação já ativa) = 260.
	_check(m.stock["ore"] == 260, "primeiro ciclo deve produzir 10 minério (recebido %d)" % m.stock["ore"])

	m.stock["energy"] = 0
	m.advance(10.0)  # segundo ciclo sem energia
	_check(inst.state == Installation.State.INACTIVE, "sem energia, a instalação deve ser desligada pelo gerenciador")
	_check(shut == [inst.id], "gerenciador deve repassar o sinal de desligamento")
	_check(m.demolish(0) == "", "instalação desligada pode ser desmontada")
	_check(m.point_index_at_cell(Vector2i(3, 8)) == 0, "área do ponto continua mapeada")
