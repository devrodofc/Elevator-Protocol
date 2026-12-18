extends Node
## Áudio global (autoload "Audio"): música do jogo (bus Music) e efeitos sonoros (bus SFX).
##   Audio.play_sfx(Audio.SUCESSO)
##   Audio.play_track(Audio.TRACK_MENU)   # fade-out da atual, fade-in da nova; a mesma não reinicia
##   Audio.fade_out_music()                # some em FADE_OUT e para
##   Audio.start_loop(Audio.DIGITANDO) / Audio.stop_loop()
## Toda a música passa por um único player: nunca duas faixas ao mesmo tempo. O MusicMenu é só uma
## fachada que chama play_track(TRACK_MENU) e fade_out_music().
##
## Volumes: ao abrir o jogo, os buses começam em DEFAULT_BUS_PERCENT (o que os sliders das opções
## mostram; Music = 50%). Os *_VOLUME_DB abaixo são em dB (não em %) e equilibram os arquivos entre si.

const BOTAO := preload("res://sounds/sfx/BotãoPressionado.mp3")
const CHEGOU_ELEVADOR := preload("res://sounds/sfx/chegou_elevador.mp3")
const DIGITANDO := preload("res://sounds/sfx/digitando.mp3")
const ERRO := preload("res://sounds/sfx/erro.mp3")
const SUCESSO := preload("res://sounds/sfx/sucess.mp3")
const PASSANDO_PAGINA := preload("res://sounds/sfx/passando_pagina.mp3")

## Faixas por contexto (roteiro de música). Carregadas sob demanda: arquivo ausente = silêncio + aviso.
const TRACK_MENU := &"menu"
const TRACK_CREDITOS := &"creditos"
const TRACK_PROLOGO := &"prologo"
const TRACK_DIA1E2 := &"dia1e2"
const TRACK_DIA3E4 := &"dia3e4"
const TRACK_DIA5 := &"dia5"
const TRACK_SUBSOLO := &"subsolo"
const TRACK_PERSEGUICAO := &"perseguicao"
const TRACKS := {
	TRACK_MENU: "res://sounds/music/musica_inicio_1.wav",
	TRACK_CREDITOS: "res://sounds/music/musica_creditos_1.wav",
	TRACK_PROLOGO: "res://sounds/music/musica_prologo_1.wav",
	TRACK_DIA1E2: "res://sounds/music/musica_dia1e2_1.wav",
	TRACK_DIA3E4: "res://sounds/music/musica_dia3e4_1.wav",
	TRACK_DIA5: "res://sounds/music/musica_dia5_1.wav",
	TRACK_SUBSOLO: "res://sounds/music/musica_subsolo_2.mp3",
	TRACK_PERSEGUICAO: "res://sounds/music/musica_perseguicao_1.mp3",
}
## Segundo do arquivo em que a faixa começa; nos MP3 o loop também volta a ele (loop_offset).
const TRACK_START := {TRACK_PERSEGUICAO: 19.0}
## Fades de música, em segundos: troca de faixa = fade-out da atual e depois fade-in da nova.
const FADE_OUT: float = 1.5
const FADE_IN: float = 2.0
## Volume de "silêncio" no começo e no fim dos fades.
const MUSIC_SILENT_DB: float = -60.0

## Volume inicial de cada bus, em % (0 a 100), igual aos sliders das opções.
## Geral e SFX: ganho = % x MAX_GAIN (50% = 0 dB). Música: ganho = % (50% = -6 dB).
const DEFAULT_BUS_PERCENT := {&"Master": 50.0, &"Music": 50.0, &"SFX": 50.0}
const MAX_GAIN: float = 2.0
const GAIN_BUSES: Array[StringName] = [&"Master", &"SFX"]
## Teto de saída do limitador do Master (default_bus_layout.tres).
const OUTPUT_CEILING_DB: float = -0.5

