extends Node3D
## Figura PAPER compartilhada pelas calçadas do menu e da recepção.

const Look := preload("res://src/ui/menus/scripts/urban_pedestrian_look.gd")
const Paper := preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")

var _initial_phase := 0.0

@onready var _sprite: Paper = $Sprite


func configure(appearance: Look, height_scale: float, phase: float) -> void:
	var profile := appearance.animation_profile()
	_sprite.pixel_size = appearance.pixel_size * height_scale
	_sprite.paper_animations.assign([profile] if profile else [])
	_sprite.apply_visit_texture(profile.base_texture if profile else null)
	_initial_phase = phase


func animate(delta: float, speed: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not _sprite.has_paper_animation():
		return
	var facing := _sprite.facing_camera(camera)
	_sprite.update_paper_animation(delta, facing, speed)
	if _initial_phase > 0.0 and speed >= Paper.WALK_START_SPEED:
		var time := _initial_phase * Paper.WALK_STEPS / _sprite.walk_animation_fps
		_sprite.update_paper_animation(time, facing, speed)
		_initial_phase = 0.0


func deactivate() -> void:
	hide()
