## Dados de um tipo de edifício operacional para a economia. Os números de produção e consumo
## ficam em EconomyConfig (tabelas do GDD, compartilhadas); aqui só o que é específico do tipo.
class_name BuildingData
extends Resource

## Identificador usado pelas instalações (igual ao type_id da construção).
@export var type_id: String = ""

## Recurso que o edifício produz: "biomass", "energy", "ore" ou "" (não produz).
@export var output_resource: String = ""

## Ordem de desligamento por falta de energia (GDD seção 6):
## 1 = auxiliares, 2 = extratores e produtores de biomassa, 3 = torres (por último), 0 = nunca desliga (geradores).
@export var shutdown_rank: int = 0
