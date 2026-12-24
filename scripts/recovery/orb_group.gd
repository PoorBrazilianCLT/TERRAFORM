## Orbes caídos que voltam juntos pelo caminho. Já saíram do estoque; só voltam a ele na entrega.
class_name OrbGroup
extends RefCounted

var resource: String
var amount: int
## Posição na rota, em blocos a partir da entrada. Diminui durante a volta.
var progress: float
var previous_progress: float


func _init(resource_id: String, count: int, at: float) -> void:
	resource = resource_id
	amount = count
	progress = at
	previous_progress = at
