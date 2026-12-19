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
const TRACK_MARTA_SANGRENTA := &"marta_sangrenta"
const TRACKS := {
	TRACK_MENU: "res://sounds/music/musica_inicio_1.wav",
	TRACK_CREDITOS: "res://sounds/music/musica_creditos_1.wav",
	TRACK_PROLOGO: "res://sounds/music/musica_prologo_1.wav",
	TRACK_DIA1E2: "res://sounds/music/musica_dia1e2_1.wav",
	TRACK_DIA3E4: "res://sounds/music/musica_dia3e4_1.wav",
	TRACK_DIA5: "res://sounds/music/musica_dia5_1.wav",
	TRACK_SUBSOLO: "res://sounds/music/musica_subsolo_2.mp3",
	TRACK_PERSEGUICAO: "res://sounds/music/musica_perseguicao_1.mp3",
	TRACK_MARTA_SANGRENTA: "res://sounds/music/musica_marta_sangrenta.wav",
}
## Faixas que tocam uma vez só: o arquivo já termina em silêncio, sem loop (sem aviso na importação).
const TRACKS_ONE_SHOT: Array[StringName] = [TRACK_MARTA_SANGRENTA]
## Segundo do arquivo em que a faixa começa; nos MP3 o loop também volta a ele (loop_offset).
const TRACK_START := {TRACK_PERSEGUICAO: 19.0}
## Fades de música, em segundos: troca de faixa = fade-out da atual e depois fade-in da nova.
const FADE_OUT: float = 1.5
const FADE_IN: float = 2.0
## Fade-in só da primeira faixa da sessão (abrir o jogo): sem faixa anterior não há o que esperar.
const FIRST_FADE_IN: float = 0.3
## Fade-in de play_track_cut (entrada junto de um corte de cena, ex.: o apagão).
const CUT_FADE_IN: float = 0.3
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

## Efeitos por id (Sprint 45): catálogo em sfx_catalog.gd, todos no bus SFX (slider de efeitos).
##   Audio.play_id(&"A01")                       # jogo: pausa com a árvore
##   Audio.play_id(&"F02", 0.0, 1.0, true)       # interface: toca com o jogo pausado
##   Audio.play_id_at(&"B01", porta)              # 3D, filho do nó (some com a cena)
##   Audio.start_sfx_loop(&"passos", &"D02", dono) / Audio.stop_sfx_loop(&"passos")
const SfxCatalog := preload("res://autoload/audio/sfx_catalog.gd")
## Vozes dos efeitos de jogo (pausáveis) e de interface (sempre).
const GAME_SFX_VOICES: int = 8
const UI_SFX_VOICES: int = 3
## Fade curto no fim de um recorte e ao parar loops (evita estalo).
const CLIP_FADE: float = 0.06
## 3D: distância (m) de volume pleno, e máxima (0 = sem limite).
const SFX_3D_UNIT_SIZE: float = 6.0
const SFX_3D_MAX_DISTANCE: float = 40.0
## Sprint 45.6: interface. Nomes de botões de voltar/cancelar (F03), ações de navegação que fazem o
## foco soar e intervalos contra repetição.
const CANCEL_BUTTON_NAMES: PackedStringArray = [
	"back", "voltar", "no", "cancel", "cancelar", "confirmcancel",
]
const UI_NAVIGATION: Array[StringName] = [
	&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev",
]
const UI_HOVER_GAP_MSEC := 60
const UI_NAV_WINDOW_MSEC := 150

