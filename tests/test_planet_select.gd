extends SceneTree
## Tela de seleção de planeta: é a cena inicial e só Veridia pode ser escolhida.

var _checks := 0
var _failures := 0


func _initialize() -> void:
	GameAudio.save_path = "user://audio_test.cfg"
	DirAccess.remove_absolute(GameAudio.save_path)
	_run.call_deferred()


func _run() -> void:
	_check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/menu/planet_select.tscn", "o jogo abre na seleção de planeta")
	var screen: Control = load("res://scenes/menu/planet_select.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	_check(screen.buttons.size() == 10, "10 planetas")
	_check(not screen.buttons[0].disabled, "Veridia disponível")
	_check(screen.buttons.slice(1).all(func(b: Button) -> bool: return b.disabled), "demais planetas desabilitados")
	_check(screen.audio.music.stream != null and screen.audio.music_on, "música ambiente carregada")
	var card: SciFiPanel = screen.cards[1]
	card.mouse_entered.emit()
	await create_timer(0.3).timeout
	_check(card.scale.is_equal_approx(Vector2.ONE * 1.025) and is_equal_approx(card.glow_strength, 1.2), "card cresce e acende com o mouse")
	card.mouse_exited.emit()
	await create_timer(0.3).timeout
	_check(card.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(card.glow_strength, 0.4), "card volta ao normal")
	var glow: float = screen.cards[0].glow_strength
	await create_timer(0.3).timeout
	_check(not is_equal_approx(glow, screen.cards[0].glow_strength), "card escolhido pulsa")
	screen.select(3)
	_check(screen.audio.last_played == "locked" and not screen._leaving, "planeta bloqueado só toca a recusa")
	screen.select(0)
	_check(screen.audio.last_played == "select" and screen._leaving, "Veridia toca a seleção")
	await create_timer(1.0).timeout
	_check(current_scene != null and current_scene.scene_file_path == "res://scenes/main/main.tscn", "abre a fase")
	_check(root.content_scale_size == Vector2i(1280, 720), "a fase volta à resolução normal")
	var phase := current_scene
	var hud: HudPanels = phase.get_node("Hud/HudPanels")
	var game: GameLayer = phase.get_node("Game")
	await process_frame
	_check(not hud._planets_button.visible, "botão Planetas fica escondido fora da pausa")
	game.toggle_pause()
	_check(hud._planets_button.visible, "botão Planetas aparece na pausa")
	hud._planets_button.pressed.emit()
	for i in 3:
		await process_frame
	_check(current_scene != null and current_scene.scene_file_path == GameLayer.PLANETS_SCENE, "volta à seleção")
	_check(Engine.time_scale == 1.0, "o tempo volta a correr")
	print("Verificações: %d | Falhas: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FALHOU: " + message)
