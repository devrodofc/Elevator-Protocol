extends Node3D
## Figura de papel. A face frontal aponta para +Z, como o Sprite3D da recepção.

const Look := preload("res://src/ui/menus/scripts/urban_pedestrian_look.gd")
const STRIDE := 1.02
const WALK_FRONT := &"walk_front"
const IDLE_FRONT := &"idle_front"
const WALK_BACK := &"walk_back"
const IDLE_BACK := &"idle_back"

var _stature := 1.0
var _walk_phase := 0.0
var _motion_state := -1

@onready var _front: AnimatedSprite3D = $Sprite
@onready var _back: AnimatedSprite3D = $BackSprite


func _ready() -> void:
	for sprite in [_front, _back]:
		sprite.frame_changed.connect(_align_feet.bind(sprite))
		sprite.animation_changed.connect(_align_feet.bind(sprite))


func configure(appearance: Look, height_scale: float, phase: float) -> void:
	_stature = height_scale
	_walk_phase = fposmod(phase, 1.0)
	_motion_state = -1
	for sprite in [_front, _back]:
		sprite.stop()
		sprite.pixel_size = appearance.pixel_size * _stature
		sprite.sprite_frames = appearance.frames
	var has_back := _has_frames(_back, WALK_BACK) or _has_frames(_back, IDLE_BACK)
	_front.double_sided = not has_back
	_back.visible = has_back


func animate(speed: float) -> void:
	var moving := speed > 0.01
	if int(moving) != _motion_state:
		if _motion_state == 1 and _front.animation == WALK_FRONT:
			var frame_count := _front.sprite_frames.get_frame_count(WALK_FRONT)
			_walk_phase = fposmod((_front.frame + _front.frame_progress) / frame_count, 1.0)
		_motion_state = int(moving)
		_select_animation(_front, WALK_FRONT, IDLE_FRONT, moving)
		if _back.visible:
			_select_animation(_back, WALK_BACK, IDLE_BACK, moving)
	var pace := speed / (STRIDE * _stature) if moving else 0.0
	if _front.animation == WALK_FRONT:
		_front.speed_scale = pace
	if _back.visible and _back.animation == WALK_BACK:
		_back.speed_scale = pace


func deactivate() -> void:
	_front.stop()
	_back.stop()
	hide()


func _select_animation(
	sprite: AnimatedSprite3D, walk: StringName, idle: StringName, moving: bool
) -> void:
	var animation := walk if moving else idle
	if not _has_frames(sprite, animation):
		animation = idle if moving else walk
	sprite.visible = _has_frames(sprite, animation)
	if not sprite.visible:
		return
	sprite.play(animation)
	sprite.speed_scale = 1.0
	if animation == walk:
		var frame_position := _walk_phase * sprite.sprite_frames.get_frame_count(animation)
		sprite.set_frame_and_progress(floori(frame_position), fposmod(frame_position, 1.0))
	_align_feet(sprite)


static func _has_frames(sprite: AnimatedSprite3D, animation: StringName) -> bool:
	var frames := sprite.sprite_frames
	return frames != null and frames.has_animation(animation) and frames.get_frame_count(animation) > 0


static func _align_feet(sprite: AnimatedSprite3D) -> void:
	if _has_frames(sprite, sprite.animation):
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture:
			sprite.offset.y = texture.get_height() * 0.5
