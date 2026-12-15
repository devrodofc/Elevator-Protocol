extends Camera3D

@export_range(0.0, 180.0, 1.0) var rotation_speed: float = 65.0 # Degrees per second.
@export_range(0.0, 30.0, 0.1) var smoothing: float = 8.0 # 0 applies rotation immediately.
@export_range(0.0, 89.0, 1.0) var rotation_limit: float = 55.0 # Degrees from the initial view.
@export_range(0.01, 0.45, 0.01) var edge_width: float = 0.18 # Fraction of each screen edge.
## Optional keyboard input for the legacy edge controls.
@export var keyboard_look: bool = false

@export_group("Directional Controls", "directional_")
@export_range(0.0, 89.0, 0.1, "suffix:°") var directional_angular_amplitude := 25.0
@export_range(0.0, 180.0, 1.0, "suffix:°/s") var directional_hover_speed := 32.0
@export_range(0.0, 180.0, 1.0, "suffix:°/s") var directional_pressed_speed := 64.0
## Exponential speed response. Zero applies speed changes immediately.
@export_range(0.0, 30.0, 0.1) var directional_smoothing := 8.0
## Exponential return speed for narrative locks. Higher values return faster.
@export_range(0.1, 30.0, 0.1) var directional_recenter_speed := 8.0

var directional_controls := false
var directional_recenter_when: Callable
var debug_exploration_active: bool = false
## Set by the game while the pointer is over an interactive object.
var edge_hold: bool = false
## Extra yaw/pitch/roll added by effects (shake, glances); never accumulates into the player's yaw.
var effect_rotation: Vector3 = Vector3.ZERO
var _directional_yaw := 0.0
var _angular_speed := 0.0
var _requested_speed := 0.0
var _initial_yaw: float
var _target_yaw: float = 0.0
var _base_pitch: float
var _base_roll: float


func _ready() -> void:
	_initial_yaw = rotation.y
	_base_pitch = rotation.x
	_base_roll = rotation.z


func _process(delta: float) -> void:
	if debug_exploration_active:
		return
	if directional_controls:
		_turn_directionally(delta)
		return
	# Use the window viewport: the 3D view renders at a fixed 640x360.
	var window := get_tree().root
	var screen := window.get_visible_rect()
	var mouse := window.get_mouse_position()
	var direction := 0.0
	if window.has_focus() and screen.has_point(mouse) and not edge_hold:
		var horizontal := (mouse.x - screen.position.x) / screen.size.x
		if horizontal < edge_width:
			direction = 1.0 - horizontal / edge_width
		elif horizontal > 1.0 - edge_width:
			direction = -(horizontal - (1.0 - edge_width)) / edge_width
	if keyboard_look and window.has_focus():
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			direction = 1.0
		elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			direction = -1.0

	var limit := deg_to_rad(rotation_limit)
	_target_yaw = clampf(_target_yaw + direction * deg_to_rad(rotation_speed) * delta, -limit, limit)
	var weight := 1.0 if smoothing <= 0.0 else 1.0 - exp(-smoothing * delta)
	var offset := rotation.y - effect_rotation.y - _initial_yaw
	var yaw := clampf(lerpf(offset, _target_yaw, weight), -limit, limit)
	rotation.y = _initial_yaw + yaw + effect_rotation.y
	if keyboard_look:
		rotation.x = _base_pitch + effect_rotation.x
		rotation.z = _base_roll + effect_rotation.z


## Player's yaw relative to the initial view, in radians (positive = looking left).
func look_yaw() -> float:
	if directional_controls:
		return _directional_yaw
	return rotation.y - effect_rotation.y - _initial_yaw


func request_turn(direction: float, pressed: bool) -> void:
	var speed := directional_pressed_speed if pressed else directional_hover_speed
	_requested_speed = direction * deg_to_rad(speed)


func stop_turn() -> void:
	_requested_speed = 0.0
	_angular_speed = 0.0


func _turn_directionally(delta: float) -> void:
	if is_current() and directional_recenter_when.is_valid() and directional_recenter_when.call():
		stop_turn()
		var weight := 1.0 - exp(-directional_recenter_speed * delta)
		_directional_yaw = lerpf(_directional_yaw, 0.0, weight)
		if absf(_directional_yaw) < deg_to_rad(0.01):
			_directional_yaw = 0.0
	else:
		_apply_directional_input(delta)
	rotation = Vector3(_base_pitch, _initial_yaw + _directional_yaw, _base_roll) + effect_rotation


func _apply_directional_input(delta: float) -> void:
	var step := _requested_speed * delta
	if directional_smoothing > 0.0:
		var weight := 1.0 - exp(-directional_smoothing * delta)
		# Integrate the speed curve over the frame, including the smooth stop.
		step += (_angular_speed - _requested_speed) * weight / directional_smoothing
		_angular_speed = lerpf(_angular_speed, _requested_speed, weight)
	else:
		_angular_speed = _requested_speed
	var next_yaw := _directional_yaw + step
	var amplitude := deg_to_rad(directional_angular_amplitude)
	_directional_yaw = clampf(next_yaw, -amplitude, amplitude)
	if next_yaw != _directional_yaw or (
		_requested_speed == 0.0 and absf(_angular_speed) < deg_to_rad(0.01)
	):
		_angular_speed = 0.0


## Turns the view back to the counter (smoothly).
func recenter() -> void:
	_target_yaw = 0.0


func reset_debug_exploration() -> void:
	_target_yaw = 0.0
	debug_exploration_active = false
