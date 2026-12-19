extends SceneTree
## Música do Dia 5 por cena (autoload Audio), pelas cenas reais: recepção, Subsolo, perseguição,
## epílogo na recepção com Godofredo e relatório final. Testa estado, não som:
## godot --headless --fixed-fps 60 --path . -s res://tests/day5_music_test.gd

const AudioScript := preload("res://autoload/audio/audio.gd")
const RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const EPILOGUE := "res://src/gameplay/day5/scenes/day5_epilogue.tscn"
const REPORT := "res://src/gameplay/day5/scenes/day5_report.tscn"
const CREDITS := "res://src/ui/menus/scenes/credits_roll.tscn"

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	audio = root.get_node("Audio")
	audio.stop_music()
	await _reception()
	await _subsolo_and_chase()
	await _epilogue_and_report()
	audio.stop_music()
	await process_frame
	print("DAY5_MUSIC_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(seconds: float) -> void:
	for i in ceili(seconds * 60.0) + 6:
		await process_frame


func _music_players_on() -> int:
	var count := 0
	for player: AudioStreamPlayer in root.find_children("*", "AudioStreamPlayer", true, false):
		if player.playing and player.bus == &"Music":
			count += 1
	return count


## Espera `seconds` medindo o máximo de faixas tocando juntas.
func _max_on(seconds: float) -> int:
	var max_on := 0
	for i in ceili(seconds * 60.0) + 6:
		await process_frame
		max_on = maxi(max_on, _music_players_on())
	return max_on


func _open(path: String) -> Node:
	var scene: Node = load(path).instantiate()
	if "navigate" in scene:
		scene.navigate = false
	root.add_child(scene)
	current_scene = scene
	return scene


func _close(scene: Node) -> void:
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame


func _reception() -> void:
	audio.play_track(AudioScript.TRACK_DIA3E4) # vindo do Dia 4
	await _frames(AudioScript.FADE_IN)
	var scene := _open(RECEPTION)
	check(audio.current_track() == AudioScript.TRACK_DIA5, "recepção do Dia 5 pede a dia5")
	check(await _max_on(AudioScript.FADE_OUT) == 1, "Dia 4 → recepção do Dia 5: uma faixa só")
	check(audio._music.stream == audio._stream_for(AudioScript.TRACK_DIA5), "dia5 tocando")
	await _frames(AudioScript.FADE_IN)
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB), "dia5 no volume")
	await _close(scene)


func _subsolo_and_chase() -> void:
	var scene := _open(DAY5)
	scene.get_node("Finale").navigate = false
	await _frames(0.2)
	scene._arrive()
	check(audio.current_track() == AudioScript.TRACK_SUBSOLO, "Subsolo continua com a sua faixa")
	check(await _max_on(AudioScript.FADE_OUT) == 1, "dia5 → Subsolo: uma faixa só")
	await _frames(AudioScript.FADE_IN)
	var chaser: Node = scene.chaser
	chaser.start()
	check(audio.current_track() == AudioScript.TRACK_PERSEGUICAO,
		"perseguição continua com a sua faixa")
	check(await _max_on(AudioScript.FADE_OUT) == 1, "Subsolo → perseguição: uma faixa só")
	await _frames(AudioScript.FADE_IN)
	chaser._finish(chaser.State.ESCAPED)
	check(audio.is_music_stopping(), "fim da perseguição: fade-out, como antes")
	await _close(scene)


func _epilogue_and_report() -> void:
	# O epílogo entra logo depois da fuga, ainda durante o fade-out da perseguição.
	var scene := _open(EPILOGUE)
	check(audio.current_track() == AudioScript.TRACK_DIA5,
		"recepção do Dia 5 com Godofredo (epílogo) pede a dia5")
	check(await _max_on(AudioScript.FADE_OUT) == 1, "perseguição → epílogo: uma faixa só")
	check(audio._music.playing and audio._music.stream == audio._stream_for(AudioScript.TRACK_DIA5),
		"epílogo com a dia5 tocando")
	check(audio._music.volume_db < AudioScript.MUSIC_VOLUME_DB, "dia5 entra em fade-in")
	await _frames(AudioScript.FADE_IN)
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB),
		"epílogo: dia5 no volume")
	var position: float = audio._music.get_playback_position()
	await _close(scene)

	scene = _open(REPORT)
	check(audio.current_track() == AudioScript.TRACK_DIA5, "relatório final pede a dia5")
	check(not audio.is_music_fading() and audio._music.get_playback_position() >= position,
		"epílogo → relatório: a dia5 segue sem reiniciar")
	await _close(scene)

	# Saída do Dia 5: os créditos trocam com fade, sem sobrepor.
	scene = _open(CREDITS)
	check(audio.current_track() == AudioScript.TRACK_CREDITOS, "créditos pedem a sua faixa")
	check(await _max_on(AudioScript.FADE_OUT) == 1, "relatório → créditos: uma faixa só")
	check(audio._music.stream == audio._stream_for(AudioScript.TRACK_CREDITOS),
		"depois do fade-out, a dos créditos")
	await _close(scene)

	# Sem epílogo antes (F6 no relatório): a dia5 entra do silêncio.
	audio.stop_music()
	scene = _open(REPORT)
	check(audio._music.playing and audio.current_track() == AudioScript.TRACK_DIA5,
		"relatório final sozinho: dia5 do silêncio")
	check(audio._music.volume_db < AudioScript.MUSIC_VOLUME_DB - 20.0, "e em fade-in")
	await _close(scene)
