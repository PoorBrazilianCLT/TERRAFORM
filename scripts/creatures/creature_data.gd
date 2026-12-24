## Dados de uma categoria de criatura (GDD seção 8). Vida e velocidade são balanceadas aqui, no .tres.
class_name CreatureData
extends Resource

const SIZES: PackedStringArray = ["small", "medium", "large"]

## Identificador da categoria, usado pelo código.
@export var type_id: String = ""
## Nome mostrado ao jogador.
@export var label: String = ""
## Porte: "small", "medium" ou "large".
@export var size_class: String = "small"
@export var max_hp: int = 1
## Velocidade em blocos por segundo.
@export var speed: float = 1.0
## PROVISIONAL: cor e raio (em pixels, no zoom 1) do desenho sem assets.
@export var body_color: Color = Color.WHITE
@export var draw_radius: float = 10.0


## Lista de erros. Vazia = dados válidos.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if type_id == "":
		errors.append("type_id vazio.")
	if not SIZES.has(size_class):
		errors.append("%s: porte inválido '%s'." % [type_id, size_class])
	if max_hp <= 0:
		errors.append("%s: max_hp deve ser positivo; recebido %d." % [type_id, max_hp])
	if speed <= 0.0:
		errors.append("%s: speed deve ser positiva; recebido %f." % [type_id, speed])
	return errors
