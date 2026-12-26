## Elevador espacial (GDD seção 7): envia biomassa, energia e minério para a nave-mãe, em lotes.
## Regras aprovadas: um único elevador; envio manual por fila em lotes; fila de 10 lotes; o nível aumenta as vagas e reduz o tempo (lote sempre de 10);
## limite de 1.000 por recurso e fase; recursos enviados em missão fracassada são perdidos (fase futura).
## Decisão do usuário: o débito ocorre ao ENFILEIRAR; fila única FIFO para os três recursos.
## Lógica pura (sem nós). Só processa quando a instalação está ativa.
class_name SpaceElevator
extends RefCounted

const EPS := 0.000001

var installation_id: int
## Fila única FIFO: {resource: String, units: int, started: bool, timer: float}.
var queue: Array[Dictionary] = []
## Recursos já entregues à nave nesta fase: {biomass, energy, ore} -> int.
## Pertence à fase, não ao prédio: o gerenciador fornece os dicionários e eles sobrevivem à desmontagem.
var ship_stock: Dictionary
## Recursos já enviados ou em fila nesta fase, por recurso (para o limite da fase).
var phase_committed: Dictionary


static func empty_totals() -> Dictionary:
	return {"biomass": 0, "energy": 0, "ore": 0}


func _init(inst_id: int = 0, ship := empty_totals(), committed := empty_totals()) -> void:
	installation_id = inst_id
	ship_stock = ship
	phase_committed = committed


func queued_units() -> int:
	var total := 0
	for item in queue:
		total += item.units
	return total


## Unidades do próximo lote: 10, reduzido se faltar menos que isso para o limite da fase.
func batch_units(config: EconomyConfig, resource: String) -> int:
	return mini(config.elevator_batch_units, config.elevator_phase_limit - phase_committed[resource])


## Retorna código de erro para enfileirar um lote ("" = aceito). Não altera estado.
func check_enqueue(config: EconomyConfig, stock: Dictionary, resource: String, level := 1) -> String:
	if not EconomyConfig.RESOURCES.has(resource):
		return "invalid_resource"
	var units := batch_units(config, resource)
	if units <= 0:
		return "phase_limit"
	if queued_units() + units > config.elevator_capacity_for(level):
		return "queue_full"
	if stock[resource] < units:
		return "insufficient_resources"
	return ""


## Enfileira um lote e debita o estoque no momento do enfileiramento.
func enqueue(config: EconomyConfig, stock: Dictionary, resource: String, level := 1) -> String:
	var err := check_enqueue(config, stock, resource, level)
	if err != "":
		return err
	var units := batch_units(config, resource)
	stock[resource] -= units
	phase_committed[resource] += units
	queue.append({"resource": resource, "units": units, "started": false, "timer": 0.0})
	return ""


## Avança o processamento da fila. A entrega à nave ocorre ao concluir o lote.
func advance(delta: float, config: EconomyConfig, operational: bool, level := 1) -> void:
	if not operational:
		return
	var remaining := delta
	while not queue.is_empty():
		var item: Dictionary = queue[0]
		if not item.started:
			item.started = true
			item.timer = config.elevator_seconds_for(level)
		# Evoluiu com um lote em andamento: ele nunca demora mais que o tempo do novo nível.
		item.timer = minf(item.timer, config.elevator_seconds_for(level))
		if item.timer > remaining + EPS:
			item.timer -= remaining
			break
		remaining -= item.timer
		queue.pop_front()
		ship_stock[item.resource] += item.units