## Volumes de cada player, em dB (0 = volume do arquivo; não passar de ~+6).
## MUSIC_VOLUME_DB vale para todas as faixas (o mesmo -6 dB que o menu antigo usava).
const MUSIC_VOLUME_DB: float = -6.0
const SFX_VOLUME_DB: float = 2.2
const LOOP_VOLUME_DB: float = 2.2
## Chegada comum do elevador: 50% da amplitude (-6 dB). Quando é a Marta: volume normal e mais grave.
const ELEVADOR_VOLUME_DB: float = -6.0
const ELEVADOR_MARTA_PITCH: float = 0.7
## Quantos efeitos podem tocar ao mesmo tempo
const SFX_VOICES: int = 6

var _music: AudioStreamPlayer
var _loop: AudioStreamPlayer
var _sfx: Array[AudioStreamPlayer] = []
var _next_sfx: int = 0
var _music_fade: Tween
## Caminho de cada faixa (cópia de TRACKS; os testes trocam por arquivos ausentes).
var tracks: Dictionary = TRACKS.duplicate()
## Faixa atual, ou aquela para a qual a troca está indo. Vazia = sem música.
var _track: StringName = &""
## A faixa atual está sumindo (fade_out_music) e vai parar.
var _stopping: bool = false
var _streams: Dictionary = {}


func _ready() -> void:
	# Continua tocando com o jogo pausado (menu de pause)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# O MP3 do "digitando" foi importado sem loop
	var typing: AudioStreamMP3 = DIGITANDO
	typing.loop = true
	_apply_default_volumes()
	_music = _new_player(&"Music", MUSIC_VOLUME_DB)
	_music.name = "Music"
	_loop = _new_player(&"SFX", LOOP_VOLUME_DB)
	for i in SFX_VOICES:
		_sfx.append(_new_player(&"SFX", SFX_VOLUME_DB))


