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

## Estoque inicial (GDD seção 6, aprovado).
@export var initial_biomass: int = 50
@export var initial_energy: int = 300
@export var initial_ore: int = 300

## Tipos de edifício operacionais conhecidos pela economia.
@export var buildings: Array[BuildingData] = []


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


func building_for(type_id: String) -> BuildingData:
	for b in buildings:
		if b != null and b.type_id == type_id:
			return b
	return null
