## Testes dos auxiliares: Centro de Pesquisa, conversor e elevador. Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_auxiliary.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const ECON_PATH := "res://data/economy/economy_config.tres"
const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"

## Terreno livre usado pelos auxiliares nos testes de integração.
const CONV_CELL := Vector2i(12, 0)
const ELEV_CELL := Vector2i(16, 0)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_converter_queue_rules()
	_test_converter_processing()
	_test_converter_levels()
	_test_elevator_rules()
	_test_elevator_processing()
	_test_integration_services()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _econ() -> EconomyConfig:
	return load(ECON_PATH) as EconomyConfig


func _stock(biomass := 50, energy := 300, ore := 300) -> Dictionary:
	return {"biomass": biomass, "energy": energy, "ore": ore}


func _manager() -> ConstructionManager:
	return ConstructionManager.create(load(MAP_PATH) as MapConfig, load(CON_PATH) as ConstructionConfig, _econ())


# --- Conversor: fila e débito ao enfileirar ------------------------------------

func _test_converter_queue_rules() -> void:
	var cfg := _econ()
	var conv := MatterConverter.new(1)
	var stock := _stock(300, 300, 300)
	_check(conv.enqueue(cfg, stock, "energy") == "invalid_resource", "energia não pode ser entrada do conversor")
	_check(conv.enqueue(cfg, stock, "biomass") == "", "biomassa deve ser aceita")
	_check(stock["biomass"] == 290, "enfileirar debita 10 biomassa imediatamente")
	for i in 9:
		_check(conv.enqueue(cfg, stock, "ore") == "", "lote %d deve caber na fila de 10" % (i + 2))
	_check(conv.enqueue(cfg, stock, "ore") == "queue_full", "11º lote deve ser recusado no N1")
	_check(conv.queued_units(cfg) == 100, "fila deve ter 100 unidades")
	_check(stock["ore"] == 210, "cada lote aceito debita 10 minério ao entrar na fila (9 lotes = 90)")


func _test_converter_processing() -> void:
	var cfg := _econ()
	var conv := MatterConverter.new(1)
	var stock := _stock()
	conv.enqueue(cfg, stock, "biomass")
	_check(stock["biomass"] == 40, "débito ocorre no enfileiramento, não no início")

	conv.advance(5.0, stock, cfg, false)
	_check(conv.queue.size() == 1 and not conv.queue[0].started, "inativo não inicia lote")
	_check(stock["biomass"] == 40, "inativo não altera o débito já feito")

	conv.advance(5.99, stock, cfg, true)
	_check(stock["energy"] == 300, "antes de 6 s não há energia")
	conv.advance(0.01, stock, cfg, true)
	_check(stock["energy"] == 310, "ao concluir, 10 viram 10 de energia")
	_check(conv.queue.is_empty(), "lote concluído sai da fila")

	# Sem recursos suficientes, o lote nem entra na fila (já era impossível enfileirar).
	var poor := _stock(5)
	var c2 := MatterConverter.new(2)
	_check(c2.enqueue(cfg, poor, "biomass") == "insufficient_resources", "sem 10 unidades o lote é recusado")
	_check(poor["biomass"] == 5 and c2.queue.is_empty(), "lote recusado não debita nem entra na fila")

	# Dois lotes seguidos: processados em sequência (6 s cada).
	var c3 := MatterConverter.new(3)
	var s3 := _stock()
	c3.enqueue(cfg, s3, "ore")
	c3.enqueue(cfg, s3, "ore")
	c3.advance(12.0, s3, cfg, true)
	_check(c3.queue.is_empty() and s3["energy"] == 320, "dois lotes em 12 s devem concluir ambos (energia 320)")


func _test_converter_levels() -> void:
	var cfg := _econ()
	var slots := [10, 14, 18, 22]
	var times := [6.0, 4.0, 2.0, 1.0]
	for lvl in range(1, 5):
		var conv := MatterConverter.new(1)
		var stock := _stock(1000, 300, 1000)
		for i in slots[lvl - 1]:
			_check(conv.enqueue(cfg, stock, "biomass", lvl) == "", "conversor N%d: lote %d deve caber" % [lvl, i + 1])
		_check(conv.enqueue(cfg, stock, "biomass", lvl) == "queue_full", "conversor N%d: lote a mais deve ser recusado" % lvl)
		conv.advance(times[lvl - 1] - 0.01, stock, cfg, true, lvl)
		_check(stock["energy"] == 300, "conversor N%d: antes do tempo não há energia" % lvl)
		conv.advance(0.01, stock, cfg, true, lvl)
		_check(stock["energy"] == 310, "conversor N%d: 10 de energia a cada %s s" % [lvl, times[lvl - 1]])


