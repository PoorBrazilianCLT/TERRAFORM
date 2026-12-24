## Configuração do combate: torres e aumento de alcance por nível.
class_name CombatConfig
extends Resource

@export var towers: Array[TowerData] = []
## Multiplicador do alcance-base, N1 a N4 (GDD: +10% por nível sobre a base).
@export var range_multiplier_by_level: PackedFloat32Array = [1.0, 1.1, 1.2, 1.3]


## Lista de erros. Vazia = configuração válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if towers.is_empty():
		errors.append("Nenhuma torre configurada.")
	if range_multiplier_by_level.size() != TowerData.LEVEL_COUNT:
		errors.append("range_multiplier_by_level precisa de %d valores." % TowerData.LEVEL_COUNT)
	for value in range_multiplier_by_level:
		if value <= 0.0:
			errors.append("Multiplicador de alcance deve ser positivo.")
	var seen := {}
	for data in towers:
		if data == null:
			errors.append("Torre nula na configuração.")
			continue
		errors.append_array(data.validate())
		if seen.has(data.type_id):
			errors.append("Torre repetida: %s." % data.type_id)
		seen[data.type_id] = true
	return errors


## Dados da torre, ou null se o tipo não for uma torre.
func find(type_id: String) -> TowerData:
	for data in towers:
		if data != null and data.type_id == type_id:
			return data
	return null


## Alcance em blocos no nível dado. 0 se o tipo não for uma torre.
func range_for(type_id: String, level: int) -> float:
	var data := find(type_id)
	if data == null:
		return 0.0
	return data.base_range * range_multiplier_by_level[clampi(level, 1, TowerData.LEVEL_COUNT) - 1]
