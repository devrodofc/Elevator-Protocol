extends SceneTree
## Clique como alternativa ao Espaço nas falas da recepção 3D: balão da Marta (projetado do mundo 3D), narração do
## tutorial e caixa de ligação. Um clique fora do balão não avança a fala.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_click_advance_test.gd

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	_finished(await _scenario(), "click advance")
	_finished(await _waiting_visitor(), "visitor awaiting a decision")
	print("CLICK_ADVANCE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func click(at: Vector2) -> void:
	for down in [true, false]:
		click_button(at, down)


func click_button(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = at
	event.global_position = at
	root.push_input(event, true)


## Screen point at the middle of a 3D balloon (the same projection the click test uses).
func balloon_center(scene, paper) -> Vector2:
	var room_view: Node2D = scene.get_node("RoomView")
	return room_view.get_global_transform() * paper.camera.unproject_position(paper.paper.global_position)


func _scenario() -> bool:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
	Presenter.dia_em_andamento = null
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene

	# Roteiro v4.1 D1-00A: Godofredo opens day 1 (Marta already said goodbye in the tutorial).
	# His opening balloon: wait for it, then a click outside must not advance it.
	var waited := 0
	while not scene.story.godofredo.paper.visible and waited < 60 * 60:
		await process_frame
		waited += 1
	check(scene.story.godofredo.paper.visible, "Godofredo speaks at the start of day 1")
	var paper = scene.story.godofredo.paper
	check(paper.dialogue._skip_hint.visible, "Godofredo's first speech shows the hint")
	check(not scene.claim_speech_hint("godofredo"), "Godofredo cannot claim the hint again")
	check(scene.claim_speech_hint("marta") and not scene.claim_speech_hint("marta"),
		"Each important character can claim the hint once")
	await _world_balloon(scene, paper)
	var center: Vector2 = balloon_center(scene, paper)
	check(paper.contains_screen_point(center), "The balloon center counts as a click on the balloon")
	var outside := Vector2(4.0, 356.0)
	check(not paper.contains_screen_point(outside), "A corner of the screen is not on the balloon")
	await frames(240)
	click(outside)
	await frames(20)
	check(paper.visible, "A click outside the balloon does not close the line")

	# Clicks on the balloon: complete the typing, then continue (the balloon closes or shows the next line).
	var text_label: Label = paper.dialogue.get_node("Board/TextLabel")
	var first_line: String = text_label.text
	var advanced := false
	for i in 6:
		click(balloon_center(scene, paper))
		await frames(12)
		if not paper.visible or text_label.text != first_line:
			advanced = true
			break
	check(advanced, "Clicking the balloon advances Marta's line")

	# Tutorial-style narration on the HUD: click completes the typing, then continues.
	var hud = scene.hud
	hud.show_narration("Teste de narração com clique.")
	await frames(2)
	click(Vector2(320, 180))
	await frames(2)
	check(hud._narration_done, "First click completes the narration typing")
	click(Vector2(320, 180))
	await frames(2)
	check(hud._advance, "Second click continues the narration")
	hud.narration.hide()

	# Phone call box: a click inside it completes the line; a click elsewhere does not.
	hud.show_call("Teste", "Uma fala longa de telefone para conferir que o clique completa a digitação na hora.")
	await frames(2)
	click(Vector2(600, 340))
	await frames(2)
	check(hud._call_text.visible_ratio < 1.0, "A click outside the call box does not skip the call")
	var box: Rect2 = hud._call_box.get_global_rect()
	click(box.get_center())
	await frames(3)
	check(hud._call_text.visible_ratio >= 1.0, "A click inside the call box completes the line")

	_long_dialogue(paper)
	Presenter.dia_em_andamento = null
	scene.queue_free()
	await frames(5)
	return true


func _waiting_visitor() -> bool:
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 1
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._service_help_done = false
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.story.set_process(false)
	for frame in 1200:
		if scene.stage == scene.Stage.AT_SERVICE:
			break
		await process_frame
	if scene.stage != scene.Stage.AT_SERVICE:
		scene.queue_free()
		await frames(3)
		return false
	var paper: Node3D = scene.desk.paper
	var camera = paper.camera
	var room: SubViewport = camera.get_viewport()
	var window_size := root.size
	paper.dialogue.chars_per_second = 0.0
	var line := "João chegou à recepção. A próxima seção abre às três. ".repeat(9).strip_edges()
	paper.dialogue.display_dialogue("João", line)
	var pages: PackedStringArray = paper.dialogue._pages.duplicate()
	check(pages.size() > 1 and "".join(pages) == line, "The visitor has a long paginated speech")
	await frames(2)
	click(page_arrow_center(scene, paper, paper._next_page))
	check(paper.dialogue._page == 1, "The right arrow advances the live speech")
	for page in range(2, pages.size()):
		paper.forward_input(paper.advance_event())
	await frames(2)
	check(
		paper._previous_page.visible and not paper._next_page.visible
		and not paper.dialogue._skip_hint.visible,
		"The last page of a common visitor has only the back arrow and no hint"
	)
	var completions := [0]
	paper.dialogue.finished.connect(func(): completions[0] += 1)
	var picker = scene.desk.picker
	var past := page_arrow_center(scene, paper, paper._previous_page)
	paper._update_navigation(Vector2(-1, -1))
	check(paper._previous_page.get_theme_color("font_color") == Color.BLACK, "Page arrow is black at rest")
	paper._update_navigation(past)
	check(paper._previous_page.get_theme_color("font_color") == Color("#FFD700"), "Page arrow is yellow on hover")
	click_button(past, true)
	paper._update_navigation(Vector2(-1, -1))
	check(paper._previous_page.get_theme_color("font_color") == Color("#FFD700"), "Held page arrow stays yellow")
	click_button(past, false)
	check(
		paper.dialogue.visible_page == pages.size() - 2 and paper.dialogue._page == pages.size() - 1
		and not picker._pending_click,
		"Clicking back reviews the prior page without reaching the desk"
	)
	var future := page_arrow_center(scene, paper, paper._next_page)
	click(future)
	check(
		paper.dialogue.visible_page == pages.size() - 1 and not picker._pending_click
		and completions[0] == 0 and not paper.dialogue._advance_requested,
		"Clicking forward restores the last page without completing the story again"
	)
	var lucas_line := NPCDialogue.new()
	lucas_line.texto = line
	paper.present({
		"nome": "Entregador",
		"visitor": preload("res://src/npcs/resources/birdTest.tres"),
		"dialogue": lucas_line,
	}, scene.actor, scene.visual, camera)
	var lucas_pages: int = paper.dialogue._pages.size()
	check(lucas_pages > 1, "Lucas has multiple pages under an alternate display name")
	for page in lucas_pages:
		check(not paper.dialogue._skip_hint.visible, "Lucas never displays the hint, including on the last page")
		if page < lucas_pages - 1:
			paper.forward_input(paper.advance_event())
	var version: int = paper.dialogue._dialogue_version
	var body: Label = paper.dialogue.get_node("Board/TextLabel")
	for resolution in [Vector2i(640, 360), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = resolution
		await frames(3)
		var hidden := 0
		var clipped := 0
		for angle in range(-25, 26):
			camera._directional_yaw = deg_to_rad(angle)
			await frames(1)
			var screen := Rect2(Vector2.ZERO, Vector2(room.size))
			hidden += int(not paper.paper.visible)
			clipped += int(not screen.encloses(paper._projected_bounds(paper.paper.global_position)))
		check(hidden == 0 and clipped == 0, "Visitor at %s: %d hidden and %d clipped" % [
			resolution, hidden, clipped
		])
		check(
			paper.dialogue._page == pages.size() - 1 and body.text == pages[-1]
			and body.visible_ratio == 1.0 and paper.dialogue._dialogue_version == version
			and scene.desk.result.is_empty(),
			"The completed last page remains intact while the desk waits"
		)
		check(paper.contains_screen_point(balloon_center(scene, paper)), "Last page remains clickable")
	scene.desk._open("book")
	await frames(12)
	scene.desk.modal.close()
	await frames(12)
	var board: Control = paper.dialogue.get_node("Board")
	check(
		board.modulate.a == 1.0 and paper.paper.visible and body.text == pages[-1],
		"The last page returns after closing the consultation"
	)
	var validator = load("res://src/shared/scripts/rule_validator.gd")
	var entry: Dictionary = scene.visit_entry
	var choice: int = validator.andar_esperado(
		entry.visitor, entry.dialogue, scene.session.day_number, scene.session.active_rules, entry
	)
	for frame in 600:
		if scene.desk._can_choose():
			break
		await process_frame
	scene.desk.select_floor(choice)
	await frames(2)
	check(scene.hud._status_box.visible, "The first selection shows the confirmation instruction")
	check(scene.desk.confirm.available, "A common visitor can confirm after reviewing the speech")
	scene.desk.confirm_selection()
	for frame in 1200:
		await process_frame
		if scene.session.served_count > 0:
			break
	check(scene.session.served_count == 1, "The first service completes normally")
	scene.desk.status.text = "Escolha · X: recusar · OK"
	await frames(2)
	check(not scene.hud._status_box.visible, "The selection and refusal instructions stay hidden")
	scene.desk.status.text = "Confirmar 2 em OK"
	await frames(2)
	check(not scene.hud._status_box.visible, "The confirmation instruction stays hidden")
	root.size = window_size
	scene.queue_free()
	await frames(3)
	return true


func page_arrow_center(scene: Node, paper: Node3D, arrow: Label) -> Vector2:
	var texel := arrow.get_rect().get_center() - Vector2(paper.viewport.size) * 0.5
	var local: Vector3 = Vector3(texel.x, -texel.y, 0.0) * paper.paper.pixel_size
	var projected: Vector2 = paper.camera.unproject_position(paper.paper.to_global(local))
	var room_view: Node2D = scene.get_node("RoomView")
	return room_view.get_global_transform_with_canvas() * projected


func _world_balloon(scene: Node, paper: Node3D) -> void:
	var camera = paper.camera
	var room: SubViewport = camera.get_viewport()
	var resize_from := root.size
	scene.director.set_process(false)
	var version: int = paper.dialogue._dialogue_version
	var pages: PackedStringArray = paper.dialogue._pages.duplicate()
	for resolution in [Vector2i(640, 360), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = resolution
		await frames(3)
		check(room.size == resolution, "Room viewport follows resize to %s" % resolution)
		for angle: float in [-25.0, 25.0, 0.0]:
			camera._directional_yaw = deg_to_rad(angle)
			await frames(1)
			check(absf(absf(paper.position.x) - 1.2) < 0.001, "Only fixed anchors are used")
			var expected := -1 if angle > 0.0 else 1
			check(paper._anchor_side == expected and paper.paper.visible, "Expected anchor is visible")
			var screen := Rect2(Vector2.ZERO, Vector2(room.size))
			check(
				screen.encloses(paper._projected_bounds(paper.paper.global_position)),
				"The fixed balloon is fully framed in the tested view"
			)
			check(
				paper.contains_screen_point(balloon_center(scene, paper)) == paper.paper.visible,
				"Click geometry follows the visible 3D balloon"
			)
	await _anchor_obstructions(paper)
	var switch_angle := 0.0
	for angle in range(1, 26):
		camera._directional_yaw = deg_to_rad(angle)
		await frames(1)
		if paper._anchor_side == -1:
			switch_angle = angle
			break
	check(switch_angle > 0.0, "The framing threshold switches to the left anchor")
	var holds_left := true
	for angle in [switch_angle - 0.2, switch_angle + 0.2, switch_angle - 0.2]:
		camera._directional_yaw = deg_to_rad(angle)
		await frames(1)
		holds_left = holds_left and paper._anchor_side == -1
	check(holds_left, "Rapid movement near the threshold does not retrigger the switch")
	camera._directional_yaw = 0.0
	await frames(2)
	check(
		paper.dialogue._dialogue_version == version and paper.dialogue._pages == pages,
		"Changing the anchor preserves the current dialogue"
	)
	root.size = resize_from
	scene.director.set_process(true)
	await frames(4)


func _anchor_obstructions(paper: Node3D) -> void:
	var room: Node3D = paper.actor.get_parent()
	# The physical queue (decision 35B) now stands behind the speaker; its faces also obstruct the
	# anchors. Hide the other visitors so this isolates the authored-mesh obstruction under test.
	for person in room.get_children():
		var sprite := person.get_node_or_null("TestVisitor") as Sprite3D
		if sprite != null and person != paper.actor:
			sprite.hide()
	var right := MeshInstance3D.new()
	right.mesh = BoxMesh.new()
	right.mesh.size = Vector3(0.2, 0.2, 0.2)
	room.add_child(right)
	right.global_position = paper.actor.to_global(paper.position)
	paper._scenery.append(right)
	await frames(1)
	check(paper._anchor_side == -1 and paper.paper.visible, "A solid mesh blocks the right anchor")

	var person := Node3D.new()
	var sprite: Sprite3D = paper.actor.get_node("TestVisitor").duplicate()
	person.add_child(sprite)
	room.add_child(person)
	person.global_position = paper.actor.to_global(Vector3(-1.2, 0.0, 0.05))
	await frames(1)
	check(
		paper.paper.visible and paper.dialogue.visible
		and paper.contains_screen_point(balloon_center(current_scene, paper)),
		"Two obstructed anchors keep the balloon visible and clickable"
	)
	person.hide()
	right.hide()
	await frames(1)
	check(paper._anchor_side == 1 and paper.paper.visible, "Safe right anchor returns")
	person.queue_free()
	right.queue_free()


func _long_dialogue(paper: Node3D) -> void:
	var dialogue: CanvasLayer = paper.dialogue
	var body: Label = dialogue.get_node("Board/TextLabel")
	var name: Label = dialogue.get_node("Board/NameLabel")
	var text := "  A recepção já abriu. Às três, João e Inês  verão a seção.\n".repeat(8)
	text += "á".repeat(280) + "\n  fim.  "
	var pages: PackedStringArray = dialogue._paginate(text)
	check(pages.size() > 1 and "".join(pages) == text, "Long Portuguese speech keeps all its text")
	var fit := true
	for page in pages:
		body.text = page
		fit = fit and body.get_line_count() <= body.get_visible_line_count()
		fit = fit and not page.begins_with("́")
	check(fit, "Every page fits the enlarged text layout")
	check(
		name.get_theme_font("font") != body.get_theme_font("font")
		and body.get_theme_font("font").has_char("ç".unicode_at(0))
		and body.get_theme_font("font").has_char("ã".unicode_at(0))
		and paper.viewport.size == Vector2i(567, 339),
		"Distinct name and body fonts, Portuguese glyphs and higher-resolution text"
	)


## A runtime error aborts only the scenario; count it instead of reporting failures=0.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
