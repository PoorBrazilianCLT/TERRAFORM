## Agenda da fase: preparação, ondas, janela final e resultado. Lógica pura (sem nós).
## É quem avança as criaturas, dividindo o tempo nas entradas, para não depender do FPS.
class_name WaveManager
extends RefCounted

signal wave_started(number: int)
## medal: 0 = fase não concluída; 1..3 = Bronze, Prata, Ouro.
signal finished(medal: int)

enum State { PREPARATION, RUNNING, FINAL_WINDOW, FINISHED }

const EPS := 0.0001

var config: WaveConfig
var construction: ConstructionManager
var creatures: CreatureManager
var state := State.PREPARATION
## Ondas já iniciadas.
var current_wave := 0
## Segundos até a próxima onda (preparação e ondas) ou até o fim (janela final).
var timer := 0.0
var medal := 0
## Orbes roubados que já saíram do mapa (não voltam mais).
var lost_orbs := 0

var _pending: Array[String] = []
var _spawn_timer := 0.0


## Retorna null se faltar algum sistema ou se a configuração for inválida.
static func create(cfg: WaveConfig, con: ConstructionManager, crs: CreatureManager) -> WaveManager:
	if cfg == null or con == null or crs == null:
		push_error("WaveManager: configuração, construção ou criaturas ausentes.")
		return null
	var errors := cfg.validate(crs.config)
	if not errors.is_empty():
		push_error("WaveManager: configuração inválida: %s" % " ".join(errors))
		return null
	var manager := WaveManager.new()
	manager.config = cfg
	manager.construction = con
	manager.creatures = crs
	manager.timer = cfg.first_wave_delay
	return manager


func total_waves() -> int:
	return config.wave_sizes.size()


func advance(delta: float) -> void:
	var remaining := delta
	while remaining > 0.0 and state != State.FINISHED:
		var step := remaining
		if not _pending.is_empty():
			step = minf(step, _spawn_timer)
		if _timer_running():
			step = minf(step, timer)
		step = maxf(step, 0.0)
		creatures.advance(step)
		remaining -= step
		if _timer_running():
			timer -= step
		if not _pending.is_empty():
			_spawn_timer -= step
		_process_events()


## Conta orbes perdidos de vez. O fim por roubo é aplicado no passo em andamento.
func register_loss(amount: int) -> void:
	if state != State.FINISHED:
		lost_orbs += amount


func theft_limit_reached() -> bool:
	return lost_orbs >= config.orb_loss_limit


## Encerra a fase durante a janela final. Retorna false fora dela.
func end_now() -> bool:
	if state != State.FINAL_WINDOW:
		return false
	_finish()
	return true


func _timer_running() -> bool:
	return state == State.FINAL_WINDOW or current_wave < total_waves()


func _process_events() -> void:
	if theft_limit_reached():
		_finish()
		return
	if current_wave < total_waves() and timer <= EPS:
		_start_wave()
	if not _pending.is_empty() and _spawn_timer <= EPS:
		creatures.spawn(_pending.pop_front())
		_spawn_timer = config.spawn_interval
	if state == State.RUNNING and current_wave == total_waves() and _pending.is_empty() and creatures.creatures.is_empty():
		state = State.FINAL_WINDOW
		timer = config.final_window
	if state == State.FINAL_WINDOW and timer <= EPS:
		_finish()


func _start_wave() -> void:
	# Sobras da onda anterior (se o intervalo for muito curto) continuam na fila.
	_pending.append_array(Array(config.composition(current_wave)))
	current_wave += 1
	state = State.RUNNING
	_spawn_timer = 0.0
	timer = config.wave_interval if current_wave < total_waves() else 0.0
	wave_started.emit(current_wave)


func _finish() -> void:
	state = State.FINISHED
	timer = 0.0
	# Só os lotes que terminaram de subir contam.
	medal = 0 if theft_limit_reached() else config.medal_for(construction.ship_stock)
	finished.emit(medal)
