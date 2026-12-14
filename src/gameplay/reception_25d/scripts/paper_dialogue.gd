extends Node3D
## A local instance of the original Dialogue, rendered onto paper in the world.
## Optional legacy canvas mode; the final game uses the world sprite with fixed_to_actor instead.
## Experimental scenes keep the world sprite's billboard by default.

const ArrowStyle = preload("res://src/gameplay/reception_25d/scripts/desk_camera_controls.gd")
const PAGE_ARROW_ACTIVE := Color("#FFD700")
const RIGHT_ANCHOR := Vector3(1.2, 0.2, 0.05)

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
var _safe_margin := 0.05
var _switch_hysteresis := 0.02
var _anchor_side := 1
var _scenery: Array[MeshInstance3D] = []
var _tail: MeshInstance3D
var _tail_mesh: ImmediateMesh
var _tail_material: StandardMaterial3D
var _call_panel: Control
var _room_view: Node2D
var _previous_page: Label
var _next_page: Label
var _pressed_page := 0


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
		_setup_world_board()
	dialogue.set_process_unhandled_input(false)
	paper = Sprite3D.new()
	paper.texture = viewport.get_texture()
	paper.pixel_size = 0.011 / 3.0 if fixed_to_actor else 0.014
	paper.texture_filter = (
		BaseMaterial3D.TEXTURE_FILTER_LINEAR if fixed_to_actor
		else BaseMaterial3D.TEXTURE_FILTER_NEAREST
	)
	paper.billboard = (
		BaseMaterial3D.BILLBOARD_DISABLED if fixed_to_actor else BaseMaterial3D.BILLBOARD_ENABLED
	)
	paper.shaded = false
	add_child(paper)
	if fixed_to_actor:
		# The original art reserved part of its width for the baked pointer.
		paper.scale.x = 0.82
		# Keep the 3D projection readable even when a room mesh is in front of the card.
		paper.no_depth_test = true
		_tail = MeshInstance3D.new()
		_tail.name = "BalloonTail"
		_tail_mesh = ImmediateMesh.new()
		_tail.mesh = _tail_mesh
		_tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tail_material = StandardMaterial3D.new()
		_tail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_tail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_tail_material.no_depth_test = true
		_tail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_tail_material.vertex_color_use_as_albedo = true
		paper.add_child(_tail)
	hide()


func _setup_world_board() -> void:
	process_priority = 1
	var presentation := get_viewport().get_parent()
	_room_view = presentation.get_node_or_null("RoomView") as Node2D
	var margin = presentation.get("balloon_safe_margin")
	var hysteresis = presentation.get("balloon_switch_hysteresis")
	if margin != null:
		_safe_margin = margin
		_switch_hysteresis = hysteresis
	viewport.size *= 3
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var board := dialogue.get_node("Board") as TextureRect
	# Retain the pixel-art body. The pointer is drawn separately in the world.
	var body := AtlasTexture.new()
	body.atlas = board.texture
	body.region = Rect2(110, 0, 750, 512)
	body.filter_clip = true
	board.texture = body
	board.size = Vector2(viewport.size)
	var border := ColorRect.new()
	border.color = Color8(59, 59, 59)
	border.position = Vector2(0, 101)
	border.size = Vector2(3, 142)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(border)
	_layout_label("NameLabel", Rect2(12, 7, 165, 18), 14)
	_layout_label("TextLabel", Rect2(12, 29, 165, 65), 12)
	_layout_label("SkipHint", Rect2(34, 96, 121, 11), 9)
	var hint := board.get_node("SkipHint") as Label
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue.page_navigation = true
	dialogue.show_continue_hint = false
	_previous_page = _page_arrow(board, "<", 12)
	_next_page = _page_arrow(board, ">", 157)
	add_to_group("world_dialogue_navigation")
	var body_text := board.get_node("TextLabel") as Label
	body_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	body_text.add_theme_constant_override("line_spacing", 5)


func _page_arrow(board: Control, glyph: String, x: float) -> Label:
	var arrow := Label.new()
	arrow.text = glyph
	arrow.position = Vector2(x, 94) * 3.0
	arrow.size = Vector2(20, 18) * 3.0
	arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.add_theme_font_override("font", ArrowStyle.FONT)
	arrow.add_theme_font_size_override("font_size", 16 * 3)
	arrow.add_theme_color_override("font_color", Color.BLACK)
	arrow.add_theme_color_override("font_outline_color", Color(0.18, 0.17, 0.15, 0.85))
	arrow.add_theme_constant_override("outline_size", 2)
	board.add_child(arrow)
	arrow.hide()
	return arrow


func _layout_label(path: String, rect: Rect2, font_size: int) -> void:
	var label := dialogue.get_node("Board/" + path) as Label
	label.add_theme_font_size_override("font_size", font_size * 3)
	label.position = rect.position * 3.0
	label.size = rect.size * 3.0


