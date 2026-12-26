## Conversor de matéria (GDD seção 7): converte biomassa ou minério em energia, em lotes.
## Regras aprovadas: 10 entram, 10 de energia saem; vagas e tempo por lote dependem do nível; filas independentes.
## Decisão do usuário: o débito ocorre AO ENFILEIRAR o lote, no estoque central.
## Não há cancelamento com devolução: a política ainda não foi definida no GDD.
## Lógica pura (sem nós). Só processa quando a instalação está ativa.
class_name MatterConverter
extends RefCounted

const EPS := 0.000001

var installation_id: int
## Itens em ordem: {resource: String, started: bool, timer: float}. O primeiro é o lote em processamento.
var queue: Array[Dictionary] = []


func _init(inst_id: int = 0) -> void:
	installation_id = inst_id


## Código de erro para enfileirar um lote ("" = aceito). Não altera estado.
func check_enqueue(config: EconomyConfig, stock: Dictionary, resource: String, level := 1) -> String:
	if resource != "biomass" and resource != "ore":
		return "invalid_resource"
	if queue.size() >= config.converter_slots_for(level):
		return "queue_full"
	if stock[resource] < config.converter_batch_units:
		return "insufficient_resources"
	return ""


## Enfileira um lote e debita o estoque imediatamente. Retorna código de erro ("" = sucesso).
func enqueue(config: EconomyConfig, stock: Dictionary, resource: String, level := 1) -> String:
	var err := check_enqueue(config, stock, resource, level)
	if err != "":
		return err
	stock[resource] -= config.converter_batch_units
	queue.append({"resource": resource, "started": false, "timer": 0.0})
	return ""


func queued_units(config: EconomyConfig) -> int:
	return queue.size() * config.converter_batch_units


## Avança o processamento pelo tempo decorrido. Não avança se não estiver operacional.
## A entrada já foi debitada no enfileiramento; a energia é creditada ao concluir cada lote.
func advance(delta: float, stock: Dictionary, config: EconomyConfig, operational: bool, level := 1) -> void:
	if not operational:
		return
	var remaining := delta
	while not queue.is_empty():
		var item: Dictionary = queue[0]
		if not item.started:
			item.started = true
			item.timer = config.converter_seconds_for(level)
		# Evoluiu com um lote em andamento: ele nunca demora mais que o tempo do novo nível.
		item.timer = minf(item.timer, config.converter_seconds_for(level))
		if item.timer > remaining + EPS:
			item.timer -= remaining
			break
		remaining -= item.timer
		queue.pop_front()
		stock["energy"] += config.converter_batch_units
