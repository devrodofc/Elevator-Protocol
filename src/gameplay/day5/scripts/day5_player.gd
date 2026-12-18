extends CharacterBody3D
## Protagonista em primeira pessoa do Dia 5: WASD, mouse, Shift para correr.
## Controle: analógico esquerdo anda, direito olha, RB/RT/L3 corre e A interage (como o E).

signal interact_pressed

const Stamina := preload("res://src/gameplay/day5/scripts/day5_stamina.gd")
## Velocidade real (m/s) abaixo da qual não há passos (Sprint 45.4).
const STEP_MIN_SPEED := 0.5
const GROUP := &"day5_player"
const TRACKED_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]
## Abaixo desta fração do deslocamento pedido, o tick conta como travado.
const CORNER_STUCK_FRACTION := 0.2
## Deslocamento lateral testado para achar a passagem (pouco mais que o raio da cápsula).
const CORNER_SIDE_REACH := 0.33
const CORNER_FORWARD_PROBE := 0.1
const CORNER_SPEED_FRACTION := 0.5
## Zona morta radial dos analógicos; abaixo dela o eixo conta como zero.
const JOY_DEADZONE := 0.2
const JOY_RUN_BUTTONS: Array[JoyButton] = [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK]

## Último modo de mouse pedido pelo Dia 5 (o servidor headless não guarda Input.mouse_mode).
static var mouse_request: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

@export_range(0.5, 10.0, 0.1, "suffix:m/s") var walk_speed: float = 3.0
@export_range(0.5, 15.0, 0.1, "suffix:m/s") var run_speed: float = 5.0
## Sprint contínuo com a barra cheia: 3 s (D5-AJUSTES; roteiro v4.1, D5-01).
@export_range(1.0, 60.0, 0.5, "suffix:s") var stamina_drain_time: float = 3.0
@export_range(1.0, 60.0, 0.5, "suffix:s") var stamina_recover_time: float = 15.0
@export_range(0.01, 1.0, 0.01) var mouse_sensitivity: float = 0.12
@export_range(10.0, 89.0, 1.0, "suffix:°") var pitch_limit: float = 80.0
## Giro da câmera com o analógico direito no máximo.
@export_range(30.0, 360.0, 5.0, "suffix:°/s") var joy_look_speed: float = 140.0
@export var gravity: float = 9.8

var stamina := Stamina.new()
var running: bool = false
## Desfecho da perseguição: sem movimento, olhar nem interação.
var locked: bool = false
## Sprint 45.4: a stamina estava esgotada no quadro anterior (D03 toca na virada).
var _was_exhausted: bool = false

var _keys: Dictionary[Key, bool] = {}
## Último valor recebido de cada eixo e botões de correr apertados no controle.
var _joy_axes: Dictionary[int, float] = {}
var _joy_run: Dictionary[int, bool] = {}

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
		_joy_axes.clear()
		_joy_run.clear()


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
	var joy_motion := event as InputEventJoypadMotion
	if joy_motion:
		_joy_axes[joy_motion.axis] = joy_motion.axis_value
		return
	var joy_button := event as InputEventJoypadButton
	if joy_button:
		if joy_button.button_index in JOY_RUN_BUTTONS:
			_joy_run[joy_button.button_index] = joy_button.pressed
		elif joy_button.pressed and joy_button.button_index == JOY_BUTTON_A and not locked:
			interact_pressed.emit()
			get_viewport().set_input_as_handled()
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


## Vetor de um analógico com zona morta radial; zero sem entrada.
func _joy_stick(x_axis: JoyAxis, y_axis: JoyAxis) -> Vector2:
	var raw := Vector2(_joy_axes.get(x_axis, 0.0), _joy_axes.get(y_axis, 0.0))
	var length := raw.length()
	if length <= JOY_DEADZONE:
		return Vector2.ZERO
	return raw / length * minf((length - JOY_DEADZONE) / (1.0 - JOY_DEADZONE), 1.0)


func _joy_running() -> bool:
	return _joy_run.values().has(true) or _joy_axes.get(JOY_AXIS_TRIGGER_RIGHT, 0.0) > 0.5


func _physics_process(delta: float) -> void:
	var input := (
		Vector2(
			float(_held(KEY_D)) - float(_held(KEY_A)), float(_held(KEY_S)) - float(_held(KEY_W))
		)
		+ _joy_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	).limit_length()
	if locked:
		input = Vector2.ZERO
	else:
		var look_input := _joy_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if look_input != Vector2.ZERO:
			look(look_input * joy_look_speed / mouse_sensitivity * delta)
	var moving: bool = not input.is_zero_approx()
	var run_time: float = stamina.step(delta, _held(KEY_SHIFT) or _joy_running(), moving)
	running = run_time > 0.0
	# No quadro em que a stamina acaba, só a fração disponível é percorrida correndo.
	var speed: float = lerpf(walk_speed, run_speed, run_time / delta)
	var direction: Vector3 = global_basis * Vector3(input.x, 0.0, input.y) * speed
	velocity.x = direction.x
	velocity.z = direction.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - gravity * delta
	move_and_slide()
	_round_corner(Vector3(direction.x, 0.0, direction.z), delta)
	_update_steps()


## Sprint 45.4: passos só com deslocamento real no chão: D01 correndo (stamina gasta), D02 andando.
## Parada, travada, no ar, encostada na parede ou em pausa: silêncio. D03 quando a stamina esgota.
func _update_steps() -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio == null:
		return
	var real := get_real_velocity()
	var moving := not locked and is_on_floor() and Vector2(real.x, real.z).length() > STEP_MIN_SPEED
	var run := moving and running
	if run:
		audio.start_sfx_loop(&"day5_steps_run", &"D01", self, 0.0, 0.05)
	else:
		audio.stop_sfx_loop(&"day5_steps_run", 0.08)
	if moving and not run:
		audio.start_sfx_loop(&"day5_steps_walk", &"D02", self, 0.0, 0.05)
	else:
		audio.stop_sfx_loop(&"day5_steps_walk", 0.08)
	if stamina.exhausted and not _was_exhausted:
		audio.play_id_on(&"D03", self)
	_was_exhausted = stamina.exhausted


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
