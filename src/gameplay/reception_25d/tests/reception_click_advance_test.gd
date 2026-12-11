extends SceneTree
## Clique como alternativa ao Espaço nas falas da recepção 3D: balão da Marta (projetado do mundo 3D), narração do
## tutorial e caixa de ligação. Um clique fora do balão não avança a fala.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_click_advance_test.gd

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	_finished(await _scenario(), "click advance")
	print("CLICK_ADVANCE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func frames(count: int) -> void:
	for i in count:
		await process_frame


func click(at: Vector2) -> void:
	for down in [true, false]:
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

	# Marta's opening balloon: wait for it, then a click outside must not advance it.
	var waited := 0
	while not scene.marta.paper.visible and waited < 60 * 60:
		await process_frame
		waited += 1
	check(scene.marta.paper.visible, "Marta speaks at the start of day 1")
	var paper = scene.marta.paper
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

	Presenter.dia_em_andamento = null
	scene.queue_free()
	await frames(5)
	return true


## A runtime error aborts only the scenario; count it instead of reporting failures=0.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