## Último efeito tocado por id (testes e diagnóstico): id -> {player, from, volume_db, pitch}.
var last_sfx: Dictionary = {}
## Contagem de disparos por id desde o início (testes: Game Over uma vez por captura etc.).
var sfx_count: Dictionary = {}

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
## Já tocou alguma faixa nesta sessão (a primeira entra com FIRST_FADE_IN).
var _music_started: bool = false
## Silêncio de cena: enquanto ligado, nenhum efeito de jogo toca (só interface `ui` e o blip do
## diálogo, que tem player próprio). Ligado por silence_sfx; a cena desliga ao entrar e ao sair.
var sfx_silenced: bool = false
## Efeitos 3D/filhos de cena em andamento (para cortá-los em silence_sfx).
var _scene_players: Array = []
var _streams: Dictionary = {}
var _game_sfx: Array[AudioStreamPlayer] = []
var _ui_sfx: Array[AudioStreamPlayer] = []
var _next_game_sfx: int = 0
var _next_ui_sfx: int = 0
## Recursos de efeito já carregados (caminho -> AudioStream) e última variação de cada id.
var _sfx_streams: Dictionary = {}
var _last_variation: Dictionary = {}
## Loops nomeados ativos: chave -> AudioStreamPlayer.
var _sfx_loops: Dictionary = {}
## Sprint 45.6: último hover (F01) e última navegação por teclado/controle (ms).
var _hover_msec: int = -1000
var _nav_msec: int = -1000


func _ready() -> void:
	# Continua tocando com o jogo pausado (menu de pause)
	process_mode = Node.PROCESS_MODE_ALWAYS
	# O MP3 do "digitando" foi importado sem loop
	var typing: AudioStreamMP3 = DIGITANDO
	typing.loop = true
	_apply_default_volumes()
	_preload_first_track()
	_music = _new_player(&"Music", MUSIC_VOLUME_DB)
	_music.name = "Music"
	_loop = _new_player(&"SFX", LOOP_VOLUME_DB)
	for i in SFX_VOICES:
		_sfx.append(_new_player(&"SFX", SFX_VOLUME_DB))
	for i in GAME_SFX_VOICES:
		var player := _new_player(&"SFX", 0.0)
		player.name = "GameSfx%d" % i
		# Efeitos do jogo param com o menu de pausa; os da interface (abaixo) não.
		player.process_mode = Node.PROCESS_MODE_PAUSABLE
		_game_sfx.append(player)
	for i in UI_SFX_VOICES:
		var player := _new_player(&"SFX", 0.0)
		player.name = "UiSfx%d" % i
		_ui_sfx.append(player)
	# Sprint 45.6: todo botão que entrar na árvore ganha hover (F01) e clique (F02/F03).
	get_tree().node_added.connect(_on_node_added)


## Navegação por teclado/controle: o foco que vier logo depois soa como hover.
func _input(event: InputEvent) -> void:
	for action: StringName in UI_NAVIGATION:
		if event.is_action_pressed(action, true):
			_nav_msec = Time.get_ticks_msec()
			return


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null:
		return
	button.mouse_entered.connect(_ui_hover.bind(button))
	button.focus_entered.connect(_ui_focus.bind(button))
	# button_down (não `pressed`): o pressed é contrato das cenas (botões desligados sem conexões).
	button.button_down.connect(_ui_pressed.bind(button))


func _ui_hover(button: BaseButton) -> void:
	if button.disabled or not button.is_visible_in_tree():
		return
	var now := Time.get_ticks_msec()
	if now - _hover_msec < UI_HOVER_GAP_MSEC:
		return
	_hover_msec = now
	play_id(&"F01", 0.0, 1.0, true)


## Foco vindo de grab_focus() (abrir um menu) não soa; só o que a navegação provocou.
func _ui_focus(button: BaseButton) -> void:
	if Time.get_ticks_msec() - _nav_msec <= UI_NAV_WINDOW_MSEC:
		_ui_hover(button)


## Voltar/Não/Cancelar = F03; o resto = F02. Meta `sfx_press` = false cala o clique (o efeito do
## próprio gesto já soa, ex.: Continuar do pause fecha o menu com F02).
func _ui_pressed(button: BaseButton) -> void:
	if not button.get_meta(&"sfx_press", true):
		return
	play_id(&"F03" if is_cancel_button(button) else &"F02", 0.0, 1.0, true)


static func is_cancel_button(button: Node) -> bool:
	return String(button.name).to_lower() in CANCEL_BUTTON_NAMES


## Som de voltar para os atalhos de teclado (Esc) que fecham um painel.
func ui_cancel() -> void:
	play_id(&"F03", 0.0, 1.0, true)


