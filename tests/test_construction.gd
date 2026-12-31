## Testes da etapa 3 (construção em pontos de extração). Executar com:
##   Godot_v4.8-stable_win64_console.exe --headless --path . -s res://tests/test_construction.gd
## Saída 0 = todos passaram; 1 = houve falhas.
extends SceneTree

const MAP_PATH := "res://data/map/planet_01_map.tres"
const CON_PATH := "res://data/construction/construction_config.tres"
const ECON_PATH := "res://data/economy/economy_config.tres"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_config()
	_test_placement_rules()
	_test_timers_and_states()
	_test_demolition_and_refund()
	_test_frame_independence()
	_test_cell_lookup()
	_test_signals_and_progress()
	_test_simultaneous_progress()
	_test_feedback_panel()
	_test_tower_aim()

	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## No disparo a arma fica a no máximo meio passo do alvo; um cano por rajada em cada nível.
func _test_tower_aim() -> void:
	var layer: Node = load("res://scripts/construction/construction_layer.gd").new()
	var inst := Installation.new()
	var center := ConstructionArt.center_of(inst.footprint)
	for i in 24:
		var angle := i * TAU / 24.0
		layer.snap_tower(inst, center + Vector2.from_angle(angle) * 6.0)
		var drawn: float = layer.tower_direction(inst.id) * TAU / ConstructionArt.TURRET_DIRECTIONS
		_check(absf(angle_difference(drawn, angle)) <= PI / ConstructionArt.TURRET_DIRECTIONS + 0.001, "arma alinhada ao alvo %d" % i)
	for level in range(1, 5):
		_check(ConstructionArt.muzzles("machine_gun", level).size() == [1, 2, 4, 2][level - 1], "canos do N%d" % level)
	layer.free()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FALHA: " + label)


func _map_config() -> MapConfig:
	return (load(MAP_PATH) as MapConfig).duplicate() as MapConfig


func _con_config() -> ConstructionConfig:
	return load(CON_PATH) as ConstructionConfig


func _manager_with(ore: Array[Vector2i], biomass: Array[Vector2i]) -> ConstructionManager:
	var map := _map_config()
	map.ore_points = ore
	map.biomass_points = biomass
	return ConstructionManager.create(map, _con_config(), _econ_config())


func _default_manager() -> ConstructionManager:
	return ConstructionManager.create(_map_config(), _con_config(), _econ_config())


func _econ_config() -> EconomyConfig:
	return load(ECON_PATH) as EconomyConfig


# --- Configuração -----------------------------------------------------------

func _test_config() -> void:
	_check(_con_config() != null, "construction_config.tres deve carregar")
	_check(_con_config().validate().is_empty(), "configuração aprovada deve ser válida: %s" % _con_config().validate())

	var bad_time := _con_config().duplicate() as ConstructionConfig
	bad_time.build_time = 0.0
	_check(not bad_time.validate().is_empty(), "build_time 0 deve ser inválido")

	var bad_ratio := _con_config().duplicate() as ConstructionConfig
	bad_ratio.refund_ratio = 1.5
	_check(not bad_ratio.validate().is_empty(), "refund_ratio acima de 1 deve ser inválido")

	var no_types := _con_config().duplicate() as ConstructionConfig
	no_types.biomass_point_types = PackedStringArray()
	_check(not no_types.validate().is_empty(), "lista vazia de tipos deve ser inválida")

	var map := _map_config()
	var out: Array[Vector2i] = [Vector2i(40, 0)]
	map.ore_points = out
	_check(not map.validate().is_empty(), "ponto de extração fora da grade deve ser inválido")

	_check(ConstructionManager.create(map, _con_config(), _econ_config()) == null,
		"gerenciador não deve ser criado com mapa inválido")
	_check(ConstructionManager.create(_map_config(), bad_time, _econ_config()) == null,
		"gerenciador não deve ser criado com configuração inválida")

	var m := _default_manager()
	_check(m != null, "gerenciador deve ser criado com a configuração aprovada")
	if m == null:
		return
	_check(m.stock["biomass"] == 50 and m.stock["energy"] == 300 and m.stock["ore"] == 300,
		"estoque inicial deve ser 50/300/300 (GDD seção 6)")


# --- Regras de colocação ----------------------------------------------------

