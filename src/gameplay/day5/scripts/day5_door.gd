extends AnimatableBody3D
## Folha de porta deslizante. A colisão acompanha a folha, inclusive durante o movimento.

@export var slide: Vector3 = Vector3(1.45, 0.0, 0.0)
@export_range(0.1, 5.0, 0.1, "suffix:s") var travel_time: float = 0.9

## 0 = fechada, 1 = aberta.
var openness: float = 0.0
var target: float = 0.0

@onready var _closed_position: Vector3 = position


func open() -> void:
	target = 1.0


func close() -> void:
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
