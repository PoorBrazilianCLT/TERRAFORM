## Dados de uma categoria de criatura (GDD seção 8). Vida e velocidade são balanceadas aqui, no .tres.
class_name CreatureData
extends Resource

## Recursos que podem ser roubados (GDD: minério, nunca).
const STEALABLE: PackedStringArray = ["biomass", "energy"]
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
## Recursos que a categoria rouba.
@export var steals: PackedStringArray = ["biomass"]
## Orbes levados em um roubo.
@export var steal_amount: int = 1
## Máximo de orbes carregados, contando os recolhidos do chão.
@export var carry_limit: int = 1
## Recolhe orbes caídos mesmo já carregando (Predadora).
@export var stacks_dropped_orbs: bool = false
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
	for resource in steals:
		if not STEALABLE.has(resource):
			errors.append("%s: recurso '%s' não pode ser roubado." % [type_id, resource])
	if steal_amount <= 0 or carry_limit < steal_amount:
		errors.append("%s: carga inválida (rouba %d, limite %d)." % [type_id, steal_amount, carry_limit])
	return errors
