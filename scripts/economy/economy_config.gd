## Parâmetros da economia (GDD seção 6). Tabelas por nível: índice 0 = N1, 1 = N2, 2 = N3, 3 = N4.
class_name EconomyConfig
extends Resource

const RESOURCES := ["biomass", "energy", "ore"]
const LEVEL_COUNT := 4

## Ciclo econômico: 10 s (GDD seção 6).
@export var cycle_seconds: float = 10.0

## Produção por ciclo de produtores, extratores e geradores (GDD: tabela genérica).
@export var production_by_level: PackedInt32Array = PackedInt32Array([10, 14, 18, 22])

## Consumo de energia por ciclo de toda instalação operacional (GDD).
@export var consumption_by_level: PackedInt32Array = PackedInt32Array([1, 2, 3, 1])

## Reserva de energia, em ciclos, para religar um prédio e para o aviso de falta (GDD seção 6). PROVISIONAL.
@export var energy_reserve_cycles: int = 3

## Estoque inicial (GDD seção 6, aprovado).
@export var initial_biomass: int = 50
@export var initial_energy: int = 300
@export var initial_ore: int = 300

## Tipos de edifício operacionais conhecidos pela economia.
@export var buildings: Array[BuildingData] = []

## Conversor de matéria (GDD seção 7). Lotes de 10; cada lote leva 5 s; fila máxima 50 unidades.
@export var converter_batch_units: int = 10
## Sempre 10 para 10; vagas e tempo por lote mudam com o nível (decisão do usuário).
@export var converter_queue_by_level: PackedInt32Array = PackedInt32Array([10, 14, 18, 22])
@export var converter_seconds_by_level: PackedFloat32Array = PackedFloat32Array([6.0, 4.0, 2.0, 1.0])

## Lote sempre de 10 orbes; vagas e tempo por lote mudam com o nível (decisão do usuário).
@export var elevator_batch_units: int = 10
@export var elevator_queue_by_level: PackedInt32Array = PackedInt32Array([10, 14, 18, 22])
@export var elevator_seconds_by_level: PackedFloat32Array = PackedFloat32Array([6.0, 4.0, 2.0, 1.0])
@export var elevator_phase_limit: int = 1000


## Retorna erros de configuração. Lista vazia = válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if cycle_seconds <= 0.0:
		errors.append("cycle_seconds deve ser > 0.")
	if production_by_level.size() != LEVEL_COUNT:
		errors.append("production_by_level deve ter %d valores." % LEVEL_COUNT)
	if consumption_by_level.size() != LEVEL_COUNT:
		errors.append("consumption_by_level deve ter %d valores." % LEVEL_COUNT)
	for v in production_by_level:
		if v < 0:
			errors.append("Produção não pode ser negativa.")
	for v in consumption_by_level:
		if v < 0:
			errors.append("Consumo não pode ser negativo.")
	if initial_biomass < 0 or initial_energy < 0 or initial_ore < 0:
		errors.append("Estoque inicial não pode ser negativo.")
	if converter_queue_by_level.size() != LEVEL_COUNT or converter_seconds_by_level.size() != LEVEL_COUNT:
		errors.append("Vagas e tempos do conversor devem ter %d valores." % LEVEL_COUNT)
	for v in converter_queue_by_level:
		if v <= 0:
			errors.append("Fila do conversor deve ser positiva.")
	for v in converter_seconds_by_level:
		if v <= 0.0:
			errors.append("Tempo do conversor deve ser positivo.")
	if converter_batch_units <= 0:
		errors.append("Lote do conversor deve ser positivo.")
	if elevator_queue_by_level.size() != LEVEL_COUNT or elevator_seconds_by_level.size() != LEVEL_COUNT:
		errors.append("Vagas e tempos do elevador devem ter %d valores." % LEVEL_COUNT)
	for v in elevator_queue_by_level:
		if v <= 0:
			errors.append("Fila do elevador deve ser positiva.")
	for v in elevator_seconds_by_level:
		if v <= 0.0:
			errors.append("Tempo do elevador deve ser positivo.")
	if elevator_batch_units <= 0 or elevator_phase_limit <= 0:
		errors.append("Parâmetros do elevador inválidos.")
	if energy_reserve_cycles < 1:
		errors.append("energy_reserve_cycles deve ser pelo menos 1.")
	var seen := {}
	for b in buildings:
		if b == null or b.type_id == "":
			errors.append("Há tipo de edifício sem type_id.")
			continue
		if seen.has(b.type_id):
			errors.append("type_id duplicado: %s." % b.type_id)
		seen[b.type_id] = true
		if b.output_resource != "" and not RESOURCES.has(b.output_resource):
			errors.append("Recurso de saída inválido em %s: %s." % [b.type_id, b.output_resource])
		if b.shutdown_rank < 0 or b.shutdown_rank > 3:
			errors.append("shutdown_rank fora de 0..3 em %s." % b.type_id)
	return errors


## Vagas (lotes) na fila do conversor no nível dado.
func converter_slots_for(level: int) -> int:
	return converter_queue_by_level[clampi(level, 1, LEVEL_COUNT) - 1]


## Segundos por lote do conversor no nível dado.
func converter_seconds_for(level: int) -> float:
	return converter_seconds_by_level[clampi(level, 1, LEVEL_COUNT) - 1]


## Vagas (lotes) na fila do elevador no nível dado.
func elevator_slots_for(level: int) -> int:
	return elevator_queue_by_level[clampi(level, 1, LEVEL_COUNT) - 1]


## Segundos por lote no nível dado.
func elevator_seconds_for(level: int) -> float:
	return elevator_seconds_by_level[clampi(level, 1, LEVEL_COUNT) - 1]


## Capacidade total da fila do elevador, em orbes.
func elevator_capacity_for(level: int) -> int:
	return elevator_batch_units * elevator_slots_for(level)


func building_for(type_id: String) -> BuildingData:
	for b in buildings:
		if b != null and b.type_id == type_id:
			return b
	return null
