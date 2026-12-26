## Combate: mira, disparos e mísseis. Lógica pura (sem nós).
## Avança junto com o movimento das criaturas (sinal CreatureManager.stepped), em passos curtos,
## para o resultado não depender do FPS.
class_name CombatManager
extends RefCounted

## Uma torre disparou. targets: criaturas atingidas (ou o alvo do míssil lançado).
signal tower_fired(inst: Installation, data: TowerData, targets: Array[Creature])
## Um míssil atingiu o alvo nesta posição da grade.
signal missile_hit(position: Vector2)

var config: CombatConfig
var construction: ConstructionManager
var creatures: CreatureManager
var missiles: Array[Missile] = []

## Por instalação: {cooldown: float, target: Creature ou null}.
var _towers: Dictionary = {}


## Retorna null se faltar algum sistema ou se a configuração for inválida.
static func create(cfg: CombatConfig, con: ConstructionManager, crs: CreatureManager) -> CombatManager:
	if cfg == null or con == null or crs == null:
		push_error("CombatManager: configuração, construção ou criaturas ausentes.")
		return null
	var errors := cfg.validate()
	if not errors.is_empty():
		push_error("CombatManager: configuração inválida: %s" % " ".join(errors))
		return null
	var manager := CombatManager.new()
	manager.config = cfg
	manager.construction = con
	manager.creatures = crs
	crs.stepped.connect(manager._step)
	return manager


## Centro da área ocupada, em blocos.
static func center_of(footprint: Rect2i) -> Vector2:
	return Vector2(footprint.position) + Vector2(footprint.size - Vector2i.ONE) * 0.5


## Alvo atual da torre, ou null (só leitura, para a mira desenhada).
func target_of(inst_id: int) -> Creature:
	var target: Creature = _towers.get(inst_id, {}).get("target")
	return target if target != null and target.state == Creature.State.WALKING else null


func _step(delta: float) -> void:
	# Mísseis já em voo primeiro: um míssil lançado agora só anda no próximo passo.
	_advance_missiles(delta)
	var present := {}
	for inst in construction.installations:
		var data := config.find(inst.type_id)
		if data == null:
			continue
		present[inst.id] = true
		if not _towers.has(inst.id):
			_towers[inst.id] = {"cooldown": 0.0, "target": null}
		_advance_tower(inst, data, _towers[inst.id], delta)
	for id: int in _towers.keys():
		if not present.has(id):
			_towers.erase(id)


func _advance_tower(inst: Installation, data: TowerData, state: Dictionary, delta: float) -> void:
	state.cooldown -= delta
	if not construction.is_operational(inst):
		state.target = null
		state.cooldown = maxf(state.cooldown, 0.0)
		return
	var origin := center_of(inst.footprint)
	var reach := config.range_for(inst.type_id, inst.level)
	# Mantém o alvo até ele morrer, sair da rota ou deixar o alcance.
	if not _is_valid_target(state.target, origin, reach):
		state.target = _nearest(origin, reach)
	if state.target == null:
		# Sem alvo não acumula disparos: atira assim que alguém entrar no alcance.
		state.cooldown = maxf(state.cooldown, 0.0)
		return
	if state.cooldown > 0.0001:
		return
	state.cooldown += data.interval
	_fire(inst, data, state.target, origin, reach)


func _fire(inst: Installation, data: TowerData, target: Creature, origin: Vector2, reach: float) -> void:
	var amount := data.damage_for(inst.level)
	var targets: Array[Creature] = [target]
	if data.kind == "missile":
		var missile := Missile.new()
		missile.origin = origin
		missile.tower_range = reach
		missile.damage = amount
		missile.speed = data.missile_speed
		missile.target = target
		missile.position = origin
		missiles.append(missile)
	elif data.kind == "area":
		targets = _all_in_range(origin, reach)
	tower_fired.emit(inst, data, targets)
	if data.kind != "missile":
		for creature in targets:
			creatures.damage(creature, amount)


func _advance_missiles(delta: float) -> void:
	for missile: Missile in missiles.duplicate():
		if missile.target.state != Creature.State.WALKING:
			missile.target = _nearest(missile.origin, missile.tower_range)
			if missile.target == null:
				# Regra aprovada: sem outro alvo no alcance da torre, some sem causar dano.
				missiles.erase(missile)
				continue
		var goal := creatures.grid_position(missile.target)
		var travel := missile.speed * delta
		if missile.position.distance_to(goal) > travel:
			missile.position = missile.position.move_toward(goal, travel)
			continue
		missile.position = goal
		missiles.erase(missile)
		creatures.damage(missile.target, missile.damage)
		missile_hit.emit(goal)


func _is_valid_target(target: Creature, origin: Vector2, reach: float) -> bool:
	return target != null and target.state == Creature.State.WALKING \
		and origin.distance_to(creatures.grid_position(target)) <= reach


## Criatura mais próxima do ponto, dentro do alcance. Empate: a que entrou primeiro.
func _nearest(origin: Vector2, reach: float) -> Creature:
	var best: Creature = null
	var best_distance := INF
	for creature in creatures.creatures:
		var distance := origin.distance_to(creatures.grid_position(creature))
		if distance <= reach and distance < best_distance:
			best = creature
			best_distance = distance
	return best


func _all_in_range(origin: Vector2, reach: float) -> Array[Creature]:
	var found: Array[Creature] = []
	for creature in creatures.creatures:
		if origin.distance_to(creatures.grid_position(creature)) <= reach:
			found.append(creature)
	return found