# --- Elevador: regras --------------------------------------------------------

func _test_elevator_rules() -> void:
	var cfg := _econ()
	var el := SpaceElevator.new(1)
	var stock := _stock()
	_check(el.check_enqueue(cfg, stock, "gás") == "invalid_resource", "recurso inválido deve ser recusado")
	_check(el.enqueue(cfg, stock, "ore") == "", "envio de minério deve ser aceito")
	_check(stock["ore"] == 290, "enfileirar debita o estoque imediatamente")
	for i in 9:
		_check(el.enqueue(cfg, stock, "energy") == "", "lote %d deve caber na fila 10 × 10" % (i + 2))
	_check(el.enqueue(cfg, stock, "biomass") == "queue_full", "11º lote deve ser recusado (capacidade 100)")

	var low := _stock(5, 5, 5)
	_check(SpaceElevator.new(2).check_enqueue(cfg, low, "biomass") == "insufficient_resources",
		"sem recursos suficientes deve ser recusado")

	var phase := SpaceElevator.new(3)
	phase.phase_committed["ore"] = 1000
	_check(phase.check_enqueue(cfg, _stock(), "ore") == "phase_limit", "limite de 1.000 por fase deve ser respeitado")
	phase.phase_committed["ore"] = 990
	_check(phase.check_enqueue(cfg, _stock(), "ore") == "", "dentro do limite da fase deve ser aceito")
	# Lote sempre de 10; o último é menor se faltar menos para o limite.
	phase.phase_committed["ore"] = 995
	var last := _stock()
	_check(phase.enqueue(cfg, last, "ore", 3) == "", "último lote deve ser reduzido para caber no limite")
	_check(phase.phase_committed["ore"] == 1000 and last["ore"] == 295, "o lote reduzido debita só 5")

	# Vagas e tempo por nível.
	var slots := [10, 14, 18, 22]
	var times := [6.0, 4.0, 2.0, 1.0]
	for lvl in range(1, 5):
		var e := SpaceElevator.new(9)
		var s := _stock(1000, 1000, 1000)
		for i in slots[lvl - 1]:
			_check(e.enqueue(cfg, s, "ore", lvl) == "", "N%d: lote %d deve caber" % [lvl, i + 1])
		_check(e.queued_units() == 10 * slots[lvl - 1], "N%d: capacidade deve ser %d" % [lvl, 10 * slots[lvl - 1]])
		_check(e.enqueue(cfg, s, "ore", lvl) == "queue_full", "N%d: lote a mais deve ser recusado" % lvl)
		e.advance(times[lvl - 1] - 0.01, cfg, true, lvl)
		_check(e.ship_stock["ore"] == 0, "N%d: antes do tempo não há entrega" % lvl)
		e.advance(0.01, cfg, true, lvl)
		_check(e.ship_stock["ore"] == 10, "N%d: um lote a cada %s s" % [lvl, times[lvl - 1]])

	# Evoluir com um lote em andamento corta o tempo restante para o do novo nível.
	var up := SpaceElevator.new(10)
	up.enqueue(cfg, _stock(), "ore")
	up.advance(1.0, cfg, true, 1)
	up.advance(5.0, cfg, true, 2)
	_check(up.ship_stock["ore"] == 10, "lote em andamento adota o tempo do novo nível")


func _test_elevator_processing() -> void:
	var cfg := _econ()
	var el := SpaceElevator.new(1)
	var stock := _stock()
	el.enqueue(cfg, stock, "biomass")
	el.enqueue(cfg, stock, "ore")

	el.advance(10.0, cfg, false)
	_check(el.ship_stock["biomass"] == 0, "elevador inativo não processa")

	el.advance(5.99, cfg, true)
	_check(el.ship_stock["biomass"] == 0, "antes do tempo do lote não há entrega")
	el.advance(0.01, cfg, true)
	_check(el.ship_stock["biomass"] == 10, "primeiro lote entregue à nave (FIFO)")
	_check(el.ship_stock["ore"] == 0, "o segundo lote ainda não foi entregue")
	el.advance(10.0, cfg, true)
	_check(el.ship_stock["ore"] == 10 and el.queue.is_empty(), "segundo lote entregue; fila vazia")


# --- Integração: auxiliares no terreno livre, operações pelo id --------------------

