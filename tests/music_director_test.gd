extends SceneTree
## Música do jogo (autoload Audio): mapa de faixas por contexto, fades, loop, perseguição a 19 s,
## nenhuma referência às faixas antigas e arquivo ausente sem erro. Testa estado, não som:
## godot --headless --fixed-fps 60 --path . -s res://tests/music_director_test.gd

const AudioScript := preload("res://autoload/audio/audio.gd")
const OLD_NAMES: Array[String] = [
	"music_gameplay", "music_reverse", "music_menu.wav", "MUSICA_GAMEPLAY", "MUSICA_ERRADA",
	"musica_inicio_2", "musica_subsolo_1",
]
const SCAN_DIRS: Array[String] = ["res://src", "res://autoload", "res://sounds", "res://tests"]
const SELF_PATH := "res://tests/music_director_test.gd"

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
	_track_map()
	_loops()
	await _fade_in_from_silence()
	await _same_track_does_not_restart()
	await _switch_without_overlap()
	await _end_of_day_fade()
	await _reverse_fade_out()
	await _chase_offset()
	await _menu_facade_and_credits()
	await _missing_file()
	_no_old_references()
	audio.stop_music()
	await process_frame
	print("MUSIC_DIRECTOR_RESULT checks=%d failures=%d" % [checks, failures])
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


func _track_map() -> void:
	var expected := {
		AudioScript.TRACK_MENU: "res://sounds/music/musica_inicio_1.wav",
		AudioScript.TRACK_CREDITOS: "res://sounds/music/musica_creditos_1.wav",
		AudioScript.TRACK_PROLOGO: "res://sounds/music/musica_prologo_1.wav",
		AudioScript.TRACK_DIA1E2: "res://sounds/music/musica_dia1e2_1.wav",
		AudioScript.TRACK_DIA3E4: "res://sounds/music/musica_dia3e4_1.wav",
		AudioScript.TRACK_DIA5: "res://sounds/music/musica_dia5_1.wav",
		AudioScript.TRACK_SUBSOLO: "res://sounds/music/musica_subsolo_2.mp3",
		AudioScript.TRACK_PERSEGUICAO: "res://sounds/music/musica_perseguicao_1.mp3",
		AudioScript.TRACK_MARTA_SANGRENTA: "res://sounds/music/musica_marta_sangrenta.wav",
	}
	check(AudioScript.TRACKS == expected, "mapa de faixas por contexto (inclui créditos)")
	for track in expected:
		check(ResourceLoader.exists(expected[track]), "arquivo da faixa existe: %s" % track)
	check(AudioScript.TRACK_CREDITOS != AudioScript.TRACK_MENU
		and expected[AudioScript.TRACK_CREDITOS] != expected[AudioScript.TRACK_MENU],
		"créditos com música própria, não a do menu")
	check(AudioScript.track_for_day(1) == AudioScript.TRACK_DIA1E2, "Dia 1 -> dias 1 e 2")
	check(AudioScript.track_for_day(2) == AudioScript.TRACK_DIA1E2, "Dia 2 -> dias 1 e 2")
	check(AudioScript.track_for_day(3) == AudioScript.TRACK_DIA3E4, "Dia 3 -> dias 3 e 4")
	check(AudioScript.track_for_day(4) == AudioScript.TRACK_DIA3E4, "Dia 4 -> dias 3 e 4")
	check(AudioScript.track_for_day(5) == AudioScript.TRACK_DIA5, "Dia 5 -> dia 5")
	check(is_equal_approx(AudioScript.FADE_OUT, 1.5) and is_equal_approx(AudioScript.FADE_IN, 2.0),
		"FADE_OUT 1,5 s e FADE_IN 2,0 s")
	check(AudioScript.TRACK_START.get(AudioScript.TRACK_PERSEGUICAO, 0.0) == 19.0,
		"perseguição começa em 19 s")
	check(audio._music.bus == &"Music", "player de música no bus Music")


