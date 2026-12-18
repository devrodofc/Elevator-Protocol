extends SceneTree
## O clique sintético do controle (A) chega a um objeto real da recepção 3D (DeskPicker).
## Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##     XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" ELEVATOR_LOCALE=pt_BR \
##     godot --headless --fixed-fps 60 --path . -s res://tests/input/gamepad_click_reception_test.gd

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SCHEDULE := "res://src/gameplay/schedules/campaign/campaign_day1.tres"
const Interactable := preload("res://src/gameplay/reception_25d/scripts/desk_interactable.gd")

var _checks := 0
var _failures := 0
var _activations := 0


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _button(index: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = pressed
	Input.parse_input_event(event)


func _interactables(node: Node, found: Array[Interactable]) -> void:
	if node is Interactable:
		found.append(node)
	for child in node.get_children():
		_interactables(child, found)


func _run() -> void:
	var support := root.get_node_or_null(^"GamepadSupport")
	_check(support != null, "autoload GamepadSupport registrado")
	if support == null:
		_finish()
		return
	seed(4201)
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	presenter.dia_em_andamento = load(SCHEDULE)
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(30)
	_check(support.pointer_active() == false, "sem uso do controle: ponteiro inativo")
	var picker = scene.desk.picker
	var found: Array[Interactable] = []
	_interactables(scene, found)
	var target: Interactable = null
	var point := Vector2.ZERO
	for candidate in found:
		if not candidate.available or not candidate.is_visible_in_tree():
			continue
		var center: Vector3 = candidate.to_global(Vector3(0, 0.05, 0))
		if picker.camera.is_position_behind(center):
			continue
		var main: Vector2 = picker.main_position(picker.camera.unproject_position(center))
		if main.x >= 0.0 and picker.pick(main) == candidate:
			target = candidate
			point = main
			break
	_check(target != null, "há um objeto clicável sob o ponteiro (de %d)" % found.size())
	if target == null:
		_finish()
		return
	target.activated.connect(func() -> void: _activations += 1)
	# Uma inclinação do analógico liga o ponteiro; depois o cursor vai para o objeto.
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = 0.0
	Input.parse_input_event(motion)
	_button(JOY_BUTTON_X, true)
	_button(JOY_BUTTON_X, false)
	await _frames(2)
	_check(support.using_joypad, "botão do controle liga using_joypad")
	_check(support.pointer_active(), "recepção: ponteiro ativo")
	var window := Vector2(root.size)
	# Posição em pixels da janela (o clique real chega assim; o root aplica a escala do conteúdo).
	support.cursor = root.get_final_transform() * point
	support._move_pointer(Vector2.ONE)
	await _frames(3)
	_check(picker.hovered == target, "movimento sintético faz o objeto ficar em hover")
	_button(JOY_BUTTON_A, true)
	await _frames(3)
	_button(JOY_BUTTON_A, false)
	await _frames(3)
	_check(_activations == 1, "A ativa o objeto da recepção: %d ativação(ões)" % _activations)
	_check(not support._clicking, "A solto libera o clique")
	# O alvo achado é o livro de regras: ao abrir, o modal bloqueia o DeskPicker (esperado).
	_check(picker.blocked, "o objeto ativado abriu o modal (picker bloqueado)")
	_check(Rect2(Vector2.ZERO, window).has_point(support.cursor), "cursor dentro da janela")
	scene.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("GAMEPAD_CLICK_RECEPTION_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