## volume_db é somado ao volume padrão dos efeitos; pitch < 1 deixa o som mais grave (e mais lento).
func play_sfx(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if sfx_silenced:
		return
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
	var fade_in := FADE_IN if (was_playing or _music_started) else FIRST_FADE_IN
	_music_started = true
	_music_fade = create_tween()
	if was_playing:
		_music_fade.tween_property(_music, "volume_db", MUSIC_SILENT_DB, FADE_OUT)
		_music_fade.tween_callback(_start_stream.bind(stream, offset))
	else:
		_start_stream(stream, offset)
	_music_fade.tween_property(_music, "volume_db", MUSIC_VOLUME_DB, fade_in)


## Corta a faixa atual na hora (sem fade-out, sem esperar) e entra com a nova em `fade_in` s.
## Para o apagão do Dia 2: a música tem de soar junto da escuridão, não depois do fade antigo.
func play_track_cut(track: StringName, fade_in: float = CUT_FADE_IN) -> void:
	var stream: AudioStream = _stream_for(track)
	if stream == null:
		stop_music()
		return
	_kill_music_fade()
	_music.stop()
	_track = track
	_stopping = false
	_music_started = true
	_start_stream(stream, TRACK_START.get(track, 0.0))
	_music_fade = create_tween()
	_music_fade.tween_property(_music, "volume_db", MUSIC_VOLUME_DB, fade_in)


## Liga/desliga o silêncio de cena dos efeitos. Ligar corta o que já toca (efeitos, loops, 3D).
func silence_sfx(on: bool) -> void:
	if sfx_silenced == on:
		return
	sfx_silenced = on
	if not on:
		return
	for key: StringName in _sfx_loops.keys():
		stop_sfx_loop(key, 0.05)
	for player: AudioStreamPlayer in _sfx + _game_sfx:
		stop_sfx(player, 0.05)
	for player in _scene_players:
		if is_instance_valid(player):
			stop_sfx(player, 0.05)
	_scene_players.clear()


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


## Pede em segundo plano o WAV do menu (~26 MB), para o primeiro play_track não carregar na hora.
func _preload_first_track() -> void:
	var path: String = tracks.get(TRACK_MENU, "")
	if not path.is_empty() and ResourceLoader.exists(path):
		ResourceLoader.load_threaded_request(path)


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
	elif stream is AudioStreamWAV and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED \
			and track not in TRACKS_ONE_SHOT:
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


# --- efeitos por id (Sprint 45) ------------------------------------------------------------------

func _has_sfx(id: StringName) -> bool:
	return SfxCatalog.SFX.has(id)


## Uma variação do id (sorteada sem repetir a anterior), já com o loop do catálogo. Ausente: null.
func sfx_stream(id: StringName) -> AudioStream:
	var entry: Dictionary = SfxCatalog.SFX.get(id, {})
	if entry.is_empty():
		push_warning("Efeito sem cadastro: %s" % id)
		return null
	var files: Array = entry["files"]
	var path: String = SfxCatalog.DIR + str(files[_pick(String(id), files.size())])
	if _sfx_streams.has(path):
		return _sfx_streams[path]
	if not ResourceLoader.exists(path):
		push_warning("Efeito ausente (%s): %s" % [id, path])
		return null
	var stream := load(path) as AudioStream
	if stream == null:
		push_warning("Efeito não carregou (%s): %s" % [id, path])
		return null
	if entry.get("loop", false):
		if stream is AudioStreamOggVorbis or stream is AudioStreamMP3:
			stream.loop = true
		else:
			push_warning("Loop pedido em arquivo que não é OGG/MP3 (%s): %s" % [id, path])
	_sfx_streams[path] = stream
	return stream


## Toca o efeito (recorte e volume do catálogo; volume_db soma). `ui`: não pausa com o jogo.
func play_id(
	id: StringName, volume_db: float = 0.0, pitch: float = 1.0, ui: bool = false
) -> AudioStreamPlayer:
	if sfx_silenced and not ui:
		return null
	var stream := sfx_stream(id)
	if stream == null:
		return null
	var player: AudioStreamPlayer
	if ui:
		player = _ui_sfx[_next_ui_sfx]
		_next_ui_sfx = (_next_ui_sfx + 1) % _ui_sfx.size()
	else:
		player = _game_sfx[_next_game_sfx]
		_next_game_sfx = (_next_game_sfx + 1) % _game_sfx.size()
	_start(player, id, stream, volume_db, pitch, false)
	return player


## Efeito 3D, posicionado no nó (filho dele: pausa e some com a cena). Liberado ao terminar.
func play_id_at(
	id: StringName, parent: Node3D, volume_db: float = 0.0, pitch: float = 1.0
) -> AudioStreamPlayer3D:
	if sfx_silenced or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var stream := sfx_stream(id)
	if stream == null:
		return null
	var player := _new_player_3d(parent)
	player.name = "Sfx%s" % id
	_track_scene_player(player)
	_start(player, id, stream, volume_db, pitch, true)
	return player


## Efeito não posicional filho de `parent` (pausa e some com a cena). Liberado ao terminar.
func play_id_on(
	id: StringName, parent: Node, volume_db: float = 0.0, pitch: float = 1.0
) -> AudioStreamPlayer:
	if sfx_silenced or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var stream := sfx_stream(id)
	if stream == null:
		return null
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	player.name = "Sfx%s" % id
	parent.add_child(player)
	_track_scene_player(player)
	_start(player, id, stream, volume_db, pitch, true)
	return player


## Ambiente com pausas naturais: toca o efeito, espera o fim dele mais min_gap a max_gap s, repete.
## Timer e sons são filhos de `parent` (pausam e somem com a cena). Devolve o Timer.
func start_sfx_scatter(
	id: StringName, parent: Node, min_gap: float, max_gap: float, volume_db: float = 0.0
) -> Timer:
	if not is_instance_valid(parent) or not _has_sfx(id):
		return null
	var timer := Timer.new()
	timer.name = "Scatter%s" % id
	timer.one_shot = true
	parent.add_child(timer)
	timer.timeout.connect(func() -> void:
		var player := play_id_on(id, parent, volume_db)
		var length := 0.0
		if player:
			length = _clip_length(id, player.stream)
		timer.start(length + randf_range(min_gap, max_gap))
	)
	timer.start(randf_range(1.0, maxf(min_gap, 1.0)))
	return timer


## Duração tocada pelo id: o recorte mais longo do catálogo ou o arquivo inteiro.
func _clip_length(id: StringName, stream: AudioStream) -> float:
	var longest := 0.0
	for clip: Array in SfxCatalog.SFX.get(id, {}).get("clips", []):
		longest = maxf(longest, clip[1])
	if longest > 0.0:
		return longest
	return stream.get_length() if stream else 0.0


## Loop nomeado (passos, motor, zumbido), filho de `parent`: pausa com ele e some com a cena.
## Repetir a chave retoma o mesmo player (de onde parou). `positional`: 3D no nó (Node3D).
func start_sfx_loop(
	key: StringName, id: StringName, parent: Node, volume_db: float = 0.0, fade: float = 0.15,
	positional: bool = false, from: float = 0.0
) -> Node:
	if sfx_silenced:
		return null
	var player: Node = _loop_player(key)
	var target_db := float(SfxCatalog.SFX.get(id, {}).get("db", 0.0)) + volume_db
	if not is_instance_valid(player) or player.get_parent() != parent:
		if not is_instance_valid(parent) or not parent.is_inside_tree():
			return null
		var stream := sfx_stream(id)
		if stream == null:
			return null
		if positional and parent is Node3D:
			player = _new_player_3d(parent)
		else:
			player = AudioStreamPlayer.new()
			player.bus = &"SFX"
			parent.add_child(player)
		player.name = "Loop%s" % key
		player.stream = stream
		player.set_meta(&"sfx_id", id)
		player.set_meta(&"resume_at", from)
		_sfx_loops[key] = player
	if player.playing and not player.has_meta(&"stopping"):
		return player
	_kill_clip_tween(player)
	player.remove_meta(&"stopping")
	player.volume_db = target_db if fade <= 0.0 else MUSIC_SILENT_DB
	player.play(float(player.get_meta(&"resume_at", 0.0)))
	if fade > 0.0:
		var tween := player.create_tween()
		tween.tween_property(player, "volume_db", target_db, fade)
		player.set_meta(&"clip_tween", tween)
	sfx_count[id] = int(sfx_count.get(id, 0)) + 1
	last_sfx[id] = {"player": player, "from": player.get_meta(&"resume_at"), "volume_db": target_db}
	return player


## Para o loop (com fade curto) guardando a posição: start_sfx_loop retoma dali.
func stop_sfx_loop(key: StringName, fade: float = CLIP_FADE) -> void:
	var player: Node = _loop_player(key)
	if not is_instance_valid(player) or not player.playing or player.has_meta(&"stopping"):
		return
	player.set_meta(&"resume_at", player.get_playback_position())
	stop_sfx(player, fade)
	player.set_meta(&"stopping", true)


func is_sfx_loop_playing(key: StringName) -> bool:
	var player: Node = _loop_player(key)
	return is_instance_valid(player) and player.playing and not player.has_meta(&"stopping")


func sfx_loop(key: StringName) -> Node:
	return _loop_player(key)


## Player do loop nomeado; liberado junto com o dono = esquecido.
func _loop_player(key: StringName) -> Node:
	var value: Variant = _sfx_loops.get(key)
	if is_instance_valid(value):
		return value
	_sfx_loops.erase(key)
	return null


## Corta um efeito em andamento com fade (porta que terminou de abrir, loop parando).
func stop_sfx(player: Node, fade: float = CLIP_FADE) -> void:
	if not is_instance_valid(player) or not player.playing:
		return
	_kill_clip_tween(player)
	var tween := player.create_tween()
	tween.tween_property(player, "volume_db", MUSIC_SILENT_DB, maxf(fade, 0.01))
	tween.tween_callback(player.stop)
	if player.has_meta(&"free_at_end"):
		tween.tween_callback(player.queue_free)
	player.set_meta(&"clip_tween", tween)


func _start(
	player: Node, id: StringName, stream: AudioStream, volume_db: float, pitch: float,
	free_at_end: bool
) -> void:
	var entry: Dictionary = SfxCatalog.SFX[id]
	_kill_clip_tween(player)
	var from := 0.0
	var length := stream.get_length()
	var clips: Array = entry.get("clips", [])
	if not clips.is_empty():
		var clip: Array = clips[_pick(String(id) + "#clip", clips.size())]
		from = clip[0]
		length = clip[1]
	player.stream = stream
	player.volume_db = float(entry.get("db", 0.0)) + volume_db
	player.pitch_scale = pitch
	player.play(from)
	var seconds := length / maxf(pitch, 0.01)
	if not clips.is_empty() or free_at_end:
		var tween := player.create_tween()
		tween.tween_interval(maxf(seconds - CLIP_FADE, 0.0))
		if not clips.is_empty():
			tween.tween_property(player, "volume_db", MUSIC_SILENT_DB, CLIP_FADE)
			tween.tween_callback(player.stop)
		if free_at_end:
			player.set_meta(&"free_at_end", true)
			tween.tween_interval(0.1)
			tween.tween_callback(player.queue_free)
		player.set_meta(&"clip_tween", tween)
	sfx_count[id] = int(sfx_count.get(id, 0)) + 1
	last_sfx[id] = {"player": player, "from": from, "volume_db": player.volume_db, "pitch": pitch}


func _track_scene_player(player: Node) -> void:
	_scene_players = _scene_players.filter(func(p: Variant) -> bool: return is_instance_valid(p))
	_scene_players.append(player)


func _kill_clip_tween(player: Node) -> void:
	if not player.has_meta(&"clip_tween"):
		return
	var tween: Tween = player.get_meta(&"clip_tween")
	if tween and tween.is_valid():
		tween.kill()
	player.remove_meta(&"clip_tween")


## Sorteia de 0 a count-1 sem repetir o último sorteio da chave.
func _pick(key: String, count: int) -> int:
	if count <= 1:
		return 0
	var last: int = _last_variation.get(key, -1)
	var index := randi() % count
	if last >= 0:
		index = randi() % (count - 1)
		if index >= last:
			index += 1
	_last_variation[key] = index
	return index


func _new_player_3d(parent: Node3D) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = &"SFX"
	player.unit_size = SFX_3D_UNIT_SIZE
	player.max_distance = SFX_3D_MAX_DISTANCE
	parent.add_child(player)
	return player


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