func _loops() -> void:
	for track in AudioScript.TRACKS:
		var stream: AudioStream = audio._stream_for(track)
		check(stream != null, "faixa carrega: %s" % track)
		if track in AudioScript.TRACKS_ONE_SHOT:
			# Toca uma vez só: o arquivo termina em silêncio (apagão do Dia 2), sem loop de propósito.
			check(stream is AudioStreamWAV and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"faixa de toque único sem loop: %s" % track)
		elif stream is AudioStreamWAV:
			check(stream.loop_mode != AudioStreamWAV.LOOP_DISABLED, "WAV em loop: %s" % track)
		elif stream is AudioStreamMP3:
			check(stream.loop, "MP3 em loop: %s" % track)
	var chase: AudioStreamMP3 = audio._stream_for(AudioScript.TRACK_PERSEGUICAO)
	check(chase != null and is_equal_approx(chase.loop_offset, 19.0),
		"loop da perseguição volta a 19 s")
	var basement: AudioStreamMP3 = audio._stream_for(AudioScript.TRACK_SUBSOLO)
	check(basement != null and is_zero_approx(basement.loop_offset), "loop do subsolo volta a 0 s")


func _fade_in_from_silence() -> void:
	audio.stop_music()
	audio.play_track(AudioScript.TRACK_MENU)
	check(audio.current_track() == AudioScript.TRACK_MENU and audio._music.playing,
		"menu toca na hora")
	check(audio._music.volume_db < AudioScript.MUSIC_VOLUME_DB - 20.0,
		"menu começa em silêncio (fade-in)")
	check(audio.is_music_fading(), "fade-in em andamento")
	await _frames(AudioScript.FADE_IN)
	check(not audio.is_music_fading(), "fade-in termina")
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB), "volume alvo único")


func _same_track_does_not_restart() -> void:
	var stream: AudioStream = audio._music.stream
	audio.play_track(AudioScript.TRACK_MENU)
	check(audio._music.stream == stream and not audio.is_music_fading(), "mesma faixa: nada muda")
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB),
		"mesma faixa: volume mantido")


func _switch_without_overlap() -> void:
	var old: AudioStream = audio._music.stream
	audio.play_track(AudioScript.TRACK_PROLOGO)
	check(audio.current_track() == AudioScript.TRACK_PROLOGO, "troca pede a faixa nova")
	check(audio._music.stream == old, "a antiga continua durante o fade-out")
	var max_on := 0
	for i in ceili(AudioScript.FADE_OUT * 60.0) + 6:
		await process_frame
		max_on = maxi(max_on, _music_players_on())
	check(max_on == 1, "nunca duas faixas ao mesmo tempo")
	check(audio._music.stream == audio._stream_for(AudioScript.TRACK_PROLOGO),
		"depois do fade-out, a nova")
	check(audio._music.volume_db < AudioScript.MUSIC_VOLUME_DB, "nova faixa entrando em fade-in")
	await _frames(AudioScript.FADE_IN)
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB),
		"nova faixa no volume alvo")


## Fim do dia: fade-out antes do relatório; dia seguinte: fade-in da faixa do dia, do começo.
func _end_of_day_fade() -> void:
	audio.stop_music()
	audio.play_track(AudioScript.track_for_day(1))
	await _frames(AudioScript.FADE_IN)
	audio.fade_out_music()
	check(audio.is_music_stopping() and audio.is_music_fading(), "fim do dia: fade-out em andamento")
	audio.fade_out_music()
	check(audio.is_music_stopping(), "pedir de novo não reinicia o fade-out")
	await _frames(AudioScript.FADE_OUT)
	check(not audio._music.playing and audio.current_track() == &"", "relatório em silêncio")
	audio.play_track(AudioScript.track_for_day(2))
	check(audio.current_track() == AudioScript.TRACK_DIA1E2 and audio._music.playing,
		"Dia 2 começa a faixa")
	check(audio._music.volume_db < AudioScript.MUSIC_VOLUME_DB - 20.0, "Dia 2 começa em fade-in")
	await _frames(AudioScript.FADE_IN)
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB), "Dia 2 no volume alvo")


