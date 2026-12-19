extends Resource
## Art for a PAPER actor. Missing frames hold the idle pose for that side.

class Frame:
	var texture: ImageTexture
	var bottom_offset: float

@export var base_texture: Texture2D

@export_group("Front")
@export var front_idle: Texture2D
@export var front_walk_01: Texture2D
@export var front_walk_02: Texture2D

@export_group("Back")
@export var back_idle: Texture2D
@export var back_walk_01: Texture2D
@export var back_walk_02: Texture2D

@export_group("Narrative Poses")
## Textures that a scene can pass to the actor's set_special_texture().
@export var special_poses: Dictionary[StringName, Texture2D]

var _front_frames: Array[Frame]
var _back_frames: Array[Frame]


func frame(back: bool, step: int) -> Frame:
	if back:
		if _back_frames.is_empty():
			_back_frames = _prepare_side(back_idle, back_walk_01, back_walk_02, true)
		return _back_frames[step]
	if _front_frames.is_empty():
		_front_frames = _prepare_side(front_idle, front_walk_01, front_walk_02, false)
	return _front_frames[step]


func _prepare_side(
	idle: Texture2D, first: Texture2D, second: Texture2D, back: bool
) -> Array[Frame]:
	var rest := prepare_frame(idle, back)
	if not rest:
		rest = prepare_frame(base_texture, back)
	var walk_01 := prepare_frame(first, back)
	var walk_02 := prepare_frame(second, back)
	return [rest, walk_01 if walk_01 else rest, rest, walk_02 if walk_02 else rest]


static func prepare_frame(source: Texture2D, back := false) -> Frame:
	if not source:
		return null
	var image := source.get_image()
	if image == null or image.is_empty():
		return null
	var visible_pixels := image.get_used_rect()
	if not visible_pixels.has_area():
		return null
	# The plane is viewed through its reverse side. Compensate for the mirrored UVs.
	if back:
		image = image.duplicate() as Image
		image.flip_x()
	var result := Frame.new()
	# Keep the original 2D import settings. Actors share these runtime textures.
	result.texture = ImageTexture.create_from_image(image)
	result.bottom_offset = visible_pixels.end.y - image.get_height() * 0.5
	return result
