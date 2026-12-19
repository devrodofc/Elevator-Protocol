extends RefCounted
## Áudio do prólogo (E5). Cada evento emite um gancho em `hook_fired`; só os eventos presentes em
## SOUNDS tocam algo, sempre pelo autoload Audio. Os demais são silenciosos até existir um som com
## origem definida.

signal hook_fired(event: String)

const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const Walk = preload("res://src/gameplay/prologue/prologue_walk.gd")

## Evento -> faixa do autoload Audio. Ao cruzar a porta do prédio entra a dos dias 1 e 2, que
## segue pelo tutorial; até ali toca a do prólogo (reset).
const SOUNDS := {"lobby_music": &"dia1e2"}
## Sprint 45.5: evento -> efeito do catálogo do Audio (porta de vidro do prédio, sentar).
const EFFECTS := {
	"door_open": &"D06_VIDRO_ABRIR", "door_close": &"D06_VIDRO_FECHAR", "sit_down": &"E04",
}
## Ganchos de passos -> piso: calçada e escada (E01), saguão (E02). Os passos só soam com a câmera
## se deslocando acima de STEP_MIN_SPEED (m/s do tempo da cena): parada, pulo e fim = silêncio.
const STEP_SURFACES := {
	"steps_sidewalk": &"E01", "steps_stairs": &"E01", "steps_lobby": &"E02",
}
const STEP_MIN_SPEED := 0.2

var _owner: Node
var _timeline: Array[Dictionary] = []
var _next := 0
## Piso dos passos atuais (id do efeito); vazio antes do primeiro gancho de passos.
var _surface: StringName = &""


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


## `time_scale` fica na assinatura dos chamadores; os fades são os do Audio.
func fire(event: String, _time_scale: float = 1.0) -> void:
	hook_fired.emit(event)
	_surface = STEP_SURFACES.get(event, _surface)
	var audio := _audio()
	if audio and EFFECTS.has(event):
		audio.play_id(EFFECTS[event])
	if audio == null or not SOUNDS.has(event):
		return
	audio.play_track(SOUNDS[event])


## Passos da protagonista conforme a velocidade real da câmera neste quadro (0 = parada).
func steps(speed: float) -> void:
	var audio := _audio()
	if audio == null:
		return
	var moving := speed > STEP_MIN_SPEED and not _surface.is_empty()
	for id: StringName in [&"E01", &"E02"]:
		var key := StringName("prologue_steps_%s" % id)
		if moving and id == _surface:
			audio.start_sfx_loop(key, id, _owner, 0.0, 0.08)
		else:
			audio.stop_sfx_loop(key, 0.12)


func is_stepping() -> bool:
	var audio := _audio()
	return audio != null and (
		audio.is_sfx_loop_playing(&"prologue_steps_E01")
		or audio.is_sfx_loop_playing(&"prologue_steps_E02")
	)


## Começo do prólogo: a música do prólogo entra com fade (a do menu sai pelo fade do Audio).
func reset() -> void:
	var audio := _audio()
	if audio:
		audio.play_track(audio.TRACK_PROLOGO)
	_next = 0
	_surface = &""
	steps(0.0)
