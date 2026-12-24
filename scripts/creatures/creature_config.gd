## Catálogo das categorias de criatura e parâmetros provisórios de teste.
class_name CreatureConfig
extends Resource

@export var creatures: Array[CreatureData] = []

## PROVISIONAL: botões de teste da etapa 6. Saem quando existirem ondas e torres.
@export var test_spawn_interval: float = 2.0
@export var test_damage: int = 100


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
	if test_spawn_interval <= 0.0:
		errors.append("test_spawn_interval deve ser positivo.")
	return errors


func find(type_id: String) -> CreatureData:
	for data in creatures:
		if data != null and data.type_id == type_id:
			return data
	return null
