## Roubo e recuperação de orbes (GDD seção 8). Lógica pura (sem nós).
## Avança junto com as criaturas (sinal CreatureManager.stepped). O estoque central é a única fonte de verdade:
## o roubo debita na hora e só a entrega credita de volta.
class_name OrbRecoveryManager
extends RefCounted

signal orbs_stolen(creature: Creature, resource: String, amount: int)
signal orbs_dropped(group: OrbGroup)
signal orbs_picked_up(creature: Creature, resource: String, amount: int)
## progress: posição na rota onde os orbes foram entregues.
signal orbs_recovered(resource: String, amount: int, progress: float)
signal orbs_lost(resource: String, amount: int)

const STATION_TYPE := "recovery_station"

var config: RecoveryConfig
var construction: ConstructionManager
var creatures: CreatureManager
var groups: Array[OrbGroup] = []

## Instalações recém-concluídas: id -> segundos restantes sem poder ser roubada.
var _grace: Dictionary = {}


## Retorna null se faltar algum sistema ou se a configuração for inválida.
static func create(cfg: RecoveryConfig, con: ConstructionManager, crs: CreatureManager) -> OrbRecoveryManager:
	if cfg == null or con == null or crs == null:
		push_error("OrbRecoveryManager: configuração, construção ou criaturas ausentes.")
		return null
	var errors := cfg.validate()
	if not errors.is_empty():
		push_error("OrbRecoveryManager: configuração inválida: %s" % " ".join(errors))
		return null
	var manager := OrbRecoveryManager.new()
	manager.config = cfg
	manager.construction = con
	manager.creatures = crs
	con.construction_finished.connect(manager._on_construction_finished)
	crs.creature_died.connect(manager._on_creature_died)
	crs.creature_exited.connect(manager._on_creature_exited)
	crs.stepped.connect(manager._step)
	return manager


## Velocidade atual da volta, com o bônus das estações em operação.
func current_return_speed() -> float:
	var percent := 0
	for inst in construction.installations:
		if inst.type_id == STATION_TYPE and construction.is_operational(inst):
			percent += config.bonus_for(inst.level)
	return config.return_speed * (100 + percent) / 100.0


func _step(delta: float) -> void:
	for id: int in _grace.keys():
		_grace[id] -= delta
		if _grace[id] <= 0.0:
			_grace.erase(id)
	var sites := _sites()
	_advance_groups(delta, sites)
	for creature in creatures.creatures:
		_try_pick_up(creature)
		_try_steal(creature, sites)


## Pontos da rota junto a produtores e geradores concluídos: {id, resource, progress}, da entrada para a saída.
func _sites() -> Array[Dictionary]:
	var sites: Array[Dictionary] = []
	for inst in construction.installations:
		if inst.state == Installation.State.IMPLANTING:
			continue
		var resource := _resource_of(inst)
		if not CreatureData.STEALABLE.has(resource):
			continue
		var center := Vector2(inst.footprint.position) + Vector2(inst.footprint.size - Vector2i.ONE) * 0.5
		sites.append({"id": inst.id, "resource": resource, "progress": creatures.route.nearest_distance(center)})
	sites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.progress < b.progress)
	return sites


func _resource_of(inst: Installation) -> String:
	var data := construction.economy.config.building_for(inst.type_id)
	return data.output_resource if data != null else ""


func _advance_groups(delta: float, sites: Array[Dictionary]) -> void:
	var travel := current_return_speed() * delta
	for group: OrbGroup in groups.duplicate():
		group.previous_progress = group.progress
		group.progress = maxf(group.progress - travel, 0.0)
		# Do mais próximo dos orbes para o mais distante: entrega no primeiro prédio compatível.
		for i in range(sites.size() - 1, -1, -1):
			var site := sites[i]
			if site.resource == group.resource and site.progress <= group.previous_progress and site.progress >= group.progress:
				_deliver(group, site.progress)
				break
		# Sem prédio compatível no caminho de volta: devolve ao estoque na entrada.
		if group.amount > 0 and group.progress <= 0.0:
			_deliver(group, 0.0)


func _deliver(group: OrbGroup, at: float) -> void:
	var amount := group.amount
	group.amount = 0
	groups.erase(group)
	construction.stock[group.resource] += amount
	orbs_recovered.emit(group.resource, amount, at)


## Recolhe orbes caídos quando a criatura cruza com eles. De mãos vazias, ou acumulando se a categoria permitir.
func _try_pick_up(creature: Creature) -> void:
	for group: OrbGroup in groups.duplicate():
		if creature.previous_progress >= group.previous_progress or creature.progress < group.progress:
			continue
		if not creature.data.steals.has(group.resource):
			continue
		if creature.carried_amount > 0 and (not creature.data.stacks_dropped_orbs or creature.carried_resource != group.resource):
			continue
		var taken := mini(group.amount, creature.data.carry_limit - creature.carried_amount)
		if taken <= 0:
			continue
		creature.carried_resource = group.resource
		creature.carried_amount += taken
		group.amount -= taken
		if group.amount == 0:
			groups.erase(group)
		orbs_picked_up.emit(creature, group.resource, taken)


## Rouba ao passar pelo ponto do caminho junto ao prédio. Uma vez por criatura, só de mãos vazias.
func _try_steal(creature: Creature, sites: Array[Dictionary]) -> void:
	for site in sites:
		if creature.has_stolen or creature.carried_amount > 0:
			return
		if site.progress <= creature.previous_progress or site.progress > creature.progress:
			continue
		if _grace.has(site.id) or not creature.data.steals.has(site.resource):
			continue
		var amount := mini(creature.data.steal_amount, construction.stock[site.resource])
		if amount <= 0:
			continue
		construction.stock[site.resource] -= amount
		creature.has_stolen = true
		creature.carried_resource = site.resource
		creature.carried_amount = amount
		orbs_stolen.emit(creature, site.resource, amount)


func _on_construction_finished(inst: Installation) -> void:
	if config.theft_grace_seconds > 0.0:
		_grace[inst.id] = config.theft_grace_seconds


func _on_creature_died(creature: Creature) -> void:
	if creature.carried_amount <= 0:
		return
	var group := OrbGroup.new(creature.carried_resource, creature.carried_amount, creature.progress)
	creature.carried_amount = 0
	groups.append(group)
	orbs_dropped.emit(group)


func _on_creature_exited(creature: Creature) -> void:
	if creature.carried_amount <= 0:
		return
	var amount := creature.carried_amount
	creature.carried_amount = 0
	orbs_lost.emit(creature.carried_resource, amount)
