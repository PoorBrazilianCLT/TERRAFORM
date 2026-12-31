## Música e efeitos sonoros. Só apresentação: apenas escuta os sinais do jogo.
## Os arquivos de art/audio são gerados por tools/audio/make_audio.py.
class_name GameAudio
extends Node

const SOUNDS: PackedStringArray = ["build", "build_done", "upgrade", "power_off", "power_on", "demolish",
	"alarm", "send", "medal_1", "medal_2", "medal_3", "defeat", "select", "locked"]
const MUSIC_DB := -12.0
const EFFECT_DB := -3.0
const VOICES := 6

## Arquivo da preferência de som. Os testes podem trocar.
static var save_path := "user://audio.cfg"

var music: AudioStreamPlayer
## Trilha em art/audio; definir antes de entrar na árvore.
var music_track := "music"
var music_on := true
var effects_on := true
## Último efeito pedido (usado nos testes).
var last_played := ""

var _voices: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	var file := ConfigFile.new()
	if file.load(save_path) == OK:
		music_on = bool(file.get_value("audio", "music", true))
		effects_on = bool(file.get_value("audio", "effects", true))
	for i in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = EFFECT_DB
		add_child(voice)
		_voices.append(voice)
	music = AudioStreamPlayer.new()
	music.volume_db = MUSIC_DB
	var stream := load("res://art/audio/%s.wav" % music_track) as AudioStreamWAV
	if stream != null:
		stream = stream.duplicate()
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
		music.stream = stream
	add_child(music)
	if music_on and music.stream != null:
		music.play()


func play(sound: String) -> void:
	last_played = sound
	if not effects_on or not SOUNDS.has(sound):
		return
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stream = load("res://art/audio/%s.wav" % sound)
	voice.play()


func stop_music() -> void:
	music.stop()


func toggle_music() -> void:
	music_on = not music_on
	if music_on:
		music.play()
	else:
		music.stop()
	_save()


func toggle_effects() -> void:
	effects_on = not effects_on
	_save()


func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("audio", "music", music_on)
	file.set_value("audio", "effects", effects_on)
	file.save(save_path)


## Liga os sons aos acontecimentos da construção.
func bind(construction: ConstructionLayer) -> void:
	var manager := construction.manager
	manager.construction_started.connect(func(_i): play("build"))
	manager.construction_finished.connect(func(_i): play("build_done"))
	manager.upgrade_started.connect(func(_i): play("upgrade"))
	manager.upgrade_finished.connect(func(_i): play("build_done"))
	manager.demolition_started.connect(func(_i): play("demolish"))
	manager.installation_shut_down.connect(func(_i): play("power_off"))
	manager.installation_restarted.connect(func(_i): play("power_on"))
	construction.power_toggled.connect(func(on: bool): play("power_on" if on else "power_off"))
	construction.batch_queued.connect(func(): play("send"))
