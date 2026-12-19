extends Resource
## Perfil visual compartilhado pelas duas calçadas.

const PaperAnimation = preload("res://src/gameplay/reception_25d/scripts/paper_animation.gd")

@export var paper_animation: PaperAnimation

## Fonte da pose original quando não há perfil PAPER dedicado.
@export var frames: SpriteFrames
@export_range(0.001, 0.1, 0.0001, "suffix:m/px") var pixel_size := 0.0075


var _fallback: PaperAnimation


func animation_profile() -> PaperAnimation:
	if paper_animation:
		return paper_animation
	if not _fallback and frames:
		for animation in [&"idle_front", &"walk_front"]:
			if frames.has_animation(animation) and frames.get_frame_count(animation) > 0:
				_fallback = PaperAnimation.new()
				_fallback.base_texture = frames.get_frame_texture(animation, 0)
				break
	return _fallback
