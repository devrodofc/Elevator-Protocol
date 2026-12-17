extends RefCounted
## Áudio do prólogo (E5). Cada evento emite um gancho em `hook_fired`; só os eventos presentes em
## SOUNDS tocam algo, sempre pelo autoload Audio (não editado). Os demais são silenciosos até
## existir um som com origem definida.

signal hook_fired(event: String)

const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const Walk = preload("res://src/gameplay/prologue/prologue_walk.gd")

## Evento -> constante de música do autoload Audio.
const SOUNDS := {"lobby_music": "MUSICA_GAMEPLAY"}
## Somado ao volume normal da música do jogo enquanto dura o prólogo.
const SOFT_DB := -8.0
const SILENT_DB := -40.0
const FADE_IN_SECONDS := 2.5

var _owner: Node
var _timeline: Array[Dictionary] = []
var _next := 0
var _music_ours := false
var _tween: Tween


func _init(owner: Node, walk: Walk) -> void:
	_owner = owner
	var door_open := -1.0
	var door_close := -1.0
	var t := 0.0
	while t <= walk.t_f:
		var open := walk.door_open_at(t) > 0.0
		if open and door_open < 0.0:
			door_open = t
		elif not open and door_open >= 0.0 and door_close < 0.0:
			door_close = t
		t += 0.01
	var crossing: float = walk.t_b + (World.FACADE_FRONT_X - walk.STOP_X) / walk.SPEED
	_add(0.0, "street")
	_add(0.0, "steps_sidewalk")
	_add(door_open, "door_open")
	_add(crossing, "lobby_music")
	_add(crossing, "steps_stairs")
	_add(walk.t_c, "steps_lobby")
	_add(door_close, "door_close")
	_timeline.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["t"] < b["t"])


func _add(t: float, event: String) -> void:
	_timeline.append({"t": t, "event": event})


func _audio() -> Node:
	return _owner.get_node_or_null("/root/Audio")


## Dispara os ganchos da caminhada vencidos até o instante `t` (cada um uma vez).
func update(t: float) -> void:
	while _next < _timeline.size() and t >= _timeline[_next]["t"]:
		var event: String = _timeline[_next]["event"]
		_next += 1
		fire(event)


func fire(event: String, time_scale: float = 1.0) -> void:
	hook_fired.emit(event)
	var audio := _audio()
	if audio == null or not SOUNDS.has(event):
		return
	var menu_music := _owner.get_node_or_null("/root/MusicMenu")
	if menu_music:
		menu_music.stop_music()
	audio.play_music(audio.get(SOUNDS[event]))
	_music_ours = true
	var player: AudioStreamPlayer = audio._music
	player.volume_db = SILENT_DB
	_fade_to(audio.MUSIC_VOLUME_DB + SOFT_DB, FADE_IN_SECONDS / time_scale)


func _fade_to(volume_db: float, seconds: float) -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = _owner.create_tween()
	_tween.tween_property(_audio()._music, "volume_db", volume_db, seconds)


## Fim ou pulo: devolve a música ao volume normal. O tutorial chama play_music com o mesmo
## stream, que não reinicia nem corrige o volume.
func release(seconds: float) -> void:
	if _music_ours and _audio():
		_fade_to(_audio().MUSIC_VOLUME_DB, seconds)


func restore_now() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	var audio := _audio()
	if _music_ours and audio:
		audio._music.volume_db = audio.MUSIC_VOLUME_DB


## Começo do prólogo: nenhuma música. A do menu para pela API pública do MusicMenu (o Audio não a
## controla) e a do jogo pela do Audio. A do menu não é religada: no fim vem a do tutorial.
func reset() -> void:
	restore_now()
	var menu_music := _owner.get_node_or_null("/root/MusicMenu")
	if menu_music:
		menu_music.stop_music()
	if _audio():
		_audio().stop_music()
	_music_ours = false
	_next = 0
