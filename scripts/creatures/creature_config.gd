## Catálogo das categorias de criatura.
class_name CreatureConfig
extends Resource

@export var creatures: Array[CreatureData] = []


## Lista de erros. Vazia = configuração válida.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if creatures.is_empty():
		errors.append("Nenhuma categoria de criatura configurada.")
	var seen := {}
	for data in creatures:
		if data == null:
			errors.append("Categoria nula no catálogo.")
			continue
		errors.append_array(data.validate())
		if seen.has(data.type_id):
			errors.append("Categoria repetida: %s." % data.type_id)
		seen[data.type_id] = true
	return errors


func find(type_id: String) -> CreatureData:
	for data in creatures:
		if data != null and data.type_id == type_id:
			return data
	return null
