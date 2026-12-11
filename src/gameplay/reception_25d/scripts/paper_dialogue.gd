extends Node3D
## A local instance of the original Dialogue, rendered onto paper in the world.
## Optional legacy canvas mode; the final game uses the world sprite with fixed_to_actor instead.
## Experimental scenes keep the world sprite's billboard by default.

## Off by default: the experimental scenes and their tests keep the paper in the world.
static var screen_space: bool = false
## Paper that currently shows its text in the global Dialogue (screen_space only).
static var _screen_owner: Node3D = null

var viewport: SubViewport
var dialogue: CanvasLayer
var paper: Sprite3D
var actor: Node3D
var camera: Camera3D
var modal: bool = false
## Set before entering the tree; experimental scenes keep their billboard presentation.
var fixed_to_actor: bool = false
var _head_height: float = 2.4
var _board: Control
var _board_home: Vector2


func _ready() -> void:
	if screen_space:
		dialogue = get_node("/root/Dialogue") as CanvasLayer
		_board = dialogue.get_node("Board") as Control
		_board_home = _board.position
		hide()
		return
	viewport = SubViewport.new()
	viewport.size = Vector2i(189, 113)
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_disable_input = true
	add_child(viewport)
	dialogue = load("res://autoload/dialogue/dialogue.tscn").instantiate()
	viewport.add_child(dialogue)
	dialogue.get_node("Board").position = Vector2.ZERO
	if fixed_to_actor:
		# Remove grayscale coverage before it is baked into the small viewport texture.
		# Duplicate the fonts so the original 2D dialogue and its layout stay untouched.
		for name in ["NameLabel", "TextLabel", "SkipHint"]:
			var label: Label = dialogue.get_node("Board/" + name)
			var original: FontFile = label.get("theme_override_fonts/font")
			var pixel_font := original.duplicate() as FontFile
			pixel_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
			pixel_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
			pixel_font.oversampling = 1.0
			label.add_theme_font_override("font", pixel_font)
	dialogue.set_process_unhandled_input(false)
	paper = Sprite3D.new()
	paper.texture = viewport.get_texture()
	paper.pixel_size = 0.011 if fixed_to_actor else 0.014
	paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	paper.billboard = (
		BaseMaterial3D.BILLBOARD_DISABLED if fixed_to_actor else BaseMaterial3D.BILLBOARD_ENABLED
	)
	paper.shaded = false
	add_child(paper)
	hide()


func present(entry: Dictionary, visitor: Node3D, sprite: Sprite3D, view_camera: Camera3D) -> void:
	actor = visitor
	camera = view_camera
	var used := sprite.texture.get_image().get_used_rect()
	var head: float = sprite.position.y + (sprite.texture.get_height() * 0.5 - used.position.y) * sprite.pixel_size * sprite.scale.y
	_head_height = head
	position = Vector3(1.55, maxf(2.55, head + 0.35), 0)
	if fixed_to_actor:
		position = Vector3(1.2, head + 0.2, 0.05)
	var speech: NPCDialogue = entry.get("dialogue")
	Dialogue.clear_dialogue()
	if screen_space:
		_screen_owner = self
		_place_board()
	dialogue.display_dialogue(entry.get("nome", ""), speech.texto if speech else "")
	show()


func clear() -> void:
	if screen_space:
		# Only the paper that owns the global box may close it (another speaker may be talking).
		if _screen_owner == self:
			_screen_owner = null
			if is_instance_valid(dialogue):
				dialogue.clear_dialogue()
				_board.position = _board_home
		hide()
		return
	if is_instance_valid(dialogue):
		dialogue.clear_dialogue()
	hide()


func forward_input(event: InputEvent) -> void:
	if visible and not modal:
		# RoomView does not forward input. Preserve the original pagination semantics.
		dialogue._unhandled_input(event)
		if event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()


## A left click on the balloon works like Space (complete the typing, next page, continue). The room is drawn
## through RoomView, so the click is tested against the balloon's corners projected on screen.
func click_advances(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	if modal or not is_visible_in_tree() or not contains_screen_point(click.position):
		return false
	forward_input(advance_event())
	return true


## Synthetic "ui_accept" press, the action the Dialogue scene listens to.
static func advance_event() -> InputEventAction:
	var accept := InputEventAction.new()
	accept.action = &"ui_accept"
	accept.pressed = true
	return accept


## True when screen_point (main viewport coordinates) falls on the balloon as drawn on screen.
func contains_screen_point(screen_point: Vector2) -> bool:
	if screen_space:
		return _board != null and _board.get_global_rect().has_point(screen_point)
	if paper == null or viewport == null or not is_instance_valid(camera):
		return false
	var room_view := get_viewport().get_parent().get_node_or_null("RoomView") as Node2D
	if room_view == null:
		return false
	var half := Vector2(viewport.size) * paper.pixel_size * 0.5
	var right: Vector3 = paper.global_basis.x
	var up: Vector3 = paper.global_basis.y
	if paper.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
		right = camera.global_basis.x
		up = camera.global_basis.y
	var area := Rect2()
	var first := true
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var world: Vector3 = paper.global_position + right * corner.x * half.x + up * corner.y * half.y
		if camera.is_position_behind(world):
			return false
		var point: Vector2 = room_view.get_global_transform() * camera.unproject_position(world)
		if first:
			area = Rect2(point, Vector2.ZERO)
			first = false
		else:
			area = area.expand(point)
	return area.grow(4.0).has_point(screen_point)


func _process(_delta: float) -> void:
	if screen_space and visible and _screen_owner == self:
		_place_board()


## Balloon to the right of the speaker's head; its tail (left side) points at the face.
func _place_board() -> void:
	if not is_instance_valid(actor) or not is_instance_valid(camera) or _board == null:
		return
	var head_world: Vector3 = actor.global_position + Vector3.UP * (_head_height - 0.25)
	if camera.is_position_behind(head_world):
		return
	var room_view := get_viewport().get_parent().get_node_or_null("RoomView") as Node2D
	if room_view == null:
		return
	var screen: Vector2 = room_view.get_global_transform() * camera.unproject_position(head_world)
	var size: Vector2 = _board.size * _board.scale
	var visible_rect: Rect2 = _board.get_viewport_rect()
	var target := Vector2(screen.x + 26.0, screen.y - size.y * 0.7)
	target.x = clampf(target.x, 6.0, visible_rect.size.x - size.x - 6.0)
	# Upper band of the screen: never over the desk objects or the panel.
	target.y = clampf(target.y, 6.0, maxf(6.0, visible_rect.size.y * 0.42 - size.y))
	_board.position = _board.position.lerp(target, 0.35) if _board.position != _board_home else target


func _exit_tree() -> void:
	clear()
