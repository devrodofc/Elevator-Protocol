extends SceneTree
## Dia 2, Marta ensanguentada ("é ketchup!"): no apagão a faixa musica_marta_sangrenta entra com fade
## curto (cortando a anterior) e, até o fim da cena, nenhum SFX/batimento toca (só UI e o blip da fala).
## Antes do apagão tudo continua como estava. Testa estado:
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/marta_sangrenta_music_test.gd

const RECEPTION := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY2 := "res://src/gameplay/schedules/campaign/campaign_day2.tres"
const KETCHUP := "res://sounds/sfx/MartaSubsoloKetchup.mp3"

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(240).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


## Ids de efeito que tocaram desde `from` (copia de sfx_count), exceto o blip G01.
func _fired_since(from: Dictionary) -> Array:
	var fired := []
	for id: StringName in audio.sfx_count:
		if id != &"G01" and int(audio.sfx_count[id]) > int(from.get(id, 0)):
			fired.append(id)
	return fired


func _players_playing() -> int:
	var playing := 0
	for player: AudioStreamPlayer in audio._sfx + audio._game_sfx:
		if player.playing:
			playing += 1
	return playing


func _run() -> void:
	audio = root.get_node("Audio")
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	root.get_node("CampaignState").reset()
	presenter.dia_em_andamento = load(DAY2)
	change_scene_to_file(RECEPTION)
	await scene_changed
	var scene := current_scene
	var director = scene.director
	await _frames(30)

	# Catálogo: a faixa nova existe, é a mesma do arquivo e toca uma vez só.
	check(audio.TRACKS.get(audio.TRACK_MARTA_SANGRENTA) == "res://sounds/music/musica_marta_sangrenta.wav",
		"faixa no catálogo")
	check(ResourceLoader.exists(audio.TRACKS[audio.TRACK_MARTA_SANGRENTA]), "arquivo importado")
	check(audio.TRACK_MARTA_SANGRENTA in audio.TRACKS_ONE_SHOT, "faixa de toque único (termina em silêncio)")

	# ANTES do apagão: nada muda. Efeitos, batimento e a faixa do dia seguem normais.
	audio.play_track(audio.TRACK_DIA1E2)
	check(not audio.sfx_silenced, "antes do apagão: sem silêncio de cena")
	var before: Dictionary = audio.sfx_count.duplicate()
	audio.play_id(&"C02")
	audio.play_sfx(audio.ERRO)
	director.heartbeat_enabled = true
	director.marta_heart = 0.8
	await _frames(120)
	check(int(audio.sfx_count.get(&"C02", 0)) > int(before.get(&"C02", 0)), "antes do apagão: C02 toca")
	check(int(audio.sfx_count.get(&"C05", 0)) > int(before.get(&"C05", 0)), "antes do apagão: batimento toca")
	check(audio.current_track() == audio.TRACK_DIA1E2, "antes do apagão: faixa do dia")
	director.heartbeat_enabled = false
	director.marta_heart = 0.0

	# O apagão do Dia 2 (a mesma chamada de _run_conclusion, com o som do subsolo da agenda).
	var ketchup: AudioStream = load(KETCHUP)
	var result := []
	var blackout := func() -> void:
		result.append(await scene.effects.apagar_luzes(0.3, ketchup))
	blackout.call()
	var started := false
	for i in 900:
		await physics_frame
		if audio.sfx_silenced:
			started = true
			break
	check(started, "o apagão liga o silêncio de cena")
	check(audio.current_track() == audio.TRACK_MARTA_SANGRENTA, "no apagão a faixa nova é a atual")
	check(audio._music.playing and audio._music.stream.get_length() > 26.0, "a faixa nova está tocando (26,5 s)")
	check(not audio.is_music_stopping(), "faixa nova não está sumindo")
	# Fade-in curto (0,3 s) e sem fade-out da anterior pendente.
	await _frames(12)
	check(audio._music.volume_db > audio.MUSIC_SILENT_DB + 10.0, "fade-in rápido: já audível em 0,2 s")
	await _frames(24)
	check(is_equal_approx(audio._music.volume_db, audio.MUSIC_VOLUME_DB), "volume pleno em ~0,6 s (fade 0,3 s)")
	check(audio.CUT_FADE_IN < audio.FADE_IN, "fade de entrada menor que o padrão")

	# Do apagão ao fim da cena: nenhum SFX, só UI e o blip.
	var marker: Dictionary = audio.sfx_count.duplicate()
	director.heartbeat_enabled = true
	director.marta_heart = 0.9
	director.event_heart = 0.9
	director.flicker(0.5, 0.9)
	director.ambience.crackle(1.2)
	director.ambience.thump(1.0)
	director.ambience.knock()
	audio.play_id(&"C02")
	audio.play_id(&"C07")
	audio.play_sfx(audio.CHEGOU_ELEVADOR, 0.0, 0.7)
	audio.play_sfx(audio.ERRO)
	audio.play_id_at(&"B01", scene.get_node("RoomViewport/Room/Elevators/Elevator03"))
	audio.start_sfx_loop(&"teste_silencio", &"C01_HUM", scene)
	await _frames(240)
	check(_fired_since(marker).is_empty(), "no escuro: nenhum SFX disparado (%s)" % [_fired_since(marker)])
	check(_players_playing() == 0, "no escuro: nenhum player de efeito tocando")
	check(not audio.is_sfx_loop_playing(&"teste_silencio"), "no escuro: nenhum loop")
	check(director.ambience._scene_silenced, "no escuro: o gerador do ambiente também cala")
	check(audio.current_track() == audio.TRACK_MARTA_SANGRENTA, "no escuro: a faixa nova continua")
	# Interface continua: cliques ui=true e o blip do diálogo (player próprio, fora do Audio).
	var ui_before := int(audio.sfx_count.get(&"F02", 0))
	audio.play_id(&"F02", 0.0, 1.0, true)
	check(int(audio.sfx_count.get(&"F02", 0)) == ui_before + 1, "no escuro: clique de interface toca")
	check(audio.sfx_stream(&"G01") != null, "no escuro: blip da fala disponível")
	for i in 900:
		if not result.is_empty():
			break
		await physics_frame
	check(not result.is_empty() and result[0] != null, "a coreografia do apagão termina (ColorRect devolvido)")

	# Ao sair da cena, o silêncio é desfeito; a música seguinte volta com os fades normais.
	await _frames(5)
	scene.queue_free()
	await _frames(5)
	check(not audio.sfx_silenced, "ao sair da cena: efeitos voltam")
	var after: Dictionary = audio.sfx_count.duplicate()
	audio.play_id(&"C02")
	check(int(audio.sfx_count.get(&"C02", 0)) > int(after.get(&"C02", 0)), "depois da cena: C02 toca de novo")
	audio.play_track(audio.TRACK_DIA3E4)
	check(audio.current_track() == audio.TRACK_DIA3E4 and audio.is_music_fading(), "faixa seguinte entra com fade normal")

	print("MARTA_SANGRENTA_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