func present(entry: Dictionary, visitor: Node3D, sprite: Sprite3D, view_camera: Camera3D) -> void:
	actor = visitor
	camera = view_camera
	var used := sprite.texture.get_image().get_used_rect()
	var top: float = sprite.texture.get_height() * 0.5 - used.position.y
	var head: float = sprite.position.y + top * sprite.pixel_size * sprite.scale.y
	_head_height = head
	position = Vector3(1.55, maxf(2.55, head + 0.35), 0)
	if fixed_to_actor:
		position = Vector3.UP * head + RIGHT_ANCHOR
	var speech: NPCDialogue = entry.get("dialogue")
	Dialogue.clear_dialogue()
	if screen_space:
		_screen_owner = self
		_place_board()
	if fixed_to_actor and not screen_space:
		_pressed_page = 0
		dialogue.show_continue_hint = false
		var presentation := get_viewport().get_parent()
		var story = presentation.get("story")
		if story and entry.has("visitor"):
			dialogue.show_continue_hint = presentation.claim_speech_hint(
				story._character_id(entry.visitor)
			)
	dialogue.display_dialogue(entry.get("nome", ""), speech.texto if speech else "")
	show()
	if fixed_to_actor and not screen_space:
		var hud := get_viewport().get_parent().get_node_or_null("ScreenHUD")
		if hud:
			_call_panel = hud.get("_call_box") as Control
		paper.hide()
		_anchor_side = 1
		_scenery.clear()
		for mesh: MeshInstance3D in actor.get_parent().find_children(
			"*", "MeshInstance3D", true, false
		):
			if mesh.name != "BalloonTail":
				_scenery.append(mesh)
		_update_world_anchor()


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


