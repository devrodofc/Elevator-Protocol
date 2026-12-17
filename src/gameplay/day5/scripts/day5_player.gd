extends CharacterBody3D
## Protagonista em primeira pessoa do Dia 5: WASD, mouse, Shift para correr.

signal interact_pressed

const Stamina := preload("res://src/gameplay/day5/scripts/day5_stamina.gd")
const GROUP := &"day5_player"
const TRACKED_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]
## Abaixo desta fração do deslocamento pedido, o tick conta como travado.
const CORNER_STUCK_FRACTION := 0.2
## Deslocamento lateral testado para achar a passagem (pouco mais que o raio da cápsula).
const CORNER_SIDE_REACH := 0.33
const CORNER_FORWARD_PROBE := 0.1
const CORNER_SPEED_FRACTION := 0.5

## Último modo de mouse pedido pelo Dia 5 (o servidor headless não guarda Input.mouse_mode).
static var mouse_request: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

@export_range(0.5, 10.0, 0.1, "suffix:m/s") var walk_speed: float = 3.0
@export_range(0.5, 15.0, 0.1, "suffix:m/s") var run_speed: float = 5.0
## Sprint contínuo com a barra cheia: 5 s (D5-AJUSTES, pedido da jogatina; o roteiro v4.1 diz 10 s).
@export_range(1.0, 60.0, 0.5, "suffix:s") var stamina_drain_time: float = 5.0
@export_range(1.0, 60.0, 0.5, "suffix:s") var stamina_recover_time: float = 15.0
@export_range(0.01, 1.0, 0.01) var mouse_sensitivity: float = 0.12
@export_range(10.0, 89.0, 1.0, "suffix:°") var pitch_limit: float = 80.0
@export var gravity: float = 9.8

var stamina := Stamina.new()
var running: bool = false
## Desfecho da perseguição: sem movimento, olhar nem interação.
var locked: bool = false

var _keys: Dictionary[Key, bool] = {}

@onready var camera: Camera3D = $Head/Camera3D
@onready var head: Node3D = $Head


func _ready() -> void:
	stamina.drain_time = stamina_drain_time
	stamina.recover_time = stamina_recover_time
	# Com os 15° padrão, a cápsula não desliza quando mira perto da quina da curva.
	wall_min_slide_angle = 0.0
	add_to_group(GROUP)
	capture_mouse()


static func set_mouse_mode(mode: Input.MouseMode) -> void:
	mouse_request = mode
	Input.mouse_mode = mode


## Prende o mouse para girar a câmera sem exigir clique.
func capture_mouse() -> void:
	set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _exit_tree() -> void:
	# Na descida, a protagonista do Subsolo entra antes de a da recepção sair: o mouse continua
	# preso para quem ficou.
	for other in get_tree().get_nodes_in_group(GROUP):
		if other != self and other.is_inside_tree() and not other.is_queued_for_deletion():
			return
	set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_PAUSED:
		_keys.clear()


# Em _unhandled_input: o DevConsole consome o teclado em _input enquanto está aberto.
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key:
		if key.physical_keycode in TRACKED_KEYS:
			_keys[key.physical_keycode] = key.pressed
		elif key.pressed and not key.echo:
			if key.physical_keycode == KEY_E and not locked:
				interact_pressed.emit()
			elif key.physical_keycode == KEY_ESCAPE:
				set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		capture_mouse()
		return
	var motion := event as InputEventMouseMotion
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not locked:
		look(motion.screen_relative)


func look(displacement: Vector2) -> void:
	rotate_y(-deg_to_rad(displacement.x * mouse_sensitivity))
	var limit: float = deg_to_rad(pitch_limit)
	head.rotation.x = clampf(
		head.rotation.x - deg_to_rad(displacement.y * mouse_sensitivity), -limit, limit
	)


func _held(code: Key) -> bool:
	return _keys.get(code, false)


func _physics_process(delta: float) -> void:
	var input := (
		Vector2(
			float(_held(KEY_D)) - float(_held(KEY_A)), float(_held(KEY_S)) - float(_held(KEY_W))
		)
		. limit_length()
	)
	if locked:
		input = Vector2.ZERO
	var moving: bool = not input.is_zero_approx()
	var run_time: float = stamina.step(delta, _held(KEY_SHIFT), moving)
	running = run_time > 0.0
	# No quadro em que a stamina acaba, só a fração disponível é percorrida correndo.
	var speed: float = lerpf(walk_speed, run_speed, run_time / delta)
	var direction: Vector3 = global_basis * Vector3(input.x, 0.0, input.y) * speed
	velocity.x = direction.x
	velocity.z = direction.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta
	move_and_slide()
	_round_corner(Vector3(direction.x, 0.0, direction.z), delta)


## Na mira exata a normal da quina é oposta ao movimento e não sobra componente para deslizar:
## contorna pelo lado que tiver passagem. Parede plana e canto côncavo não têm esse lado.
func _round_corner(desired: Vector3, delta: float) -> void:
	if desired.is_zero_approx() or not is_on_wall():
		return
	var moved: Vector3 = get_position_delta()
	var speed: float = desired.length()
	if Vector2(moved.x, moved.z).length() >= speed * delta * CORNER_STUCK_FRACTION:
		return
	var forward: Vector3 = desired / speed
	var right: Vector3 = forward.cross(Vector3.UP)
	for side: Vector3 in [right, -right]:
		var offset: Vector3 = side * CORNER_SIDE_REACH
		if test_move(global_transform, offset):
			continue
		if test_move(global_transform.translated(offset), forward * CORNER_FORWARD_PROBE):
			continue
		velocity = side * speed * CORNER_SPEED_FRACTION
		move_and_slide()
		return
