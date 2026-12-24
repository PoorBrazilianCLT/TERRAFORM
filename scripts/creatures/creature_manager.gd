## Criaturas em campo: entrada, movimento pela rota, dano, morte e saída. Lógica pura (sem nós).
## O roubo é do OrbRecoveryManager. As ondas (etapa 9) ainda não existem.
class_name CreatureManager
extends RefCounted

signal creature_spawned(creature: Creature)
signal creature_died(creature: Creature)
signal creature_exited(creature: Creature)
## Um passo de movimento terminou. O combate avança neste mesmo passo.
signal stepped(delta: float)

## Maior passo da simulação, em segundos. Quadros longos são divididos, para o combate não depender do FPS.
const MAX_STEP := 0.05

var config: CreatureConfig
var route: RoutePath
## Só criaturas vivas e dentro da rota, na ordem de entrada.
var creatures: Array[Creature] = []

var _next_id := 1


## Retorna null se a configuração do mapa ou das criaturas for inválida.
static func create(map_config: MapConfig, creature_config: CreatureConfig) -> CreatureManager:
	if creature_config == null:
		push_error("CreatureManager: configuração de criaturas ausente.")
		return null
	var errors := creature_config.validate()
	if not errors.is_empty():
		push_error("CreatureManager: configuração inválida: %s" % " ".join(errors))
		return null
	var layout := PathLayout.create(map_config)
	if layout == null:
		return null
	var manager := CreatureManager.new()
	manager.config = creature_config
	manager.route = RoutePath.create(layout.get_route_waypoints())
	return manager


## Coloca uma criatura no início da rota. Retorna null se a categoria não existir.
func spawn(type_id: String) -> Creature:
	var data := config.find(type_id)
	if data == null:
		push_error("CreatureManager: categoria desconhecida '%s'." % type_id)
		return null
	var creature := Creature.new(_next_id, data)
	_next_id += 1
	creatures.append(creature)
	creature_spawned.emit(creature)
	return creature


## Avança o movimento. O resultado depende só do tempo total, não do número de quadros.
func advance(delta: float) -> void:
	var remaining := delta
	while remaining > 0.0:
		var step := minf(remaining, MAX_STEP)
		remaining -= step
		_move(step)
		stepped.emit(step)


func _move(delta: float) -> void:
	for creature: Creature in creatures.duplicate():
		if creature.state != Creature.State.WALKING:
			continue
		creature.previous_progress = creature.progress
		creature.progress = minf(creature.progress + creature.data.speed * delta, route.length)
		# Tolerância: a soma de muitos quadros pode parar um fio antes do fim.
		if creature.progress >= route.length - 0.0001:
			_remove(creature, Creature.State.EXITED)
			creature_exited.emit(creature)


## Aplica dano. Retorna o dano efetivo (0 se inválido ou se a criatura já saiu de campo).
func damage(creature: Creature, amount: int) -> int:
	if creature == null or amount <= 0 or creature.state != Creature.State.WALKING:
		return 0
	var applied := mini(amount, creature.hp)
	creature.hp -= applied
	if creature.hp == 0:
		_remove(creature, Creature.State.DEAD)
		creature_died.emit(creature)
	return applied


## Posição da criatura na grade (fracionária).
func grid_position(creature: Creature) -> Vector2:
	return route.position_at(creature.progress)


func _remove(creature: Creature, state: Creature.State) -> void:
	creature.state = state
	creatures.erase(creature)
