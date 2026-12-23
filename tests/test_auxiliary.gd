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
	for i in 4:
		_check(conv.enqueue(cfg, stock, "ore") == "", "lote %d deve caber na fila de 50" % (i + 2))
	_check(conv.enqueue(cfg, stock, "ore") == "queue_full", "sexto lote deve ser recusado (fila máxima 50)")
	_check(conv.queued_units(cfg) == 50, "fila deve ter 50 unidades")
	_check(stock["ore"] == 260, "cada lote aceito debita 10 minério ao entrar na fila (4 lotes = 40)")


func _test_converter_processing() -> void:
	var cfg := _econ()
	var conv := MatterConverter.new(1)
	var stock := _stock()
	conv.enqueue(cfg, stock, "biomass")
	_check(stock["biomass"] == 40, "débito ocorre no enfileiramento, não no início")

	conv.advance(5.0, stock, cfg, false)
	_check(conv.queue.size() == 1 and not conv.queue[0].started, "inativo não inicia lote")
	_check(stock["biomass"] == 40, "inativo não altera o débito já feito")

	conv.advance(4.99, stock, cfg, true)
	_check(stock["energy"] == 300, "antes de 5 s não há energia")
	conv.advance(0.01, stock, cfg, true)
	_check(stock["energy"] == 305, "ao concluir, gera 5 energia (N1)")
	_check(conv.queue.is_empty(), "lote concluído sai da fila")

	# Sem recursos suficientes, o lote nem entra na fila (já era impossível enfileirar).
	var poor := _stock(5)
	var c2 := MatterConverter.new(2)
	_check(c2.enqueue(cfg, poor, "biomass") == "insufficient_resources", "sem 10 unidades o lote é recusado")
	_check(poor["biomass"] == 5 and c2.queue.is_empty(), "lote recusado não debita nem entra na fila")

	# Dois lotes seguidos: processados em sequência (5 s cada).
	var c3 := MatterConverter.new(3)
	var s3 := _stock()
	c3.enqueue(cfg, s3, "ore")
	c3.enqueue(cfg, s3, "ore")
	c3.advance(10.0, s3, cfg, true)
	_check(c3.queue.is_empty() and s3["energy"] == 310, "dois lotes em 10 s devem concluir ambos (energia 310)")


func _test_converter_levels() -> void:
	var cfg := _econ()
	var expected := [5, 7, 9, 10]
	for lvl in range(1, 5):
		var conv := MatterConverter.new(1)
		var stock := _stock()
		conv.enqueue(cfg, stock, "biomass")
		conv.advance(5.0, stock, cfg, true, lvl)
		_check(stock["energy"] == 300 + expected[lvl - 1], "conversor N%d deve gerar %d energia" % [lvl, expected[lvl - 1]])


# --- Elevador: regras --------------------------------------------------------

func _test_elevator_rules() -> void:
	var cfg := _econ()
	var el := SpaceElevator.new(1)
	var stock := _stock()
	_check(el.check_enqueue(cfg, stock, "gás") == "invalid_resource", "recurso inválido deve ser recusado")
	_check(el.enqueue(cfg, stock, "ore") == "", "envio de minério deve ser aceito")
	_check(stock["ore"] == 290, "enfileirar debita o estoque imediatamente")
	for i in 4:
		_check(el.enqueue(cfg, stock, "energy") == "", "lote %d deve caber na fila 5 × 10" % (i + 2))
	_check(el.enqueue(cfg, stock, "biomass") == "queue_full", "sexto lote deve ser recusado (capacidade 50)")

	var low := _stock(5, 5, 5)
	_check(SpaceElevator.new(2).check_enqueue(cfg, low, "biomass") == "insufficient_resources",
		"sem recursos suficientes deve ser recusado")

	var phase := SpaceElevator.new(3)
	phase.phase_committed["ore"] = 995
	_check(phase.check_enqueue(cfg, _stock(), "ore") == "phase_limit", "limite de 1.000 por fase deve ser respeitado")
	phase.phase_committed["ore"] = 990
	_check(phase.check_enqueue(cfg, _stock(), "ore") == "", "dentro do limite da fase deve ser aceito")


func _test_elevator_processing() -> void:
	var cfg := _econ()
	var el := SpaceElevator.new(1)
	var stock := _stock()
	el.enqueue(cfg, stock, "biomass")
	el.enqueue(cfg, stock, "ore")

	el.advance(5.0, cfg, false)
	_check(el.ship_stock["biomass"] == 0, "elevador inativo não processa")

	el.advance(4.99, cfg, true)
	_check(el.ship_stock["biomass"] == 0, "antes do tempo do lote não há entrega")
	el.advance(0.01, cfg, true)
	_check(el.ship_stock["biomass"] == 10, "primeiro lote entregue à nave (FIFO)")
	_check(el.ship_stock["ore"] == 0, "o segundo lote ainda não foi entregue")
	el.advance(5.0, cfg, true)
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

	# Entre t=10 e t=15 não há ciclo econômico (ciclos em t=10 e t=20): a variação é só a do lote.
	var energy_before: int = m.stock["energy"]
	m.advance(5.0)
	_check(m.stock["energy"] == energy_before + 5, "lote concluído gera 5 energia no estoque central")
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
	e.advance(5.0)
	var svc := e.elevator_service()
	_check(svc != null and svc.ship_stock["energy"] == 10, "energia entregue à nave")
	_check(e.stock["energy"] == energy_ready - 10, "entrega à nave não credita o estoque central de novo")
	_check(e.elevator_send(0, "ore") == "no_installation", "ponto vazio deve ser recusado para envio")
	_check(e.place_on_terrain(Vector2i(20, 20), "space_elevator") == "elevator_limit", "segundo elevador deve ser recusado")

	var g := _manager()
	_check(g.place(2, "generator") == "", "gerador deve continuar aceito no ponto de biomassa")
	_check(g.place_on_terrain(Vector2i(16, 20), "generator") == "not_terrain_type", "gerador não vai ao terreno livre")
	_check(g.converter_enqueue(2, "biomass") == "not_converter", "ponto com gerador não aceita lote de conversor")
