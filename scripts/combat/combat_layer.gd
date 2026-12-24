## Camada do combate: cria o CombatManager e desenha tiros, mísseis e o círculo de alcance.
## Não contém regras. O combate avança com as criaturas (CreatureManager.stepped), não por aqui.
class_name CombatLayer
extends Node2D

## Duração de cada efeito, em segundos (apenas visual).
const SHOT_TIME := 0.12
const BEAM_TIME := 0.3
const FLAME_TIME := 0.4
const BLAST_TIME := 0.3
const RANGE_COLOR := Color(0.40, 0.85, 1.00)

@export var map_config: MapConfig
@export var combat_config: CombatConfig

var manager: CombatManager

var _construction: ConstructionLayer
var _creatures: CreatureLayer
## Efeitos em curso: {kind, from (tela), target ou at, left, time}.
var _effects: Array[Dictionary] = []


func _ready() -> void:
	_construction = get_node_or_null("../Construction") as ConstructionLayer
	_creatures = get_node_or_null("../Creatures") as CreatureLayer
	if _construction == null or _creatures == null:
		push_error("CombatLayer: camadas de construção e criaturas são necessárias.")
		return
	manager = CombatManager.create(combat_config, _construction.manager, _creatures.manager)
	if manager == null:
		return
	_construction.range_lookup = combat_config.range_for
	manager.tower_fired.connect(_on_tower_fired)
	manager.missile_hit.connect(_on_missile_hit)


func _process(delta: float) -> void:
	for e in _effects:
		e.left -= delta
	_effects = _effects.filter(func(e: Dictionary) -> bool: return e.left > 0.0)
	queue_redraw()


func _on_tower_fired(inst: Installation, data: TowerData, targets: Array[Creature]) -> void:
	if data.kind == "missile":
		return
	var time := SHOT_TIME
	if data.kind == "area":
		time = FLAME_TIME
	elif data.type_id == "laser":
		time = BEAM_TIME
	for target in targets:
		_effects.append({"kind": data.type_id, "from": _muzzle(inst), "at": _body_position(target),
			"target": target, "left": time, "time": time})


func _on_missile_hit(at: Vector2) -> void:
	_effects.append({"kind": "blast", "from": Vector2.ZERO, "at": _to_screen(at) + Vector2(0, -12),
		"target": null, "left": BLAST_TIME, "time": BLAST_TIME})


func _to_screen(grid_pos: Vector2) -> Vector2:
	return IsoProjection.grid_to_screen(grid_pos, Vector2(map_config.tile_size))


## Ponta da arma no desenho provisório (ConstructionArt), acima do centro da torre.
func _muzzle(inst: Installation) -> Vector2:
	var height := 1.45 if inst.type_id == "laser" else 0.75
	return _to_screen(CombatManager.center_of(inst.footprint)) + Vector2(0, -map_config.tile_size.y * height)


func _body_position(creature: Creature) -> Vector2:
	return _creatures.screen_position(creature) + Vector2(0, -creature.data.draw_radius * 0.8)


func _draw() -> void:
	if manager == null:
		return
	_draw_range()
	for e in _effects:
		# O tiro acompanha o alvo vivo; se ele morreu, fica no último ponto.
		if e.target != null and e.target.state == Creature.State.WALKING:
			e.at = _body_position(e.target)
		_draw_effect(e.kind, e.from, e.at, e.left / e.time)
	for missile in manager.missiles:
		_draw_missile(missile)


## Círculo de alcance da torre selecionada ou em pré-visualização (vira elipse na projeção isométrica).
func _draw_range() -> void:
	var tower := _construction.highlighted_building()
	if tower.is_empty():
		return
	var reach := combat_config.range_for(tower.type_id, tower.level)
	if reach <= 0.0:
		return
	var center := CombatManager.center_of(tower.footprint)
	var points := PackedVector2Array()
	for i in 64:
		points.append(_to_screen(center + Vector2.from_angle(TAU * i / 64.0) * reach))
	draw_colored_polygon(points, Color(RANGE_COLOR, 0.12))
	points.append(points[0])
	draw_polyline(points, Color(RANGE_COLOR, 0.9), 2.0)


func _draw_effect(kind: String, from: Vector2, to: Vector2, life: float) -> void:
	match kind:
		"machine_gun":
			draw_line(from, to, Color(1.0, 0.9, 0.45, 0.9), 2.0)
			draw_circle(to, 4.0, Color(1.0, 0.95, 0.7, 0.9))
		"laser":
			draw_line(from, to, Color(ConstructionArt.COLOR_LASER, 0.35 * life), 9.0)
			draw_line(from, to, Color(0.9, 1.0, 1.0, life), 3.0)
			draw_circle(to, 6.0 * life, Color(0.9, 1.0, 1.0, life))
		"flamethrower":
			# Bolas de fogo que crescem ao longo do jato.
			for i in range(1, 9):
				var t := i / 8.0
				var wobble := Vector2(0, sin(i * 2.3 + life * 12.0) * 4.0 * t)
				draw_circle(from.lerp(to, t) + wobble, 3.0 + 9.0 * t,
					Color(1.0, lerpf(0.85, 0.35, t), 0.15, 0.5 * life))
		"blast":
			draw_circle(to, lerpf(24.0, 8.0, life), Color(1.0, 0.55, 0.15, 0.7 * life))
			draw_circle(to, lerpf(12.0, 5.0, life), Color(1.0, 0.95, 0.7, life))


func _draw_missile(missile: Missile) -> void:
	var at := _to_screen(missile.position) + Vector2(0, -map_config.tile_size.y * 0.8)
	var goal := _body_position(missile.target)
	var dir := (goal - at).normalized() if goal.distance_to(at) > 1.0 else Vector2.DOWN
	draw_line(at - dir * 16.0, at - dir * 5.0, Color(1.0, 0.6, 0.2, 0.8), 4.0)
	draw_line(at - dir * 5.0, at + dir * 6.0, Color(0.92, 0.95, 1.0), 5.0)
