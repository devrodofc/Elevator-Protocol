extends SceneTree
## Primeira faixa da sessão (intro): sem faixa anterior toca no primeiro frame útil, com fade-in
## curto (FIRST_FADE_IN); as trocas seguintes mantêm FADE_OUT 1,5 s e FADE_IN 2,0 s. Testa estado:
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/music_first_track_test.gd

const AudioScript := preload("res://autoload/audio/audio.gd")

var checks := 0
var failures := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _frames(seconds: float) -> void:
	for i in ceili(seconds * 60.0) + 6:
		await process_frame


func _run() -> void:
	var audio: Node = AudioScript.new()
	root.add_child(audio)
	await process_frame
	check(AudioScript.FIRST_FADE_IN < AudioScript.FADE_IN, "fade-in da primeira faixa é mais curto")
	check(is_equal_approx(AudioScript.FADE_OUT, 1.5) and is_equal_approx(AudioScript.FADE_IN, 2.0),
		"FADE_OUT e FADE_IN das trocas normais intactos")
	# Primeira faixa: sem espera de fade-out, toca já na chamada.
	audio.play_track(AudioScript.TRACK_MENU)
	check(audio._music.playing and audio._music.stream != null, "intro toca na própria chamada")
	check(audio.current_track() == AudioScript.TRACK_MENU, "faixa do menu pedida")
	await process_frame
	await process_frame
	await _frames(AudioScript.FIRST_FADE_IN)
	check(not audio.is_music_fading(), "fade-in curto já terminou")
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB),
		"volume alvo depois de FIRST_FADE_IN")
	# Troca normal: fade-out da atual e fade-in da nova continuam os de sempre.
	var old: AudioStream = audio._music.stream
	audio.play_track(AudioScript.TRACK_PROLOGO)
	await _frames(AudioScript.FADE_OUT * 0.5)
	check(audio._music.stream == old and audio.is_music_fading(), "troca ainda no fade-out de 1,5 s")
	await _frames(AudioScript.FADE_OUT * 0.5 + 0.1)
	check(audio._music.stream != old, "nova faixa entra depois do fade-out")
	await _frames(AudioScript.FIRST_FADE_IN + 0.2)
	check(audio.is_music_fading(), "fade-in da troca segue longo (2,0 s)")
	await _frames(AudioScript.FADE_IN)
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB), "troca chega ao alvo")
	# Parar e pedir de novo não volta ao fade curto: só a primeira da sessão.
	audio.stop_music()
	audio.play_track(AudioScript.TRACK_CREDITOS)
	await _frames(AudioScript.FIRST_FADE_IN + 0.2)
	check(audio.is_music_fading(), "depois da primeira, fade-in normal")
	audio.stop_music()
	audio.queue_free()
	await process_frame
	print("MUSIC_FIRST_TRACK_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