## volume_db é somado ao volume padrão dos efeitos; pitch < 1 deixa o som mais grave (e mais lento).
func play_sfx(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var player: AudioStreamPlayer = _sfx[_next_sfx]
	_next_sfx = (_next_sfx + 1) % _sfx.size()
	player.stream = stream
	player.volume_db = SFX_VOLUME_DB + volume_db
	player.pitch_scale = pitch
	player.play()


## Faixa do dia na recepção: 1 e 2, 3 e 4, e o 5.
static func track_for_day(day: int) -> StringName:
	if day >= 5:
		return TRACK_DIA5
	return TRACK_DIA3E4 if day >= 3 else TRACK_DIA1E2


func current_track() -> StringName:
	return _track


## Há um fade de música em andamento.
func is_music_fading() -> bool:
	return _music_fade != null and _music_fade.is_valid() and _music_fade.is_running()


func is_music_stopping() -> bool:
	return _stopping


## Toca a faixa do contexto. A mesma faixa não reinicia (se estava sumindo, volta ao volume);
## outra faixa entra depois do fade-out da atual. `override` troca o arquivo (slot de cena).
func play_track(track: StringName, override: AudioStream = null) -> void:
	var stream: AudioStream = override if override else _stream_for(track)
	if stream == null:
		fade_out_music()
		return
	if track == _track and _music.stream == stream:
		if not _stopping:
			return
		# Pediram de novo a faixa que estava sumindo: volta sem reiniciar.
		_stopping = false
		_kill_music_fade()
		_music_fade = create_tween()
		_music_fade.tween_property(_music, "volume_db", MUSIC_VOLUME_DB, FADE_IN)
		return
	var was_playing := _music.playing
	_kill_music_fade()
	_track = track
	_stopping = false
	var offset: float = TRACK_START.get(track, 0.0)
	_music_fade = create_tween()
	if was_playing:
		_music_fade.tween_property(_music, "volume_db", MUSIC_SILENT_DB, FADE_OUT)
		_music_fade.tween_callback(_start_stream.bind(stream, offset))
	else:
		_start_stream(stream, offset)
	_music_fade.tween_property(_music, "volume_db", MUSIC_VOLUME_DB, FADE_IN)


## Para na hora, sem fade (troca de cena forçada, testes).
func stop_music() -> void:
	_kill_music_fade()
	_music.stop()
	_music.stream = null
	_music.volume_db = MUSIC_VOLUME_DB
	_track = &""
	_stopping = false


## Abaixa a música até sumir e para. Repetir durante o fade não o reinicia.
func fade_out_music(seconds: float = FADE_OUT) -> void:
	if _stopping:
		return
	if not _music.playing:
		# Troca pendente (ou nada tocando): nada para sumir, então fica em silêncio.
		stop_music()
		return
	_kill_music_fade()
	_stopping = true
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", MUSIC_SILENT_DB, seconds).set_ease(Tween.EASE_IN)
	_music_fade.tween_callback(stop_music)


func _start_stream(stream: AudioStream, offset: float) -> void:
	_music.stop()
	_music.stream = stream
	_music.volume_db = MUSIC_SILENT_DB
	_music.play(offset)


func _kill_music_fade() -> void:
	if _music_fade:
		_music_fade.kill()
		_music_fade = null


## Carrega a faixa uma vez e liga o loop. Ausente ou inválida: aviso e null (silêncio).
func _stream_for(track: StringName) -> AudioStream:
	if _streams.has(track):
		return _streams[track]
	var path: String = tracks.get(track, "")
	var stream: AudioStream = null
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("Música ausente (%s): %s" % [track, path])
	else:
		stream = load(path) as AudioStream
		if stream == null:
			push_warning("Música não carregou (%s): %s" % [track, path])
	if stream is AudioStreamMP3 or stream is AudioStreamOggVorbis:
		stream.loop = true
		stream.loop_offset = TRACK_START.get(track, 0.0)
	elif stream is AudioStreamWAV and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		push_warning("Música sem loop na importação (%s): %s" % [track, path])
	if stream:
		_streams[track] = stream
	return stream


func start_loop(stream: AudioStream) -> void:
	if _loop.stream == stream and _loop.playing:
		return
	_loop.stream = stream
	_loop.play()


func stop_loop() -> void:
	_loop.stop()


## Só na abertura do jogo: depois quem manda são os sliders das opções (o volume não é salvo).
func _apply_default_volumes() -> void:
	for bus_name in DEFAULT_BUS_PERCENT:
		var bus: int = AudioServer.get_bus_index(bus_name)
		if bus == -1:
			push_warning("Bus de áudio não encontrado: " + bus_name)
			continue
		set_bus_percent(bus_name, DEFAULT_BUS_PERCENT[bus_name])


## Valor do slider (0 a 100) correspondente ao volume atual do bus.
static func bus_percent(bus_name: StringName) -> float:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus == -1 or AudioServer.is_bus_mute(bus):
		return 0.0
	var max_gain := MAX_GAIN if bus_name in GAIN_BUSES else 1.0
	return clampf(AudioServer.get_bus_volume_linear(bus) / max_gain * 100.0, 0.0, 100.0)


## Aplica o valor do slider (0 a 100) ao bus. 0 silencia.
static func set_bus_percent(bus_name: StringName, percent: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus == -1:
		push_warning("Bus de áudio não encontrado: " + bus_name)
		return
	AudioServer.set_bus_mute(bus, percent <= 0.0)
	if percent <= 0.0:
		return
	var max_gain := MAX_GAIN if bus_name in GAIN_BUSES else 1.0
	AudioServer.set_bus_volume_linear(bus, percent / 100.0 * max_gain)
	if bus_name == &"Master":
		_update_master_ceiling(bus)


## O volume do bus é aplicado depois dos efeitos dele: o teto desconta o ganho do Geral.
static func _update_master_ceiling(bus: int) -> void:
	for index in AudioServer.get_bus_effect_count(bus):
		var limiter := AudioServer.get_bus_effect(bus, index) as AudioEffectHardLimiter
		if limiter:
			limiter.ceiling_db = minf(0.0, OUTPUT_CEILING_DB - AudioServer.get_bus_volume_db(bus))


func _new_player(bus: StringName, volume_db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	player.volume_db = volume_db
	add_child(player)
	return player