## Reinício do dia durante o fade-out: a mesma faixa volta sem reiniciar e sem duplicar.
func _reverse_fade_out() -> void:
	audio.fade_out_music()
	await _frames(0.5)
	var position: float = audio._music.get_playback_position()
	audio.play_track(AudioScript.TRACK_DIA1E2)
	check(not audio.is_music_stopping() and audio._music.playing,
		"mesma faixa pedida no fade-out: continua")
	check(audio._music.get_playback_position() >= position, "e não volta ao começo")
	await _frames(AudioScript.FADE_IN)
	check(is_equal_approx(audio._music.volume_db, AudioScript.MUSIC_VOLUME_DB),
		"e volta ao volume alvo")
	check(_music_players_on() == 1, "uma faixa só depois do reinício")


func _chase_offset() -> void:
	audio.stop_music()
	audio.play_track(AudioScript.TRACK_PERSEGUICAO)
	check(audio.current_track() == AudioScript.TRACK_PERSEGUICAO, "perseguição ativa")
	check(audio._music.get_playback_position() >= 19.0 - 0.05, "perseguição começa em 19 s")
	audio.fade_out_music()
	await _frames(AudioScript.FADE_OUT)
	check(not audio._music.playing and audio.current_track() == &"", "fim da perseguição: silêncio")
	# Slot de cena (tension_music) substitui o arquivo, pelo mesmo caminho de fades.
	var custom: AudioStream = audio._stream_for(AudioScript.TRACK_SUBSOLO)
	audio.play_track(AudioScript.TRACK_PERSEGUICAO, custom)
	check(audio._music.stream == custom, "tension_music preenchido substitui a faixa")
	audio.stop_music()


func _menu_facade_and_credits() -> void:
	var menu: AudioStreamPlayer = root.get_node("MusicMenu")
	check(menu.stream == null, "MusicMenu sem stream próprio")
	menu.play_if_stopped()
	check(audio.current_track() == AudioScript.TRACK_MENU, "MusicMenu pede a faixa do menu")
	await _frames(AudioScript.FADE_IN)
	audio.play_track(AudioScript.TRACK_CREDITOS)
	await _frames(AudioScript.FADE_OUT)
	check(audio._music.stream == audio._stream_for(AudioScript.TRACK_CREDITOS),
		"créditos: musica_creditos_1")
	menu.stop_music()
	check(not audio.is_music_stopping(), "MusicMenu.stop_music não mexe em outra faixa")
	audio.play_track(AudioScript.TRACK_MENU)
	check(audio.current_track() == AudioScript.TRACK_MENU, "saindo dos créditos: volta a do menu")
	await _frames(AudioScript.FADE_OUT + AudioScript.FADE_IN)
	check(audio._music.stream == audio._stream_for(AudioScript.TRACK_MENU), "menu depois dos créditos")
	check(not menu.playing and _music_players_on() == 1, "uma música só (o MusicMenu nunca toca)")
	menu.stop_music()
	check(audio.is_music_stopping(), "MusicMenu.stop_music some com a do menu")
	audio.stop_music()


func _missing_file() -> void:
	var fake := &"faixa_ausente"
	audio.tracks[fake] = "res://sounds/music/nao_existe_musica.wav"
	audio.stop_music()
	audio.play_track(fake)
	check(not audio._music.playing and audio.current_track() == &"", "arquivo ausente: silêncio")
	audio.play_track(AudioScript.TRACK_MENU)
	audio.play_track(fake)
	check(audio.is_music_stopping() or not audio._music.playing, "ausente com música tocando: some")
	await _frames(AudioScript.FADE_OUT)
	check(not audio._music.playing, "ausente: silêncio depois do fade")
	audio.tracks.erase(fake)


func _no_old_references() -> void:
	var files: Array[String] = ["res://project.godot"]
	for dir in SCAN_DIRS:
		_collect(dir, files)
	var hits: Array[String] = []
	for path in files:
		if path == SELF_PATH:
			continue
		var text := FileAccess.get_file_as_string(path)
		for name in OLD_NAMES:
			if text.contains(name):
				hits.append("%s: %s" % [path, name])
	check(files.size() > 50, "varredura encontrou os scripts (%d)" % files.size())
	check(hits.is_empty(), "nenhuma referência às faixas antigas: %s" % [hits])


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
	for file in dir.get_files():
		if file.get_extension() in ["gd", "tscn", "tres"]:
			out.append(dir_path.path_join(file))
