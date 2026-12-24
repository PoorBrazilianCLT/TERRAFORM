## Camada das criaturas: avança o CreatureManager, desenha e atende aos botões provisórios de teste.
## Não contém regras: vida, movimento, morte e saída são do CreatureManager.
class_name CreatureLayer
extends Node2D

## Duração do desaparecimento após a morte, em segundos (apenas visual).
const FADE_TIME := 0.5

@export var map_config: MapConfig
@export var creature_config: CreatureConfig
## PROVISIONAL: nome sobre a criatura, enquanto não há desenhos definitivos.
@export var show_names := true

var manager: CreatureManager

var _hud: HudPanels
## Mortes recentes, só para o efeito visual: {data, pos, facing, step, left}.
var _fading: Array[Dictionary] = []
## Teste: categorias aguardando entrada e tempo até a próxima.
var _test_queue: Array[String] = []
var _test_wait := 0.0


func _ready() -> void:
	manager = CreatureManager.create(map_config, creature_config)
	if manager == null:
		return
	manager.creature_died.connect(_on_creature_died)
	_hud = get_node_or_null("../Hud/HudPanels") as HudPanels
	if _hud != null:
		_hud.test_spawn_pressed.connect(queue_test_group)
		_hud.test_damage_pressed.connect(damage_all_for_test)


func _process(delta: float) -> void:
	if manager == null:
		return
	advance(delta)
	if _hud != null:
		_hud.refresh_creatures(manager.creatures.size())
	queue_redraw()


func advance(delta: float) -> void:
	for f in _fading:
		f.left -= delta
	_fading = _fading.filter(func(f: Dictionary) -> bool: return f.left > 0.0)
	# Divide o tempo nas entradas do grupo de teste, para o espaçamento não depender do FPS.
	var remaining := delta
	while not _test_queue.is_empty() and _test_wait <= remaining:
		manager.advance(_test_wait)
		remaining -= _test_wait
		manager.spawn(_test_queue.pop_front())
		_test_wait = creature_config.test_spawn_interval
	_test_wait = maxf(_test_wait - remaining, 0.0)
	manager.advance(remaining)


## PROVISIONAL (teste): uma criatura de cada categoria, em fila.
func queue_test_group() -> void:
	for data in creature_config.creatures:
		_test_queue.append(data.type_id)


## PROVISIONAL (teste): fere todas, para ver a barra de vida e a morte antes de existirem torres atirando.
func damage_all_for_test() -> void:
	for creature: Creature in manager.creatures.duplicate():
		manager.damage(creature, creature_config.test_damage)


func screen_position(creature: Creature) -> Vector2:
	return IsoProjection.grid_to_screen(manager.grid_position(creature), Vector2(map_config.tile_size))


func _facing(creature: Creature) -> float:
	var dir := IsoProjection.grid_to_screen(manager.route.direction_at(creature.progress), Vector2(map_config.tile_size))
	return -1.0 if dir.x < 0.0 else 1.0


func _on_creature_died(creature: Creature) -> void:
	_fading.append({"data": creature.data, "pos": screen_position(creature), "facing": _facing(creature),
		"step": creature.progress, "left": FADE_TIME})


func _draw() -> void:
	if manager == null:
		return
	for f in _fading:
		CreatureArt.draw_creature(self, f.data, f.pos, f.facing, f.step, f.left / FADE_TIME)
	# Quem está mais abaixo na tela fica na frente.
	var ordered := manager.creatures.duplicate()
	ordered.sort_custom(func(a: Creature, b: Creature) -> bool: return screen_position(a).y < screen_position(b).y)
	for creature: Creature in ordered:
		CreatureArt.draw_creature(self, creature.data, screen_position(creature), _facing(creature), creature.progress)
	# Barras e nomes por último, para nunca ficarem escondidos.
	var font := ThemeDB.fallback_font
	for creature: Creature in ordered:
		var pos := screen_position(creature)
		CreatureArt.draw_health_bar(self, creature.data, pos, creature.hp_ratio())
		if show_names:
			var at := pos + Vector2(-60, -creature.data.draw_radius * 2.6 - 10.0)
			draw_string_outline(font, at, creature.data.label, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 4, Color.BLACK)
			draw_string(font, at, creature.data.label, HORIZONTAL_ALIGNMENT_CENTER, 120, 12)
