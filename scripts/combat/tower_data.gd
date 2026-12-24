## Dados de combate de um tipo de torre (GDD seção 9). Balanceados aqui, no .tres.
class_name TowerData
extends Resource

## "single": um alvo por vez; "area": todas no alcance; "missile": projétil teleguiado, dano no impacto.
const KINDS: PackedStringArray = ["single", "area", "missile"]
const LEVEL_COUNT := 4
## Menor intervalo aceito: precisa ser maior que o passo da simulação (CreatureManager.MAX_STEP).
const MIN_INTERVAL := 0.1

## Igual ao type_id da construção.
@export var type_id: String = ""
@export var kind: String = "single"
## Segundos entre disparos.
@export var interval: float = 0.5
## Dano por disparo, N1 a N4.
@export var damage_by_level: PackedInt32Array = [1, 1, 1, 1]
## Alcance no N1, em blocos, medido do centro da torre.
@export var base_range: float = 1.0
## Só para mísseis: velocidade em blocos por segundo.
@export var missile_speed: float = 0.0


func damage_for(level: int) -> int:
	return damage_by_level[clampi(level, 1, LEVEL_COUNT) - 1]


## Lista de erros. Vazia = dados válidos.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if type_id == "":
		errors.append("type_id vazio.")
	if not KINDS.has(kind):
		errors.append("%s: tipo de ataque inválido '%s'." % [type_id, kind])
	if interval < MIN_INTERVAL:
		errors.append("%s: interval deve ser ao menos %.1f s; recebido %f." % [type_id, MIN_INTERVAL, interval])
	if damage_by_level.size() != LEVEL_COUNT:
		errors.append("%s: damage_by_level precisa de %d valores." % [type_id, LEVEL_COUNT])
	for value in damage_by_level:
		if value <= 0:
			errors.append("%s: dano deve ser positivo; recebido %d." % [type_id, value])
	if base_range <= 0.0:
		errors.append("%s: base_range deve ser positivo." % type_id)
	if kind == "missile" and missile_speed <= 0.0:
		errors.append("%s: missile_speed deve ser positiva." % type_id)
	return errors
