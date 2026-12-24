## Ondas, metas e tempos da fase (GDD seções 10 e 11). Balanceados no .tres.
class_name WaveConfig
extends Resource

const MEDALS: PackedStringArray = ["Bronze", "Prata", "Ouro"]

## Criaturas por onda.
@export var wave_sizes: PackedInt32Array = []
## Categorias de cada onda. A onda alterna entre elas, na ordem dada.
@export var wave_types: Array[PackedStringArray] = []
## Segundos de preparação antes da primeira onda.
@export var first_wave_delay: float = 120.0
## Segundos do início de uma onda ao início da seguinte.
@export var wave_interval: float = 90.0
## Segundos entre criaturas da mesma onda.
@export var spawn_interval: float = 2.0
## Segundos para enviar o que falta depois da última criatura.
@export var final_window: float = 60.0
## Multiplicador da velocidade acelerada.
@export var fast_speed: float = 2.0
## Orbes roubados que escapam do mapa; ao atingir este total, a fase é perdida.
@export var orb_loss_limit: int = 10
## Orbes enviados de cada recurso para Bronze, Prata e Ouro.
@export var medal_thresholds: PackedInt32Array = [100, 200, 300]


## Lista de erros. Vazia = configuração válida.
func validate(creature_config: CreatureConfig) -> PackedStringArray:
	var errors := PackedStringArray()
	if wave_sizes.is_empty() or wave_sizes.size() != wave_types.size():
		errors.append("wave_sizes e wave_types precisam ter o mesmo número de ondas.")
	for size in wave_sizes:
		if size <= 0:
			errors.append("Toda onda precisa de ao menos uma criatura.")
	for types in wave_types:
		if types.is_empty():
			errors.append("Toda onda precisa de ao menos uma categoria.")
		for type_id in types:
			if creature_config == null or creature_config.find(type_id) == null:
				errors.append("Categoria desconhecida: %s." % type_id)
	if spawn_interval <= 0.0 or wave_interval <= 0.0:
		errors.append("Intervalos devem ser positivos.")
	if first_wave_delay < 0.0 or final_window < 0.0:
		errors.append("Tempos de preparação e final não podem ser negativos.")
	if fast_speed <= 1.0:
		errors.append("fast_speed deve ser maior que 1.")
	if orb_loss_limit <= 0:
		errors.append("orb_loss_limit deve ser positivo.")
	if medal_thresholds.size() != MEDALS.size():
		errors.append("São necessárias três metas.")
	else:
		if medal_thresholds[0] <= 0 or medal_thresholds[1] <= medal_thresholds[0] or medal_thresholds[2] <= medal_thresholds[1]:
			errors.append("As metas devem ser positivas e crescentes.")
	return errors


## Categorias da onda, uma por criatura, na ordem de entrada. wave começa em 0.
func composition(wave: int) -> PackedStringArray:
	var result := PackedStringArray()
	var types := wave_types[wave]
	for i in wave_sizes[wave]:
		result.append(types[i % types.size()])
	return result


## 0 = nenhuma medalha; 1 = Bronze; 2 = Prata; 3 = Ouro. Vale o menor dos três recursos.
func medal_for(sent: Dictionary) -> int:
	var lowest: int = sent.values().min()
	var medal := 0
	for i in medal_thresholds.size():
		if lowest >= medal_thresholds[i]:
			medal = i + 1
	return medal
