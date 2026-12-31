## Coordena a fase na tela: avança as ondas, controla pausa e velocidade e mostra o resultado.
## Pausa e velocidade usam Engine.time_scale, o relógio único do jogo: com 0, os tempos param e as ordens continuam aceitas.
class_name GameLayer
extends Node

@export var wave_config: WaveConfig

const PLANETS_SCENE := "res://scenes/menu/planet_select.tscn"

## Saldo da nave-mãe: gravado no aparelho a cada vitória.
static var ship_balance: Dictionary = SpaceElevator.empty_totals()
## Arquivo do saldo. Os testes trocam o caminho para não tocar no jogo salvo.
static var save_path := "user://nave_mae.cfg"

var manager: WaveManager
var paused := false
var fast := false
var result_screen: ResultScreen
var audio: GameAudio

var _construction: ConstructionLayer
var _hud: HudPanels


func _ready() -> void:
	_construction = get_node_or_null("../Construction") as ConstructionLayer
	var creature_layer := get_node_or_null("../Creatures") as CreatureLayer
	_hud = get_node_or_null("../Hud/HudPanels") as HudPanels
	Engine.time_scale = 1.0
	ship_balance = load_balance(save_path)
	if _construction == null or creature_layer == null or _hud == null:
		push_error("GameLayer: construção, criaturas e HUD são necessários.")
		return
	manager = WaveManager.create(wave_config, _construction.manager, creature_layer.manager)
	if manager == null:
		return
	var orbs := get_node_or_null("../Orbs") as OrbLayer
	if orbs != null and orbs.manager != null:
		orbs.manager.orbs_lost.connect(func(_resource: String, amount: int): manager.register_loss(amount))
	audio = GameAudio.new()
	add_child(audio)
	audio.bind(_construction)
	_hud.music_pressed.connect(func():
		audio.toggle_music()
		_hud.refresh_audio(audio.music_on, audio.effects_on))
	_hud.effects_pressed.connect(func():
		audio.toggle_effects()
		_hud.refresh_audio(audio.music_on, audio.effects_on))
	_hud.refresh_audio(audio.music_on, audio.effects_on)
	manager.wave_started.connect(_on_wave_started)
	manager.finished.connect(_on_finished)
	_hud.pause_pressed.connect(toggle_pause)
	_hud.speed_pressed.connect(toggle_speed)
	_hud.planets_pressed.connect(back_to_planets)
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
	audio.play("alarm")
	_hud.show_message("Onda %d de %d começou." % [number, manager.total_waves()])


func _on_finished(medal: int) -> void:
	var sent: Dictionary = manager.construction.ship_stock.duplicate()
	# Sem Bronze, os envios da fase são descartados; o saldo que a nave já tinha é preservado.
	if medal > 0:
		for resource: String in sent:
			ship_balance[resource] += sent[resource]
		save_balance(save_path, ship_balance)
	Engine.time_scale = 0.0
	audio.stop_music()
	audio.play("medal_%d" % medal if medal > 0 else "defeat")
	_construction.stop_input()
	result_screen = ResultScreen.new()
	_hud.get_parent().add_child(result_screen)
	var reason := ""
	if manager.theft_limit_reached():
		reason = "As criaturas levaram %d orbes (limite: %d)." % [manager.lost_orbs, wave_config.orb_loss_limit]
	result_screen.show_result(medal, sent, ship_balance, wave_config.medal_thresholds, reason)
	result_screen.restart_pressed.connect(restart)
	result_screen.planets_pressed.connect(back_to_planets)


## Saldo gravado; arquivo ausente ou inválido vale zero.
static func load_balance(path: String) -> Dictionary:
	var totals := SpaceElevator.empty_totals()
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return totals
	for resource: String in totals:
		var value = file.get_value("nave", resource, 0)
		if value is int and value > 0:
			totals[resource] = value
	return totals


static func save_balance(path: String, totals: Dictionary) -> void:
	var file := ConfigFile.new()
	for resource: String in totals:
		file.set_value("nave", resource, totals[resource])
	if file.save(path) != OK:
		push_error("GameLayer: não foi possível gravar o saldo da nave em %s." % path)


func restart() -> void:
	Engine.time_scale = 1.0
	if get_tree().current_scene != null:
		get_tree().reload_current_scene()


## Sai da fase para a seleção de planeta; a partida em andamento é descartada.
func back_to_planets() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(PLANETS_SCENE)
