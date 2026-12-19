extends Sprite3D

const PaperAnimation = preload("res://src/gameplay/reception_25d/scripts/paper_animation.gd")
const SIDE_HYSTERESIS := 0.12
const WALK_START_SPEED := 0.08
const WALK_STOP_SPEED := 0.04
const WALK_STOP_DELAY := 0.08
const WALK_STEPS := 4

@export var source_texture: Texture2D
@export var paper_animations: Array[PaperAnimation]
@export_range(1.0, 24.0, 0.5, "suffix:fps") var walk_animation_fps: float = 6.0

var _animation: PaperAnimation
var _base_frame: PaperAnimation.Frame
var _special_frame: PaperAnimation.Frame
var _displayed_texture: Texture2D
var _back := false
var _walking := false
var _still_time := 0.0
var _walk_phase := 0.0


func _ready() -> void:
	apply_visit_texture(source_texture)


## Selects the visit's appearance and clears any previous narrative pose.
func apply_visit_texture(visit_texture: Texture2D) -> bool:
	source_texture = visit_texture
	_animation = null
	_special_frame = null
	for animation in paper_animations:
		if source_texture and animation and animation.base_texture == source_texture:
			_animation = animation
			break
	if _animation:
		_base_frame = _animation.frame(false, 0)
	else:
		_base_frame = PaperAnimation.prepare_frame(source_texture)
	reset_paper_animation(true)
	return _base_frame != null


func has_paper_animation() -> bool:
	return _animation != null


## Compare the PAPER plane's real horizontal normal with the camera's view.
func facing_camera(camera: Camera3D) -> float:
	var view := camera.global_position - global_position
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		view = camera.global_basis.z
	view.y = 0.0
	return global_basis.z.normalized().dot(view.normalized())


## Holds a narrative pose through motion and turns, keeping the original visitor identity.
func set_special_texture(special_texture: Texture2D) -> bool:
	var frame := PaperAnimation.prepare_frame(special_texture)
	if not frame:
		return false
	_special_frame = frame
	_show_frame(frame)
	return true


func clear_special_texture() -> void:
	_special_frame = null
	_show_frame(_animation_frame() if _animation else _base_frame)


func reset_paper_animation(replace_texture := false) -> void:
	_back = false
	_walking = false
	_still_time = 0.0
	_walk_phase = 0.0
	if replace_texture or texture == _displayed_texture:
		_show_frame(_special_frame if _special_frame else _base_frame)


func update_paper_animation(delta: float, facing_camera: float, speed: float) -> void:
	if facing_camera > SIDE_HYSTERESIS:
		_back = false
	elif facing_camera < -SIDE_HYSTERESIS:
		_back = true

	var minimum_speed := WALK_STOP_SPEED if _walking else WALK_START_SPEED
	if speed >= minimum_speed:
		if _walking:
			_walk_phase = fposmod(_walk_phase + delta * walk_animation_fps, WALK_STEPS)
		_walking = true
		_still_time = 0.0
	elif _walking:
		_still_time += delta
		if _still_time >= WALK_STOP_DELAY:
			_walking = false
			_walk_phase = 0.0

	# Legacy narrative effects assign texture directly and restore it when they finish.
	if texture == _displayed_texture:
		_show_frame(_special_frame if _special_frame else _animation_frame())


func _animation_frame() -> PaperAnimation.Frame:
	return _animation.frame(_back, floori(_walk_phase + 0.000001) % WALK_STEPS)


func _show_frame(frame: PaperAnimation.Frame) -> void:
	var next_texture: Texture2D = frame.texture if frame else null
	_displayed_texture = next_texture
	if texture != next_texture:
		texture = next_texture
	if frame:
		# The parent is the floor anchor. Align the visible bottom, including seated poses.
		var height := frame.bottom_offset * pixel_size * scale.y
		if position.y != height:
			position.y = height
