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
	if manager != null:
		# A torre acompanha o alvo o tempo todo, não só na hora do tiro.
		for inst in _construction.manager.installations:
			var target := manager.target_of(inst.id)
			if target != null:
				_construction.aim_tower(inst, _creatures.manager.grid_position(target))
	for e in _effects:
		e.left -= delta
	_effects = _effects.filter(func(e: Dictionary) -> bool: return e.left > 0.0)
	queue_redraw()


func _on_tower_fired(inst: Installation, data: TowerData, targets: Array[Creature]) -> void:
	if not targets.is_empty():
		# A arma precisa estar virada para quem leva o tiro.
		var aimed := manager.target_of(inst.id)
		_construction.snap_tower(inst, _creatures.manager.grid_position(aimed if aimed in targets else targets[0]))
		_construction.kick_tower(inst)
	if data.kind == "missile":
		return
	var time := SHOT_TIME
	if data.kind == "area":
		time = FLAME_TIME
	elif data.type_id == "laser":
		time = BEAM_TIME
	var muzzles := _muzzles(inst)
	for target in targets:
		# Uma rajada por cano.
		for barrel in muzzles.size():
			_effects.append({"kind": data.type_id, "tower": inst, "barrel": barrel, "from": muzzles[barrel],
				"at": _body_position(target), "target": target, "left": time, "time": time})


func _on_missile_hit(at: Vector2) -> void:
	_effects.append({"kind": "blast", "from": Vector2.ZERO, "at": _to_screen(at) + Vector2(0, -12),
		"target": null, "left": BLAST_TIME, "time": BLAST_TIME})


func _to_screen(grid_pos: Vector2) -> Vector2:
	return IsoProjection.grid_to_screen(grid_pos, Vector2(map_config.tile_size))


## Pontas dos canos na tela, na direção em que a arma está desenhada (uma das 32).
func _muzzles(inst: Installation) -> Array[Vector2]:
	var angle := _construction.tower_direction(inst.id) * TAU / ConstructionArt.TURRET_DIRECTIONS
	var forward := Vector2.from_angle(angle)
	var points: Array[Vector2] = []
	for muzzle: Vector3 in ConstructionArt.muzzles(inst.type_id, inst.level):
		var at := (forward * muzzle.x + forward.orthogonal() * muzzle.y) * ConstructionArt.GRID_PER_UNIT
		points.append(_to_screen(CombatManager.center_of(inst.footprint) + at) + Vector2(0, -ConstructionArt.height_px(muzzle.z)))
	return points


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
		if e.has("tower"):
			var now := _muzzles(e.tower)
			e.from = now[mini(e.barrel, now.size() - 1)]
		_draw_effect(e.kind, e.from, e.at, e.left / e.time, e.get("barrel", 0))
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


func _draw_effect(kind: String, from: Vector2, to: Vector2, life: float, barrel := 0) -> void:
	match kind:
		"machine_gun":
			SpriteBook.glow(self, from, Vector2(15, 15), Color(1.0, 0.85, 0.35, 0.9))
			# Balas traçantes; cada cano solta as suas um pouco depois do outro.
			for k in 2:
				var t := fposmod(1.0 - life + k * 0.45 + barrel * 0.23, 1.0)
				draw_line(from.lerp(to, maxf(t - 0.2, 0.0)), from.lerp(to, t), Color(1.0, 0.92, 0.5), 2.0)
			SpriteBook.glow(self, to, Vector2(11, 11), Color(1.0, 0.95, 0.7, 0.9))
			_sparks(to, Color(1.0, 0.85, 0.4), life, 16.0)
		"laser":
			draw_line(from, to, Color(ConstructionArt.COLOR_LASER, 0.25 * life), 16.0)
			draw_line(from, to, Color(ConstructionArt.COLOR_LASER, 0.7 * life), 7.0)
			draw_line(from, to, Color(0.95, 1.0, 1.0, life), 2.5)
			SpriteBook.glow(self, from, Vector2(22, 22), Color(0.6, 0.95, 1.0, life))
			SpriteBook.glow(self, to, Vector2(30, 30) * life, Color(0.8, 1.0, 1.0, life))
			_sparks(to, ConstructionArt.COLOR_LASER, life, 24.0)
		"flamethrower":
			# Jato de fogo: bolas luminosas que crescem e escurecem ao longo do caminho.
			for i in range(1, 15):
				var t := i / 14.0
				var wobble := Vector2(sin(i * 4.1 + life * 9.0) * 6.0, sin(i * 2.3 + life * 14.0) * 8.0) * t
				var color := Color(1.0, lerpf(0.95, 0.25, t), lerpf(0.5, 0.05, t), 0.75 * life)
				SpriteBook.glow(self, from.lerp(to, t) + wobble, Vector2.ONE * (6.0 + 20.0 * t), color)
		"blast":
			var grow := 1.0 - life
			SpriteBook.glow(self, to, Vector2.ONE * (30.0 + 50.0 * grow), Color(1.0, 0.5, 0.1, life))
			SpriteBook.glow(self, to, Vector2.ONE * (14.0 + 16.0 * grow), Color(1.0, 0.97, 0.8, life))
			draw_set_transform(to, 0.0, Vector2(1.0, 0.55))
			draw_arc(Vector2.ZERO, 14.0 + 58.0 * grow, 0.0, TAU, 32, Color(1.0, 0.75, 0.35, life), 3.0)
			draw_set_transform(Vector2.ZERO)
			_sparks(to, Color(1.0, 0.7, 0.2), life, 58.0)


func _sparks(at: Vector2, color: Color, life: float, reach: float) -> void:
	for i in 6:
		var dir := Vector2.from_angle(i * 1.05 + at.x * 0.1) * Vector2(1.0, 0.65)
		var far := at + dir * reach * (1.1 - life)
		draw_line(far, far + dir * 6.0 * life, Color(color, life), 2.0)


func _draw_missile(missile: Missile) -> void:
	var at := _to_screen(missile.position) + Vector2(0, -ConstructionArt.height_px(1.2))
	var goal := _body_position(missile.target)
	var dir := (goal - at).normalized() if goal.distance_to(at) > 1.0 else Vector2.DOWN
	for i in range(1, 6):
		SpriteBook.glow(self, at - dir * (12.0 + i * 9.0), Vector2.ONE * (5.0 + i * 1.6), Color(0.7, 0.72, 0.78, 0.5 - i * 0.08))
	SpriteBook.glow(self, at - dir * 14.0, Vector2(15, 15), Color(1.0, 0.6, 0.15, 0.95))
	draw_line(at - dir * 11.0, at + dir * 7.0, Color(0.90, 0.93, 1.0), 7.0)
	draw_line(at + dir * 7.0, at + dir * 13.0, ConstructionArt.COLOR_TOWER, 5.0)
