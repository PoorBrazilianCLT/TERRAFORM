## Uma criatura em campo: vida e distância percorrida. Estado puro; o desenho é da CreatureLayer.
class_name Creature
extends RefCounted

enum State { WALKING, DEAD, EXITED }

var id: int
var data: CreatureData
var hp: int
## Distância percorrida na rota, em blocos.
var progress: float = 0.0
## Distância no início do último passo, para saber por onde passou.
var previous_progress: float = 0.0
## Orbes carregados. O recurso só vale se a quantidade for maior que zero.
var carried_resource: String = ""
var carried_amount: int = 0
## Cada criatura rouba do estoque uma única vez.
var has_stolen := false
var state := State.WALKING


func _init(creature_id: int, creature_data: CreatureData) -> void:
	id = creature_id
	data = creature_data
	hp = data.max_hp


func hp_ratio() -> float:
	return float(hp) / float(data.max_hp)
