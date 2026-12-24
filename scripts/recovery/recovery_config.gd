## Configuração do roubo e da recuperação de orbes (GDD seções 7 e 8).
class_name RecoveryConfig
extends Resource

const LEVEL_COUNT := 4

## Segundos após a conclusão da obra em que a instalação ainda não pode ser roubada.
@export var theft_grace_seconds: float = 3.0
## Velocidade-base da volta dos orbes, em blocos por segundo.
@export var return_speed: float = 0.5
## Bônus de cada Estação de Recuperação, em %, N1 a N4. Somam-se sobre a velocidade-base.
@export var station_bonus_percent_by_level: PackedInt32Array = [10, 25, 50, 75]


## Lista de erros. Vazia = configuração válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if theft_grace_seconds < 0.0:
		errors.append("theft_grace_seconds não pode ser negativo.")
	if return_speed <= 0.0:
		errors.append("return_speed deve ser positiva.")
	if station_bonus_percent_by_level.size() != LEVEL_COUNT:
		errors.append("station_bonus_percent_by_level precisa de %d valores." % LEVEL_COUNT)
	for value in station_bonus_percent_by_level:
		if value < 0:
			errors.append("Bônus de estação não pode ser negativo.")
	return errors


func bonus_for(level: int) -> int:
	return station_bonus_percent_by_level[clampi(level, 1, LEVEL_COUNT) - 1]