func _test_integration_services() -> void:
	var m := _manager()
	_check(m.place(0, "matter_converter") == "type_not_allowed", "conversor não pode ir a ponto de extração")
	_check(m.place_on_terrain(CONV_CELL, "matter_converter") == "", "conversor deve ser construído no terreno livre")
	var conv_id := m.installation_at_cell(CONV_CELL).id
	_check(m.converter_enqueue_by_id(conv_id, "biomass") == "not_active", "conversor implantando não aceita lote")
	m.advance(10.0)
	var before: int = m.stock["biomass"]
	_check(m.converter_enqueue_by_id(conv_id, "biomass") == "", "conversor ativo aceita lote")
	_check(m.stock["biomass"] == before - 10, "enfileirar debita 10 imediatamente")
	_check(m.demolish_by_id(conv_id) == "has_pending_items", "conversor com fila não pode ser desmontado")
	_check(m.converter_enqueue_by_id(999, "biomass") == "no_installation", "id inexistente deve ser recusado")

	# Entre t=10 e t=16 não há ciclo econômico (ciclos em t=10 e t=20): a variação é só a do lote.
	var energy_before: int = m.stock["energy"]
	m.advance(6.0)
	_check(m.stock["energy"] == energy_before + 10, "lote concluído gera 10 energia no estoque central")
	_check(m.demolish_by_id(conv_id) == "", "conversor vazio pode ser desmontado")
	_check(m.converter_enqueue(1, "biomass") == "no_installation", "ponto vazio deve ser recusado")

	var e := _manager()
	_check(e.place_on_terrain(ELEV_CELL, "space_elevator") == "", "elevador deve ser construído no terreno livre")
	var elev_id := e.installation_at_cell(ELEV_CELL).id
	_check(e.elevator_send_by_id(elev_id, "energy") == "not_active", "elevador implantando não envia")
	e.advance(10.0)
	var energy_ready: int = e.stock["energy"]
	_check(e.elevator_send_by_id(elev_id, "energy") == "", "elevador ativo aceita envio")
	_check(e.stock["energy"] == energy_ready - 10, "envio debita ao enfileirar")
	_check(e.demolish_by_id(elev_id) == "has_pending_items", "elevador com fila não pode ser desmontado")
	e.advance(10.0)
	var svc := e.elevator_service()
	_check(svc != null and svc.ship_stock["energy"] == 10, "energia entregue à nave")
	_check(e.stock["energy"] <= energy_ready - 10, "entrega à nave não credita o estoque central de novo")
	_check(e.elevator_send(0, "ore") == "no_installation", "ponto vazio deve ser recusado para envio")
	_check(e.place_on_terrain(Vector2i(20, 20), "space_elevator") == "elevator_limit", "segundo elevador deve ser recusado")

	# Desmontar o elevador não apaga o total enviado nem o limite da fase.
	_check(e.demolish_by_id(elev_id) == "", "elevador com fila vazia pode ser desmontado")
	e.advance(10.0)
	_check(e.elevator_service() == null and e.ship_stock["energy"] == 10, "total enviado sobrevive à desmontagem")
	_check(e.place_on_terrain(ELEV_CELL, "space_elevator") == "", "elevador pode ser reconstruído")
	_check(e.elevator_service().ship_stock["energy"] == 10 and e.elevator_service().phase_committed["energy"] == 10,
		"elevador reconstruído continua do total e do limite da fase")

	# Conversor sem energia com fila: não trava. Religa pelo comando e a fila continua.
	var c := _manager()
	c.place_on_terrain(CONV_CELL, "matter_converter")
	c.advance(10.0)
	var cid := c.installation_at_cell(CONV_CELL).id
	c.converter_enqueue_by_id(cid, "ore")
	c.stock["energy"] = 0
	c.advance(2.0)
	_check(c.set_power(cid, false) == "", "o jogador pode desligar")
	c.advance(20.0)
	_check(c.has_pending_items(c.installation_by_id(cid)), "fila parada enquanto desligado")
	_check(c.set_power(cid, true) == "insufficient_energy", "sem energia não liga")
	c.stock["energy"] = 1
	_check(c.set_power(cid, true) == "", "com energia para o ciclo, liga")
	_check(c.set_power(cid, true) == "invalid_power_state", "ligar o que já está ligado é recusado")
	c.advance(4.0)
	_check(c.stock["energy"] == 11 and not c.has_pending_items(c.installation_by_id(cid)),
		"o lote continua dos 2 s já processados e gera 10 de energia")

	var g := _manager()
	_check(g.place(3, "generator") == "", "gerador deve continuar aceito no ponto de biomassa")
	_check(g.place_on_terrain(Vector2i(16, 20), "generator") == "not_terrain_type", "gerador não vai ao terreno livre")
	_check(g.converter_enqueue(3, "biomass") == "not_converter", "ponto com gerador não aceita lote de conversor")
