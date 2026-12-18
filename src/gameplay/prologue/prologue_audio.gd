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

var _owner: Node
var _timeline: Array[Dictionary] = []
var _next := 0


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
	var audio := _audio()
	if audio == null or not SOUNDS.has(event):
		return
	audio.play_track(SOUNDS[event])


## Começo do prólogo: a música do prólogo entra com fade (a do menu sai pelo fade do Audio).
func reset() -> void:
	var audio := _audio()
	if audio:
		audio.play_track(audio.TRACK_PROLOGO)
	_next = 0