## A left click on the projected balloon works like Space (finish typing, page or continue).
func click_advances(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not click.pressed:
		var handled := _pressed_page != 0
		_pressed_page = 0
		if handled:
			_update_navigation(click.position)
		return handled
	if modal or not is_visible_in_tree() or not contains_screen_point(click.position):
		return false
	var controls := get_viewport().get_parent().get_node_or_null("ScreenHUD/DeskCameraControls")
	if controls and controls.reserves_pointer(click.position):
		return false
	var direction := navigation_at(click.position)
	if direction:
		_pressed_page = direction
		dialogue.browse(direction)
		_update_navigation(click.position)
	else:
		var over_call := (
			is_instance_valid(_call_panel) and _call_panel.visible
			and _call_panel.get_global_rect().has_point(click.position)
		)
		var over_other_arrow := get_tree().get_nodes_in_group("world_dialogue_navigation").any(
			func(other: Node) -> bool:
				return other != self and other.navigation_at(click.position) != 0
		)
		if over_call or over_other_arrow:
			return false
		forward_input(advance_event())
	return true


func navigation_at(point: Vector2) -> int:
	if _previous_page == null or modal or not contains_screen_point(point):
		return 0
	var room_point := _room_view.get_global_transform_with_canvas().affine_inverse() * point
	var plane := Plane(paper.global_basis.z.normalized(), paper.global_position)
	var hit: Variant = plane.intersects_ray(
		camera.project_ray_origin(room_point), camera.project_ray_normal(room_point)
	)
	if hit == null:
		return 0
	var local := paper.to_local(hit)
	var texel := Vector2(local.x, -local.y) / paper.pixel_size + Vector2(viewport.size) * 0.5
	if _previous_page.get_rect().has_point(texel) and dialogue.can_browse(-1):
		return -1
	if _next_page.get_rect().has_point(texel) and dialogue.can_browse(1):
		return 1
	return 0


func _update_navigation(point: Vector2) -> void:
	var hovered := navigation_at(point)
	for direction in [-1, 1]:
		var arrow := _previous_page if direction == -1 else _next_page
		arrow.visible = dialogue.can_browse(direction)
		var color := PAGE_ARROW_ACTIVE if direction in [hovered, _pressed_page] else Color.BLACK
		if arrow.get_theme_color("font_color") != color:
			arrow.add_theme_color_override("font_color", color)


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
	if not is_instance_valid(camera) or paper == null or viewport == null \
			or (fixed_to_actor and not paper.is_visible_in_tree()):
		return false
	var room_view := get_viewport().get_parent().get_node_or_null("RoomView") as Node2D
	if room_view == null:
		return false
	if fixed_to_actor:
		var point := room_view.get_global_transform_with_canvas().affine_inverse() * screen_point
		var corners := _projected_corners(paper.global_position)
		return not corners.is_empty() and Geometry2D.is_point_in_polygon(point, corners)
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
	elif fixed_to_actor and is_visible_in_tree() and is_instance_valid(camera):
		_update_world_anchor()
		_update_navigation(get_tree().root.get_mouse_position())


func _projected_corners(center: Vector3) -> PackedVector2Array:
	var points := PackedVector2Array()
	var half := Vector2(viewport.size) * paper.pixel_size * 0.5
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var world: Vector3 = center + paper.global_basis.x * corner.x * half.x \
			+ paper.global_basis.y * corner.y * half.y
		if camera.is_position_behind(world):
			return PackedVector2Array()
		points.append(camera.unproject_position(world))
	return points


func _projected_bounds(center: Vector3) -> Rect2:
	var points := _projected_corners(center)
	if points.is_empty():
		return Rect2()
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds


func _update_world_anchor() -> void:
	var screen := camera.get_viewport().get_visible_rect()
	var call := Rect2()
	if _room_view:
		var to_room := _room_view.get_global_transform_with_canvas().affine_inverse()
		screen = screen.intersection(to_room * _room_view.get_viewport_rect())
		if is_instance_valid(_call_panel) and _call_panel.visible:
			call = to_room * _call_panel.get_global_rect()

	var right_bounds := _projected_bounds(_anchor_center(1))
	var left_bounds := _projected_bounds(_anchor_center(-1))
	var right := _frame_clearance(right_bounds, screen)
	var left := _frame_clearance(left_bounds, screen)
	var right_blocked := _anchor_blocked(1, right_bounds, call)
	var left_blocked := _anchor_blocked(-1, left_bounds, call)
	var threshold := _switch_hysteresis * screen.size.x
	var reserve := _safe_margin * screen.size.x
	var right_edge := _horizontal_clearance(right_bounds, screen)
	var left_edge := _horizontal_clearance(left_bounds, screen)
	var side := _anchor_side
	# A fully framed card wins over a clipped card, regardless of the obstruction heuristic.
	if right < 0.0 or left < 0.0:
		if right != left:
			side = 1 if right > left else -1
	elif side == 1 and right_edge < reserve and left_edge > right_edge + threshold:
		side = -1
	elif side == -1 and left_edge < reserve and right_edge > left_edge + threshold:
		side = 1
	elif right_blocked and not left_blocked and left_edge >= reserve + threshold:
		side = -1
	elif not right_blocked and right_edge >= reserve + threshold:
		side = 1

	if side != _anchor_side or not paper.visible:
		paper.hide()
		_anchor_side = side
		position.x = RIGHT_ANCHOR.x * side
		_update_tail(side)
		paper.show()
	var board := dialogue.get_node("Board") as Control
	_tail_material.albedo_color.a = board.modulate.a


func _anchor_center(side: int) -> Vector3:
	return actor.to_global(
		Vector3(RIGHT_ANCHOR.x * side, _head_height + RIGHT_ANCHOR.y, RIGHT_ANCHOR.z)
	)


func _frame_clearance(bounds: Rect2, screen: Rect2) -> float:
	if not bounds.has_area():
		return -INF
	return minf(
		_horizontal_clearance(bounds, screen),
		minf(bounds.position.y - screen.position.y, screen.end.y - bounds.end.y)
	)


func _horizontal_clearance(bounds: Rect2, screen: Rect2) -> float:
	return minf(bounds.position.x - screen.position.x, screen.end.x - bounds.end.x)


func _anchor_blocked(side: int, bounds: Rect2, call: Rect2) -> bool:
	if not bounds.has_area() or bounds.intersects(call):
		return true
	var center := _anchor_center(side)
	# Check the full physical card and pointer against authored meshes, including moving panels.
	var half := Vector2(viewport.size) * paper.pixel_size * 0.5
	var local_box := AABB(
		Vector3(-half.x - (0.08 if side == 1 else 0.0), -half.y, -0.012),
		Vector3(half.x * 2.0 + 0.08, half.y * 2.0, 0.024)
	)
	var world_box := Transform3D(paper.global_basis, center) * local_box
	var tip := center + paper.global_basis * Vector3(-side * (half.x + 0.08), -0.32, 0.002)
	var silhouette := bounds.expand(camera.unproject_position(tip))
	for mesh in _scenery:
		if is_instance_valid(mesh) and mesh.is_visible_in_tree() and mesh.mesh != null:
			if world_box.intersects(mesh.global_transform * mesh.get_aabb()):
				return true
	for person in actor.get_parent().get_children():
		var sprite := person.get_node_or_null("TestVisitor") as Sprite3D
		if sprite == null or not sprite.is_visible_in_tree() or sprite.texture == null:
			continue
		var top := sprite.position.y + sprite.texture.get_height() * sprite.pixel_size * 0.5
		var face_height := _head_height if person == actor else top
		var face: Vector3 = person.to_global(Vector3.UP * (face_height - 0.18))
		if camera.is_position_behind(face):
			continue
		var corner := camera.global_basis.x * 0.18 + Vector3.UP * 0.22
		var face_rect := Rect2(camera.unproject_position(face - corner), Vector2.ZERO)
		face_rect = face_rect.expand(camera.unproject_position(face + corner))
		if silhouette.intersects(face_rect):
			return true
	return false


func _update_tail(side: int) -> void:
	var edge := -side * viewport.size.x * paper.pixel_size * 0.5
	_tail_mesh.clear_surfaces()
	_tail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _tail_material)
	_tail_mesh.surface_set_color(Color8(251, 251, 251))
	_tail_mesh.surface_add_vertex(Vector3(edge + side * 0.02, -0.08, 0.002))
	_tail_mesh.surface_add_vertex(Vector3(edge + side * 0.02, -0.26, 0.002))
	_tail_mesh.surface_add_vertex(Vector3(edge - side * 0.08, -0.32, 0.002))
	_tail_mesh.surface_end()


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
