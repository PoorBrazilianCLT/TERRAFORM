## Estoque central e ciclo econômico de 10 s (GDD seção 6; TECHNICAL_DESIGN seção 7).
## Lógica pura (sem nós). O tempo é fornecido por advance(); pausa = não chamar advance().
##
## Ciclo determinístico (snapshot → decisão → commit):
##   1. Snapshot das instalações ATIVAS, em ordem de criação (independe da ordem dos nós).
##   2. Energia disponível = estoque de energia + energia gerada pelos geradores ativos.
##   3. Enquanto o consumo das instalações restantes superar a energia disponível, desliga uma
##      instalação na ordem do GDD: menor shutdown_rank primeiro; dentro do mesmo rank, a mais recente.
##      Geradores (rank 0) nunca são desligados.
##      (Ordem: auxiliares, extratores e produtores, torres.)
##   4. Commit: a produção das instalações que continuam ativas é creditada e o consumo é debitado.
##      O estoque de energia nunca fica negativo, pois a etapa 3 garante consumo ≤ disponível.
##   5. Religamento: sem desligamentos no ciclo, religa no máximo uma instalação, na ordem inversa, se a energia
##      cobrir energy_reserve_cycles ciclos com ela ligada. As desligadas pelo jogador ficam de fora.
class_name EconomyManager
extends RefCounted

## Tolerância para ponto flutuante ao disparar ciclos.
const EPS := 0.000001

## Emitido ao final de cada ciclo. report: {produced: {res: int}, consumed_energy: int, shutdowns: int}.
signal cycle_completed(report: Dictionary)
## Emitido quando uma instalação é desligada por falta de energia.
signal installation_shut_down(inst: Installation)
## Emitido quando uma instalação religa sozinha.
signal installation_restarted(inst: Installation)

var config: EconomyConfig
## Estoque central: {biomass, energy, ore} -> int.
var stock: Dictionary = {}
## Número de ciclos concluídos desde o início.
var cycles_run: int = 0

var _elapsed := 0.0


## Cria a economia. Retorna null se a configuração for inválida.
static func create(cfg: EconomyConfig) -> EconomyManager:
	if cfg == null:
		push_error("EconomyManager: configuração nula.")
		return null
	var errors := cfg.validate()
	if not errors.is_empty():
		push_error("EconomyManager: configuração inválida: %s" % "; ".join(errors))
		return null
	var economy := EconomyManager.new()
	economy.config = cfg
	economy.stock = {
		"biomass": cfg.initial_biomass,
		"energy": cfg.initial_energy,
		"ore": cfg.initial_ore,
	}
	return economy


## Avança o relógio econômico. Cada 10 s de jogo executa um ciclo, mesmo que o delta seja grande.
func advance(delta: float, installations: Array) -> void:
	if delta < 0.0:
		push_error("EconomyManager.advance: delta negativo ignorado (%f)." % delta)
		return
	_elapsed += delta
	while _elapsed >= config.cycle_seconds - EPS:
		_elapsed -= config.cycle_seconds
		run_cycle(installations)


## Executa um ciclo. Público para permitir teste direto.
func run_cycle(installations: Array) -> void:
	var active: Array[Installation] = []
	for inst in installations:
		if inst.state == Installation.State.ACTIVE:
			active.append(inst)
	active.sort_custom(func(a, b): return a.order < b.order)

	var shut := {}  # id -> true, instalações desligadas neste ciclo
	while _consumption(active, shut) > _available_energy(active, shut):
		var victim := _pick_shutdown_victim(active, shut)
		if victim == null:
			# Inalcançável: geradores produzem mais do que consomem. Não debitar para não ficar negativo.
			push_error("EconomyManager: energia insuficiente sem instalação desligável.")
			return
		shut[victim.id] = true

	var produced := {"biomass": 0, "energy": 0, "ore": 0}
	var consumed := 0
	for inst in active:
		if shut.has(inst.id):
			continue
		var building := _building(inst)
		if building == null:
			continue
		var out := _output(inst)
		if building.output_resource != "":
			produced[building.output_resource] += out
		consumed += _consumption_of(inst)

	for resource in EconomyConfig.RESOURCES:
		stock[resource] += produced[resource]
	stock["energy"] -= consumed

	var shutdowns := 0
	for inst in active:
		if shut.has(inst.id):
			inst.state = Installation.State.INACTIVE
			inst.manual_off = false
			shutdowns += 1
			installation_shut_down.emit(inst)

	if shutdowns == 0:
		var candidate := _pick_restart_candidate(installations)
		if candidate != null and can_sustain(installations, candidate, config.energy_reserve_cycles):
			candidate.state = Installation.State.ACTIVE
			installation_restarted.emit(candidate)

	cycles_run += 1
	cycle_completed.emit({"produced": produced, "consumed_energy": consumed, "shutdowns": shutdowns})


