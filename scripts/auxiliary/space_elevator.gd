## Elevador espacial (GDD seção 7): envia biomassa, energia e minério para a nave-mãe, em lotes.
## Regras aprovadas: um único elevador; envio manual por fila em lotes; fila 5 × 10 (capacidade 50, N1);
## limite de 1.000 por recurso e fase; recursos enviados em missão fracassada são perdidos (fase futura).
## Decisão do usuário: o débito ocorre ao ENFILEIRAR; fila única FIFO para os três recursos.
## PROVISIONAL: tempo de processamento de um lote (o GDD não define).
## Lógica pura (sem nós). Só processa quando a instalação está ativa.
class_name SpaceElevator
extends RefCounted

const EPS := 0.000001

var installation_id: int
## Fila única FIFO: {resource: String, units: int, started: bool, timer: float}.
var queue: Array[Dictionary] = []
## Recursos já entregues à nave nesta fase: {biomass, energy, ore} -> int.
var ship_stock: Dictionary = {"biomass": 0, "energy": 0, "ore": 0}
## Recursos já enviados ou em fila nesta fase, por recurso (para o limite da fase).
var phase_committed: Dictionary = {"biomass": 0, "energy": 0, "ore": 0}


func _init(inst_id: int = 0) -> void:
	installation_id = inst_id


func queued_units(config: EconomyConfig) -> int:
	var total := 0
	for item in queue:
		total += item.units
	return total


## Retorna código de erro para enfileirar um lote ("" = aceito). Não altera estado.
func check_enqueue(config: EconomyConfig, stock: Dictionary, resource: String) -> String:
	var units := config.elevator_batch_units
	if not EconomyConfig.RESOURCES.has(resource):
		return "invalid_resource"
	if queued_units(config) + units > config.elevator_queue_limit:
		return "queue_full"
	if phase_committed[resource] + units > config.elevator_phase_limit:
		return "phase_limit"
	if stock[resource] < units:
		return "insufficient_resources"
	return ""


## Enfileira um lote e debita o estoque no momento do enfileiramento.
func enqueue(config: EconomyConfig, stock: Dictionary, resource: String) -> String:
	var err := check_enqueue(config, stock, resource)
	if err != "":
		return err
	var units := config.elevator_batch_units
	stock[resource] -= units
	phase_committed[resource] += units
	queue.append({"resource": resource, "units": units, "started": false, "timer": 0.0})
	return ""


## Avança o processamento da fila. A entrega à nave ocorre ao concluir o lote.
func advance(delta: float, config: EconomyConfig, operational: bool) -> void:
	if not operational:
		return
	var remaining := delta
	while not queue.is_empty():
		var item: Dictionary = queue[0]
		if not item.started:
			item.started = true
			item.timer = config.elevator_batch_seconds
		if item.timer > remaining + EPS:
			item.timer -= remaining
			break
		remaining -= item.timer
		queue.pop_front()
		ship_stock[item.resource] += item.units
