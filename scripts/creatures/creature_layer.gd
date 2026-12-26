## Camada das criaturas: desenha. Quem avança o tempo é o WaveManager (GameLayer).
## Não contém regras: vida, movimento, morte e saída são do CreatureManager.
class_name CreatureLayer
extends Node2D

## Duração do desaparecimento após a morte, em segundos (apenas visual).
const FADE_TIME := 0.6

@export var map_config: MapConfig
@export var creature_config: CreatureConfig
## PROVISIONAL: nome sobre a criatura, enquanto não há desenhos definitivos.
@export var show_names := false

var manager: CreatureManager

var _hud: HudPanels
## Mortes recentes, só para o efeito visual: {data, pos, direction, step, left}.
var _fading: Array[Dictionary] = []


func _ready() -> void:
	manager = CreatureManager.create(map_config, creature_config)
	if manager == null:
		return
	manager.creature_died.connect(_on_creature_died)
	# Carrega os quadros antes, para não engasgar quando uma criatura aparece.
	for data in creature_config.creatures:
		for direction in CreatureArt.DIRECTIONS:
			for frame in CreatureArt.FRAMES:
				SpriteBook.texture("creature_%s_%d_%d" % [data.type_id, direction, frame])
	_hud = get_node_or_null("../Hud/HudPanels") as HudPanels


func _process(delta: float) -> void:
	if manager == null:
		return
	for f in _fading:
		f.left -= delta
	_fading = _fading.filter(func(f: Dictionary) -> bool: return f.left > 0.0)
	if _hud != null:
		_hud.refresh_creatures(manager.creatures.size())
	queue_redraw()


func screen_position(creature: Creature) -> Vector2:
	return IsoProjection.grid_to_screen(_smooth_position(creature.progress), Vector2(map_config.tile_size))


## Arredonda as quinas da rota, só no desenho (a lógica continua na rota exata).
func _smooth_position(progress: float) -> Vector2:
	var sum := Vector2.ZERO
	for i in range(-3, 4):
		sum += manager.route.position_at(progress + i * 0.2)
	return sum / 7.0


func _direction(creature: Creature) -> int:
	var ahead := _smooth_position(creature.progress + 0.35)
	var behind := _smooth_position(creature.progress - 0.35)
	return CreatureArt.direction_of(ahead - behind)


func _on_creature_died(creature: Creature) -> void:
	_fading.append({"data": creature.data, "pos": screen_position(creature), "direction": _direction(creature),
		"step": creature.progress, "left": FADE_TIME})


func _draw() -> void:
	if manager == null:
		return
	for f in _fading:
		var life: float = f.left / FADE_TIME
		var center: Vector2 = f.pos + Vector2(0, -f.data.draw_radius)
		CreatureArt.draw_creature(self, f.data, f.pos, f.direction, f.step, life)
		# Estouro na cor da criatura.
		SpriteBook.glow(self, center, Vector2.ONE * (f.data.draw_radius * (1.5 + 2.5 * (1.0 - life))), Color(f.data.body_color, life))
		for i in 9:
			var dir := Vector2.from_angle(TAU * i / 9.0) * Vector2(1.0, 0.6)
			var reach: float = f.data.draw_radius * 3.0 * (1.0 - life)
			draw_circle(center + dir * reach + Vector2(0, 24.0 * (1.0 - life) * (1.0 - life)), 4.0 * life, Color(f.data.body_color.lightened(0.25), life))
	# Quem está mais abaixo na tela fica na frente.
	var ordered := manager.creatures.duplicate()
	ordered.sort_custom(func(a: Creature, b: Creature) -> bool: return screen_position(a).y < screen_position(b).y)
	for creature: Creature in ordered:
		CreatureArt.draw_creature(self, creature.data, screen_position(creature), _direction(creature), creature.progress)
	# Barras e nomes por último, para nunca ficarem escondidos.
	var font := ThemeDB.fallback_font
	for creature: Creature in ordered:
		var pos := screen_position(creature)
		# Barra só em quem já levou dano, para o caminho ficar limpo.
		if creature.hp >= creature.data.max_hp and not show_names:
			continue
		CreatureArt.draw_health_bar(self, creature.data, pos, creature.hp_ratio())
		if show_names:
			var at := pos + Vector2(-60, -creature.data.draw_radius * 2.6 - 10.0)
			draw_string_outline(font, at, creature.data.label, HORIZONTAL_ALIGNMENT_CENTER, 120, 12, 4, Color.BLACK)
			draw_string(font, at, creature.data.label, HORIZONTAL_ALIGNMENT_CENTER, 120, 12)
