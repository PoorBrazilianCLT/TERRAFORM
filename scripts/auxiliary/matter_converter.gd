## Conversor de matéria (GDD seção 7): converte biomassa ou minério em energia, em lotes.
## Regras aprovadas: lotes de 10; 5 s por lote; fila máxima 50 unidades por conversor; filas independentes.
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
func check_enqueue(config: EconomyConfig, stock: Dictionary, resource: String) -> String:
	if resource != "biomass" and resource != "ore":
		return "invalid_resource"
	if queued_units(config) + config.converter_batch_units > config.converter_queue_limit:
		return "queue_full"
	if stock[resource] < config.converter_batch_units:
		return "insufficient_resources"
	return ""


## Enfileira um lote e debita o estoque imediatamente. Retorna código de erro ("" = sucesso).
func enqueue(config: EconomyConfig, stock: Dictionary, resource: String) -> String:
	var err := check_enqueue(config, stock, resource)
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
			item.timer = config.converter_batch_seconds
		if item.timer > remaining + EPS:
			item.timer -= remaining
			break
		remaining -= item.timer
		queue.pop_front()
		stock["energy"] += config.converter_output_by_level[clampi(level, 1, EconomyConfig.LEVEL_COUNT) - 1]
