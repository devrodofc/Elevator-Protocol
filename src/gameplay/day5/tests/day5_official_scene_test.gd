extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_official_scene_test.gd
## D5-FINAL, Parte A: a recepção do Dia 5 herda a cena oficial (reception_3d.tscn) sem o fluxo
## dos dias normais. Vazia, sem botões de despacho, com a mesa oficial completa (livro, prancheta,
## painel, telefone, alarme, abajur, monitor) e a vista de mesa oficial. O tutorial WASD fica no
## centro inferior, longe do console do canto inferior esquerdo.

const Day5Reception = preload("res://src/gameplay/day5/scripts/day5_reception.gd")
const SCENE_PATH := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const OFFICIAL_PATH := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"

var failures: int = 0
var checks: int = 0
var scene: Node2D
var _finished: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_OFFICIAL_SCENE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _visible_sprites(room: Node) -> int:
	var count := 0
	for sprite: Sprite3D in room.find_children("*", "Sprite3D", true, false):
		if sprite.is_visible_in_tree():
			count += 1
	return count


func _visible_buttons(node: Node) -> Array[String]:
	var names: Array[String] = []
	for button: BaseButton in node.find_children("*", "BaseButton", true, false):
		if button.is_visible_in_tree():
			names.append(String(button.name))
	return names


func _scenario() -> void:
	var packed: PackedScene = load(SCENE_PATH)
	var base: PackedScene = packed.get_state().get_node_instance(0)
	_check(base != null and base.resource_path == OFFICIAL_PATH, "Herda reception_3d.tscn")
	scene = packed.instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(3)
	var room: Node3D = scene.room

	# Só o script do Dia 5 roda: nada do fluxo dos dias normais.
	_check(scene.get_script() == Day5Reception, "Raiz com o script do Dia 5")
	for name: String in ["DeskService", "HorrorDirector", "ScreenHUD", "ElevatorWatch", "Story"]:
		_check(scene.get_node_or_null(name) == null, "Sem %s" % name)
	_check(scene.find_child("StoryDirector", true, false) == null, "Sem StoryDirector")
	_check(scene.has_node("Pause"), "Menu de pausa oficial presente")
	_check(scene.has_node("RoomViewport/Room/StreetExterior"), "Rua oficial presente")
	_check(
		not (
			(scene.get_node("RoomViewport/Room/StreetExterior/Street/Pedestrians") as Node3D)
			. visible
		),
		"Sem pedestres"
	)
	_check(_visible_sprites(room) == 0, "Recepção vazia ao abrir")
	_check(_visible_buttons(scene).is_empty(), "Nenhum botão de despacho (Elevator 1/2/3)")
	_check(not scene.get_node("ElevatorUI/Selection").visible, "Seleção de elevador oculta")

	# Mesa oficial completa.
	var anchors: Node3D = room.get_node("ReceptionDesk/ServiceObjects")
	var desk: Node = scene.desk_props
	_check(desk.book != null and desk.book.get_parent() == anchors.get_node("BookRest"), "Livro")
	_check(
		desk.clipboard != null and desk.clipboard.get_parent() == anchors.get_node("ClipboardRest"),
		"Prancheta"
	)
	_check(desk.buttons.size() == 9, "Painel com 8 andares + Confirmar")
	for code: int in Day5Reception.PANEL_CODES:
		_check(desk.buttons.has(code), "Tecla %d" % code)
	var static_keys := true
	for key: StaticBody3D in desk.buttons.values():
		static_keys = static_keys and not key.available
		static_keys = static_keys and key.get_parent() == anchors.get_node("PanelRest")
	_check(static_keys, "Painel estático, sem despacho")
	_check(scene.phone != null and scene.phone == scene.devices.phone, "Telefone")
	_check(scene.devices.alarm != null, "Alarme do elevador")
	var dressing: Node = scene.get_node("DeskDressing")
	_check(dressing.lamp != null and dressing.monitor_screen != null, "Abajur e monitor")
	_check(not desk.status.visible, "Sem o status do painel")

	# Vista de mesa oficial.
	var camera: Camera3D = scene.seated_camera
	_check(camera.current, "Câmera de mesa ativa")
	_check(camera.position.is_equal_approx(Day5Reception.DESK_CAMERA_POSITION), "Posição oficial")
	_check(is_equal_approx(camera.rotation_degrees.x, -14.0), "Inclinação oficial")
	_check(is_equal_approx(camera.fov, 70.0), "FOV oficial")

	# Com o tempo, nada chega: nenhum visitante, ligação do roteiro ou Marta.
	await _frames(ceili((scene.thought_time * 2.0 + 3.0) * 60.0))
	_check(scene.stage == Day5Reception.Stage.CALL_READY, "Espera o clique no telefone")
	_check(_visible_sprites(room) == 0, "Ainda vazia depois de esperar")
	_check(not scene.devices.ringing, "Nenhuma ligação recebida")
	_check(_visible_buttons(scene).is_empty(), "Ainda sem botões")

	# O tutorial WASD fica no centro inferior, fora do canto do console.
	var size: Vector2 = scene.get_viewport().get_visible_rect().size
	var tutorial: Rect2 = scene.tutorial.get_global_rect()
	_check(absf(tutorial.get_center().x - size.x * 0.5) < 2.0, "Tutorial centralizado")
	_check(tutorial.position.y > size.y * 0.5, "Tutorial na parte inferior")
	_check(
		not tutorial.intersects(Rect2(0, size.y * 0.6, size.x * 0.3, size.y)), "Longe do console"
	)
	_check(not tutorial.intersects(scene.prompt.get_global_rect()), "Sem cobrir a dica")
	_finished = true
