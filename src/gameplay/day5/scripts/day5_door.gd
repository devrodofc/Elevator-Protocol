extends AnimatableBody3D
## Folha de porta deslizante. A colisão acompanha a folha, inclusive durante o movimento.
## Som (Sprint 45): ids do catálogo do Audio tocados em 3D na folha quando o alvo muda e cortados
## SOUND_TAIL s depois de ela parar. Vazios = porta muda; quem os define é a cena dona.

const SOUND_TAIL := 0.35

@export var open_sound: StringName = &""
@export var close_sound: StringName = &""
@export var slide: Vector3 = Vector3(1.45, 0.0, 0.0)
@export_range(0.1, 5.0, 0.1, "suffix:s") var travel_time: float = 0.9

## 0 = fechada, 1 = aberta.
var openness: float = 0.0
var target: float = 0.0
var _sound: Node

@onready var _closed_position: Vector3 = position


func open() -> void:
	if target != 1.0:
		_play(open_sound)
	target = 1.0


func close() -> void:
	if target != 0.0:
		_play(close_sound)
	target = 0.0


func is_open() -> bool:
	return openness >= 1.0


func is_closed() -> bool:
	return openness <= 0.0


func _physics_process(delta: float) -> void:
	if openness == target:
		return
	openness = move_toward(openness, target, delta / travel_time)
	position = _closed_position + slide * smoothstep(0.0, 1.0, openness)
	if openness == target:
		_stop_sound(SOUND_TAIL)


## Começa o som do movimento (o anterior, se houver, sai com fade curto).
func _play(id: StringName) -> void:
	_stop_sound(0.06)
	var audio := get_node_or_null(^"/root/Audio") if is_inside_tree() else null
	if audio and not id.is_empty() and openness != (1.0 if id == open_sound else 0.0):
		_sound = audio.play_id_at(id, self)


func _stop_sound(fade: float) -> void:
	var audio := get_node_or_null(^"/root/Audio") if is_inside_tree() else null
	if audio and is_instance_valid(_sound):
		audio.stop_sfx(_sound, fade)
	_sound = null