## Saldo de energia por ciclo com as instalações ativas agora (geração − consumo).
func energy_balance(installations: Array) -> int:
	var total := 0
	for inst in installations:
		if inst.state == Installation.State.ACTIVE:
			total += _net_energy(inst)
	return total


## Verdadeiro se o estoque acaba em menos de energy_reserve_cycles ciclos no saldo atual.
func is_energy_low(installations: Array) -> bool:
	return stock["energy"] + energy_balance(installations) * config.energy_reserve_cycles < 0


## Verdadeiro se a energia cobre `cycles` ciclos com a instalação `extra` também ligada.
func can_sustain(installations: Array, extra: Installation, cycles: int) -> bool:
	return stock["energy"] + (energy_balance(installations) + _net_energy(extra)) * cycles >= 0


func _net_energy(inst: Installation) -> int:
	var building := _building(inst)
	if building == null:
		return 0
	return (_output(inst) if building.output_resource == "energy" else 0) - _consumption_of(inst)


## Próxima a religar, na ordem inversa do desligamento: maior rank; empate pela mais antiga. null se nenhuma.
func _pick_restart_candidate(installations: Array) -> Installation:
	var best: Installation = null
	for inst in installations:
		if inst.state != Installation.State.INACTIVE or inst.manual_off:
			continue
		if best == null or _rank(inst) > _rank(best) or (_rank(inst) == _rank(best) and inst.order < best.order):
			best = inst
	return best


## Energia disponível no ciclo: estoque + geração das instalações que continuam ativas.
func _available_energy(active: Array[Installation], shut: Dictionary) -> int:
	var total: int = stock["energy"]
	for inst in active:
		if shut.has(inst.id):
			continue
		var building := _building(inst)
		if building != null and building.output_resource == "energy":
			total += _output(inst)
	return total


## Consumo das instalações que continuam ativas.
func _consumption(active: Array[Installation], shut: Dictionary) -> int:
	var total := 0
	for inst in active:
		if not shut.has(inst.id):
			total += _consumption_of(inst)
	return total


## Próxima instalação a desligar: menor rank > 0; empate desempatado pela mais recente. null se nenhuma.
func _pick_shutdown_victim(active: Array[Installation], shut: Dictionary) -> Installation:
	var best: Installation = null
	for inst in active:
		if shut.has(inst.id):
			continue
		var rank := _rank(inst)
		if rank <= 0:
			continue
		if best == null or rank < _rank(best) or (rank == _rank(best) and inst.order > best.order):
			best = inst
	return best


func _building(inst: Installation) -> BuildingData:
	var building := config.building_for(inst.type_id)
	if building == null:
		push_error("EconomyManager: tipo sem dados de economia: %s." % inst.type_id)
	return building


func _rank(inst: Installation) -> int:
	var building := _building(inst)
	return building.shutdown_rank if building != null else 0


func _output(inst: Installation) -> int:
	return config.production_by_level[_level_index(inst)]


func _consumption_of(inst: Installation) -> int:
	return config.consumption_by_level[_level_index(inst)]


func _level_index(inst: Installation) -> int:
	return clampi(inst.level, 1, EconomyConfig.LEVEL_COUNT) - 1