func _test_placement_rules() -> void:
	var m := _default_manager()
	# Índices: 0 = minério (2,7); 1 = biomassa (2,16); 2 = biomassa (20,4).
	_check(m.points.size() == 6, "devem existir 6 pontos no mapa provisório")

	_check(m.place(0, "biomass_producer") == "type_not_allowed",
		"produtor de biomassa não pode ir em ponto de minério")
	_check(m.place(2, "ore_extractor") == "type_not_allowed",
		"extrator de minério não pode ir em ponto de biomassa")
	_check(m.place(2, "tipo_inexistente") == "type_not_allowed",
		"tipo desconhecido deve ser recusado")
	_check(m.place(99, "ore_extractor") == "unknown_point", "índice inexistente deve ser recusado")
	_check(m.place(-1, "ore_extractor") == "unknown_point", "índice negativo deve ser recusado")
	_check(m.stock["energy"] == 300, "tentativas recusadas não podem debitar estoque")

	_check(m.place(0, "ore_extractor") == "", "extrator de minério deve ser aceito no ponto de minério")
	_check(m.stock["energy"] == 250 and m.stock["ore"] == 250,
		"custo deve ser debitado (energia 50, minério 50): %s" % m.stock)
	_check(m.place(0, "ore_extractor") == "point_occupied", "segunda instalação no mesmo ponto deve ser recusada")

	_check(m.place(3, "generator") == "", "gerador deve ser aceito em ponto de biomassa")
	_check(m.installations.size() == 2, "devem existir 2 instalações")

	# Ponto fora da grade é rejeitado pela configuração do mapa (o gerenciador não é criado).
	_check(_manager_with([Vector2i(32, 32)], []) == null, "ponto fora da grade deve invalidar a configuração")

	# Área sobre o caminho: módulo (0,1) inteiramente no corredor.
	var path_map := _manager_with([Vector2i(0, 4)], [])
	_check(path_map.place(0, "ore_extractor") == "footprint_on_path",
		"área que invade o caminho deve ser recusada")

	# Sobreposição: dois pontos no mesmo módulo (0,8) — o segundo deve ser recusado por área ocupada.
	var overlap := _manager_with([Vector2i(0, 8)], [Vector2i(0, 8)])
	_check(overlap.place(0, "ore_extractor") == "", "primeira instalação deve ser aceita")
	_check(overlap.place(1, "biomass_producer") == "footprint_overlap",
		"área sobreposta a outra instalação deve ser recusada")

	# Recursos insuficientes: minério 49 < custo 50. Nada deve ser debitado.
	var poor := _default_manager()
	poor.stock["ore"] = 49
	_check(poor.place(0, "ore_extractor") == "insufficient_resources",
		"recursos insuficientes devem ser recusados")
	_check(poor.stock["ore"] == 49 and poor.stock["energy"] == 300,
		"falha por recursos não pode debitar parcialmente")
	_check(poor.installations.is_empty(), "falha não pode criar instalação")


# --- Temporizadores e estados -----------------------------------------------

func _test_timers_and_states() -> void:
	var m := _default_manager()
	m.place(0, "ore_extractor")
	var inst := m.get_installation_at_point(0)
	_check(inst != null and inst.state == Installation.State.IMPLANTING, "instalação nova deve estar implantando")
	_check(not m.is_operational(inst), "instalação implantando não deve ser operacional")

	m.advance(9.99)
	_check(inst.state == Installation.State.IMPLANTING, "antes de 10 s a instalação continua implantando")
	m.advance(0.01)
	_check(inst.state == Installation.State.ACTIVE, "após 10 s a instalação deve ficar ativa")
	_check(m.is_operational(inst), "instalação ativa deve ser operacional")

	_check(m.demolish(0) == "", "instalação ativa deve poder ser desmontada")
	_check(m.demolish(0) == "not_active", "desmontagem já iniciada não pode ser reiniciada")
	_check(m.place(3, "generator") == "", "ponto livre deve aceitar construção")
	_check(m.demolish(3) == "not_active", "instalação em implantação não pode ser desmontada")
	_check(m.demolish(2) == "no_installation", "desmontar ponto vazio deve ser recusado")


# --- Desmontagem e devolução -------------------------------------------------

func _test_demolition_and_refund() -> void:
	var m := _default_manager()
	m.place(0, "ore_extractor")
	m.advance(10.0)
	m.demolish(0)
	var inst := m.get_installation_at_point(0)
	_check(inst.state == Installation.State.DEMOLISHING, "desmontagem deve entrar no estado DEMOLISHING")

	# Estoque ao iniciar a desmontagem. Durante a desmontagem a instalação não produz nem consome,
	# então o estoque não pode mudar até a devolução (o primeiro ciclo já ocorreu com ela ativa).
	var energy_before: int = m.stock["energy"]
	var ore_before: int = m.stock["ore"]
	m.advance(9.99)
	_check(m.get_installation_at_point(0) != null, "ponto deve continuar ocupado durante a desmontagem")
	_check(m.stock["energy"] == energy_before, "durante a desmontagem o estoque não pode mudar")
	_check(m.stock["ore"] == ore_before, "durante a desmontagem não pode haver produção")

	m.advance(0.01)
	_check(m.get_installation_at_point(0) == null, "após 10 s a instalação deve ser removida")
	# Devolução de 50% do custo original (50 energia, 50 minério): +25 cada.
	_check(m.stock["energy"] == energy_before + 25 and m.stock["ore"] == ore_before + 25,
		"devolução deve ser 50%% do custo: %s" % m.stock)
	_check(m.validate_placement(0, "ore_extractor") == "",
		"ponto deve ficar livre após a desmontagem")


