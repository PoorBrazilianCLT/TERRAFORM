## Camada dos orbes: cria o OrbRecoveryManager, desenha os orbes carregados e os que voltam, e envia avisos.
## Não contém regras.
class_name OrbLayer
extends Node2D

const ORB_RADIUS := 5.0
const TEXT_TIME := 1.4
const COLOR_LOSS := Color(1.0, 0.45, 0.40)
const COLOR_GAIN := Color(0.55, 1.0, 0.60)

@export var map_config: MapConfig
@export var recovery_config: RecoveryConfig

var manager: OrbRecoveryManager

var _creatures: CreatureLayer
var _hud: HudPanels
## Textos que sobem e somem: {text, pos, color, left}.
var _texts: Array[Dictionary] = []


func _ready() -> void:
	var construction := get_node_or_null("../Construction") as ConstructionLayer
	_creatures = get_node_or_null("../Creatures") as CreatureLayer
	_hud = get_node_or_null("../Hud/HudPanels") as HudPanels
	if construction == null or _creatures == null:
		push_error("OrbLayer: camadas de construção e criaturas são necessárias.")
		return
	manager = OrbRecoveryManager.create(recovery_config, construction.manager, _creatures.manager)
	if manager == null:
		return
	manager.orbs_stolen.connect(_on_stolen)
	manager.orbs_recovered.connect(_on_recovered)
	manager.orbs_lost.connect(_on_lost)


func _process(delta: float) -> void:
	for t in _texts:
		t.left -= delta
	_texts = _texts.filter(func(t: Dictionary) -> bool: return t.left > 0.0)
	queue_redraw()


static func resource_color(resource: String) -> Color:
	return ConstructionArt.COLOR_BIOMASS if resource == "biomass" else ConstructionArt.COLOR_ENERGY


func _resource_name(resource: String) -> String:
	return ConstructionConfig.RESOURCE_LABELS[resource]


func _route_screen(progress: float) -> Vector2:
	return IsoProjection.grid_to_screen(manager.creatures.route.position_at(progress), Vector2(map_config.tile_size))


func _on_stolen(creature: Creature, resource: String, amount: int) -> void:
	_add_text("-%d" % amount, _creatures.screen_position(creature), COLOR_LOSS)
	_notify("%s roubou %d de %s." % [creature.data.label, amount, _resource_name(resource)])


func _on_recovered(resource: String, amount: int, progress: float) -> void:
	_add_text("+%d" % amount, _route_screen(progress), COLOR_GAIN)
	_notify("Recuperado: %d de %s." % [amount, _resource_name(resource)])


func _on_lost(resource: String, amount: int) -> void:
	_notify("Perdido: %d de %s. A criatura escapou." % [amount, _resource_name(resource)])


func _add_text(text: String, pos: Vector2, color: Color) -> void:
	_texts.append({"text": text, "pos": pos, "color": color, "left": TEXT_TIME})


func _notify(text: String) -> void:
	if _hud != null:
		_hud.show_message(text)


func _draw() -> void:
	if manager == null:
		return
	for group in manager.groups:
		var pos := _route_screen(group.progress)
		# Brilho no chão, para diferenciar dos orbes carregados.
		draw_circle(pos, 13.0, Color(resource_color(group.resource), 0.25))
		_draw_orbs(pos, group.resource, group.amount)
	for creature in manager.creatures.creatures:
		if creature.carried_amount > 0:
			_draw_orbs(_creatures.screen_position(creature) + Vector2(0, ORB_RADIUS + 3.0), creature.carried_resource, creature.carried_amount)
	for t in _texts:
		var life: float = t.left / TEXT_TIME
		var at: Vector2 = t.pos + Vector2(-30, -40.0 - 24.0 * (1.0 - life))
		draw_string_outline(ThemeDB.fallback_font, at, t.text, HORIZONTAL_ALIGNMENT_CENTER, 60, 20, 5, Color(0, 0, 0, life))
		draw_string(ThemeDB.fallback_font, at, t.text, HORIZONTAL_ALIGNMENT_CENTER, 60, 20, Color(t.color, life))


## Um globo por orbe, lado a lado.
func _draw_orbs(center: Vector2, resource: String, amount: int) -> void:
	var step := ORB_RADIUS * 1.7
	for i in amount:
		var x := (i - (amount - 1) * 0.5) * step
		ConstructionArt.draw_orb(self, center + Vector2(x, 0), ORB_RADIUS, resource_color(resource))
