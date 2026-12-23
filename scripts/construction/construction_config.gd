## Parâmetros de construção e desmontagem. Tempos, devolução e custo N1 vêm do GDD (seções 5 e 6).
## Âncora do footprint é PROVISIONAL (ver relatório da etapa 3).
class_name ConstructionConfig
extends Resource

## Nomes de apresentação (texto de interface, não são regras).
const TYPE_LABELS := {
	"ore_extractor": "Extrator de minério",
	"biomass_producer": "Produtor de biomassa",
	"generator": "Gerador de energia",
	"research_center": "Centro de Pesquisa e Desenvolvimento",
	"matter_converter": "Conversor de matéria",
	"space_elevator": "Elevador espacial",
	"recovery_station": "Estação de Recuperação",
	"machine_gun": "Metralhadora",
	"laser": "Laser",
	"flamethrower": "Lança-chamas",
	"missile_launcher": "Lançador de mísseis",
}
const RESOURCE_LABELS := {
	"biomass": "biomassa",
	"energy": "energia",
	"ore": "minério",
}

## Construção: 10 s (GDD seção 5).
@export var build_time: float = 10.0
## Desmontagem: 10 s (GDD seção 5).
@export var demolish_time: float = 10.0
## Devolução na desmontagem: 50% do custo original (GDD seção 5).
@export var refund_ratio: float = 0.5

## Footprint de referência 4×4 (GDD seção 4). PROVISIONAL: âncora no canto superior esquerdo.
@export var footprint_size: Vector2i = Vector2i(4, 4)
## Tolerância do toque perto de uma linha divisória de módulo, em células. PROVISIONAL: toque nessa faixa é recusado.
@export var divider_tolerance: float = 0.2

## Custo de instalação: custo N1 do GDD (50 energia, 50 minério), aplicado a todas as instalações.
@export var cost_biomass: int = 0
@export var cost_energy: int = 50
@export var cost_ore: int = 50

## Tipos permitidos por ponto de extração (GDD seções 5 e 6: produção só nos pontos).
@export var ore_point_types: PackedStringArray = PackedStringArray(["ore_extractor"])
@export var biomass_point_types: PackedStringArray = PackedStringArray(["biomass_producer", "generator"])
## Tipos permitidos no terreno livre (GDD seção 3: construções comuns; seção 7: torres e auxiliares).
@export var terrain_types: PackedStringArray = PackedStringArray([
	"machine_gun", "laser", "flamethrower", "missile_launcher",
	"research_center", "matter_converter", "space_elevator", "recovery_station",
])
## Máximo de Estações de Recuperação. PROVISIONAL: GDD diz "máximo duas por fase"; sem fases, usa-se total.
@export var recovery_station_limit: int = 2


## Retorna erros de configuração. Lista vazia = válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if build_time <= 0.0:
		errors.append("build_time deve ser > 0.")
	if demolish_time <= 0.0:
		errors.append("demolish_time deve ser > 0.")
	if refund_ratio < 0.0 or refund_ratio > 1.0:
		errors.append("refund_ratio deve estar entre 0 e 1; recebido %f." % refund_ratio)
	if footprint_size.x <= 0 or footprint_size.y <= 0:
		errors.append("footprint_size deve ser positivo; recebido %s." % footprint_size)
	elif footprint_size.x != footprint_size.y:
		errors.append("footprint_size deve ser quadrado (é o tamanho do módulo); recebido %s." % footprint_size)
	if divider_tolerance <= 0.0 or divider_tolerance >= footprint_size.x * 0.5:
		errors.append("divider_tolerance deve estar em (0, metade do módulo); recebido %f." % divider_tolerance)
	if cost_biomass < 0 or cost_energy < 0 or cost_ore < 0:
		errors.append("Custos não podem ser negativos.")
	if ore_point_types.is_empty():
		errors.append("ore_point_types não pode ser vazio.")
	if biomass_point_types.is_empty():
		errors.append("biomass_point_types não pode ser vazio.")
	if terrain_types.is_empty():
		errors.append("terrain_types não pode ser vazio.")
	if recovery_station_limit < 1:
		errors.append("recovery_station_limit deve ser pelo menos 1.")
	return errors