# --- Independência de FPS ----------------------------------------------------

func _test_frame_independence() -> void:
	var one_big := _default_manager()
	one_big.place(0, "ore_extractor")
	one_big.advance(10.0)

	var many_small := _default_manager()
	many_small.place(0, "ore_extractor")
	for i in 1000:
		many_small.advance(0.01)

	_check(one_big.get_installation_at_point(0).state == Installation.State.ACTIVE,
		"passo único de 10 s deve ativar a instalação")
	_check(many_small.get_installation_at_point(0).state == Installation.State.ACTIVE,
		"1000 passos de 0,01 s devem ativar a instalação no mesmo instante")

	# Pausa: nenhum tempo avança sem chamar advance().
	var paused := _default_manager()
	paused.place(0, "ore_extractor")
	paused.advance(0.0)
	_check(paused.get_installation_at_point(0).state == Installation.State.IMPLANTING,
		"tempo zero não deve concluir a construção")

	var negative := _default_manager()
	negative.place(0, "ore_extractor")
	negative.advance(-5.0)
	_check(is_equal_approx(negative.get_installation_at_point(0).timer, 10.0),
		"delta negativo deve ser ignorado")


# --- Busca por célula --------------------------------------------------------

## Eventos e progresso (etapa de feedback). Não podem alterar o tempo das operações.
func _test_signals_and_progress() -> void:
	var m := _default_manager()
	var log := {"started": 0, "finished": 0, "dem_started": 0, "dem_finished": 0, "refund": {}}
	m.construction_started.connect(func(_i): log.started += 1)
	m.construction_finished.connect(func(_i): log.finished += 1)
	m.demolition_started.connect(func(_i): log.dem_started += 1)
	m.demolition_finished.connect(func(_i, r):
		log.dem_finished += 1
		log.refund = r)

	m.place(0, "ore_extractor")
	_check(log.started == 1, "colocar deve emitir construction_started")
	_check(is_equal_approx(m.get_progress(m.get_installation_at_point(0)), 0.0),
		"progresso no início deve ser 0")
	m.advance(5.0)
	_check(is_equal_approx(m.get_progress(m.get_installation_at_point(0)), 0.5),
		"progresso aos 5 s deve ser 0,5")
	m.advance(4.99)
	_check(log.finished == 0, "construção não pode emitir conclusão antes de 10 s")
	m.advance(0.01)
	_check(log.finished == 1, "construção deve emitir conclusão aos 10 s")
	_check(is_equal_approx(m.get_progress(m.get_installation_at_point(0)), 1.0),
		"instalação ativa deve ter progresso 1")

	m.demolish(0)
	_check(log.dem_started == 1, "desmontar deve emitir demolition_started")
	m.advance(10.0)
	_check(log.dem_finished == 1, "desmontagem deve emitir conclusão aos 10 s")
	_check(log.refund.get("energy") == 25 and log.refund.get("ore") == 25 and log.refund.get("biomass") == 0,
		"sinal de devolução deve informar 25 energia, 25 minério, 0 biomassa: %s" % log.refund)

	# Pausa visual não deve interferir: progresso é apenas leitura.
	var p := _default_manager()
	p.place(0, "ore_extractor")
	var before := p.get_installation_at_point(0).timer
	p.get_progress(p.get_installation_at_point(0))
	_check(is_equal_approx(p.get_installation_at_point(0).timer, before),
		"get_progress não pode alterar o temporizador")


## Duas operações simultâneas: cada uma com seu próprio progresso e instante de conclusão.
func _test_simultaneous_progress() -> void:
	var m := _default_manager()
	m.place(0, "ore_extractor")
	m.advance(4.0)
	m.place(2, "biomass_producer")
	m.advance(3.0)
	var a := m.get_installation_at_point(0)
	var b := m.get_installation_at_point(2)
	_check(is_equal_approx(m.get_progress(a), 0.7), "operação A deve estar em 70%% (recebido %f)" % m.get_progress(a))
	_check(is_equal_approx(m.get_progress(b), 0.3), "operação B deve estar em 30%% (recebido %f)" % m.get_progress(b))

	m.advance(3.0)  # t = 10
	_check(a.state == Installation.State.ACTIVE, "A deve concluir aos 10 s do próprio início (t=10)")
	_check(b.state == Installation.State.IMPLANTING, "B não pode concluir em t=10 (tem 6 s de implantação)")
	_check(is_equal_approx(m.get_progress(b), 0.6), "B deve estar em 60%% em t=10 (recebido %f)" % m.get_progress(b))
	m.advance(3.99)  # t = 13.99
	_check(b.state == Installation.State.IMPLANTING, "B não pode concluir antes de 10 s do próprio início (t=13,99)")
	m.advance(0.01)  # t = 14
	_check(b.state == Installation.State.ACTIVE, "B deve concluir 10 s após o próprio início (t=14)")


