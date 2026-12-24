## Coordena a fase na tela: avança as ondas, controla pausa e velocidade e mostra o resultado.
## Pausa e velocidade usam Engine.time_scale, o relógio único do jogo: com 0, os tempos param e as ordens continuam aceitas.
class_name GameLayer
extends Node

@export var wave_config: WaveConfig

## Saldo da nave-mãe: vale enquanto o jogo estiver aberto (gravar no aparelho fica para a etapa 10).
static var ship_balance: Dictionary = SpaceElevator.empty_totals()

var manager: WaveManager
var paused := false
var fast := false
var result_screen: ResultScreen

var _construction: ConstructionLayer
var _hud: HudPanels


func _ready() -> void:
	_construction = get_node_or_null("../Construction") as ConstructionLayer
	var creature_layer := get_node_or_null("../Creatures") as CreatureLayer
	_hud = get_node_or_null("../Hud/HudPanels") as HudPanels
	Engine.time_scale = 1.0
	if _construction == null or creature_layer == null or _hud == null:
		push_error("GameLayer: construção, criaturas e HUD são necessários.")
		return
	manager = WaveManager.create(wave_config, _construction.manager, creature_layer.manager)
	if manager == null:
		return
	manager.wave_started.connect(_on_wave_started)
	manager.finished.connect(_on_finished)
	_hud.pause_pressed.connect(toggle_pause)
	_hud.speed_pressed.connect(toggle_speed)
	_hud.end_phase_pressed.connect(manager.end_now)
	_hud.show_goals(wave_config.medal_thresholds)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(delta: float) -> void:
	if manager == null:
		return
	manager.advance(delta)
	_hud.refresh_phase(manager, paused, fast)


func toggle_pause() -> void:
	paused = not paused
	_apply_speed()


func toggle_speed() -> void:
	fast = not fast
	_apply_speed()


func _apply_speed() -> void:
	if manager.state == WaveManager.State.FINISHED:
		return
	Engine.time_scale = 0.0 if paused else (wave_config.fast_speed if fast else 1.0)
	_hud.refresh_phase(manager, paused, fast)


func _on_wave_started(number: int) -> void:
	_hud.show_message("Onda %d de %d começou." % [number, manager.total_waves()])


func _on_finished(medal: int) -> void:
	var sent: Dictionary = manager.construction.ship_stock.duplicate()
	# Sem Bronze, os envios da fase são descartados; o saldo que a nave já tinha é preservado.
	if medal > 0:
		for resource: String in sent:
			ship_balance[resource] += sent[resource]
	Engine.time_scale = 0.0
	_construction.stop_input()
	result_screen = ResultScreen.new()
	_hud.get_parent().add_child(result_screen)
	result_screen.show_result(medal, sent, ship_balance, wave_config.medal_thresholds)
	result_screen.restart_pressed.connect(restart)


func restart() -> void:
	Engine.time_scale = 1.0
	if get_tree().current_scene != null:
		get_tree().reload_current_scene()