## Painel de feedback: mensagens e barras, sem alterar a simulação.
func _test_feedback_panel() -> void:
	var m := _default_manager()
	var fb := ConstructionFeedback.new()
	root.add_child(fb)
	fb.bind(m)
	fb.bind(m)  # segunda ligação deve ser ignorada

	m.place(0, "ore_extractor")
	_check(fb.operation_count() == 1, "início deve criar uma barra de progresso")
	_check(fb.toast_count() == 1, "início deve criar um aviso")
	_check(fb.last_toast_text().begins_with("Construção iniciada: Extrator de minério"),
		"aviso de início deve citar o nome: '%s'" % fb.last_toast_text())

	m.advance(5.0)
	fb.refresh()
	var id := m.get_installation_at_point(0).id
	_check(is_equal_approx(fb.operation_bar_value(id), 50.0), "barra deve mostrar 50%% aos 5 s")

	# O painel não altera o estado da simulação.
	fb.tick(100.0)
	_check(m.get_installation_at_point(0).state == Installation.State.IMPLANTING,
		"expiração de avisos não pode concluir a construção")
	_check(fb.toast_count() == 0, "avisos devem expirar após o tempo configurado")

	m.advance(5.0)
	_check(fb.operation_count() == 0, "conclusão deve remover a barra")
	_check(fb.last_toast_text() == "Construção concluída: Extrator de minério.",
		"aviso de conclusão deve ser curto e claro: '%s'" % fb.last_toast_text())

	m.demolish(0)
	_check(fb.operation_count() == 1, "início de desmontagem deve criar uma barra")
	_check(fb.last_toast_text().begins_with("Desmontagem iniciada"), "aviso de desmontagem deve aparecer")
	m.advance(10.0)
	_check(fb.operation_count() == 0, "fim de desmontagem deve remover a barra")
	_check(fb.last_toast_text() == "Desmontagem concluída: Extrator de minério. Devolvidos: 25 energia, 25 minério.",
		"aviso de desmontagem deve informar a devolução: '%s'" % fb.last_toast_text())

	# Limite de avisos simultâneos.
	# Cada ciclo gera 2 avisos (início e fim de construção) e 2 de desmontagem.
	for i in 6:
		_check(m.place(2, "biomass_producer") == "", "ciclo %d: colocação deve funcionar" % i)
		m.advance(10.0)
		_check(m.demolish(2) == "", "ciclo %d: desmontagem deve funcionar" % i)
		m.advance(10.0)
	_check(fb.toast_count() == 4, "avisos simultâneos devem ser limitados a 4 (recebido %d)" % fb.toast_count())

	# Duas operações simultâneas no painel: barras independentes.
	var m2 := _default_manager()
	var fb2 := ConstructionFeedback.new()
	root.add_child(fb2)
	fb2.bind(m2)
	m2.place(0, "ore_extractor")
	m2.advance(4.0)
	m2.place(2, "biomass_producer")
	m2.advance(3.0)
	fb2.refresh()
	var id_a := m2.get_installation_at_point(0).id
	var id_b := m2.get_installation_at_point(2).id
	_check(fb2.operation_count() == 2, "duas operações devem ter duas barras")
	_check(is_equal_approx(fb2.operation_bar_value(id_a), 70.0), "barra A deve estar em 70%")
	_check(is_equal_approx(fb2.operation_bar_value(id_b), 30.0), "barra B deve estar em 30%")

	fb.queue_free()
	fb2.queue_free()


func _test_cell_lookup() -> void:
	var m := _default_manager()
	# Ponto 0 de minério em (4,0): área 4..7 × 0..3.
	_check(m.point_index_at_cell(Vector2i(5, 1)) == 0, "célula dentro da área do ponto 0 deve retornar 0")
	_check(m.point_index_at_cell(Vector2i(7, 3)) == 0, "canto da área do ponto 0 deve retornar 0")
	_check(m.point_index_at_cell(Vector2i(4, 4)) == -1, "célula fora de qualquer área deve retornar -1")
	_check(m.point_index_at_cell(Vector2i(0, 0)) == -1, "célula sem ponto deve retornar -1")
