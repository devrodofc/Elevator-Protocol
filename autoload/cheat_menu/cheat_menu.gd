extends CanvasLayer
## Atalhos de desenvolvimento. Cada salto abre uma campanha temporária independente.

const FONTE := preload("res://assets/fonts/pixeloid_sans.ttf")
const FONTE_BOLD := preload("res://assets/fonts/pixeloid_sans_bold.ttf")
const DAY5_RECEPTION_SCENE := "res://src/gameplay/day5/scenes/day5_reception.tscn"

var _root: Control
var _first_button: Button
var _temporary_directory: DirAccess
var _switching := false
## Estado de pausa antes de abrir (ex.: aberta por cima do menu de pause)
var _was_paused: bool = false


func _ready() -> void:
	layer = 100 # acima do pause (10) e da transição (50)
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.is_debug_build():
		set_process_input(false)
		set_process_unhandled_key_input(false)
		return
	_build_ui()
	_root.hide()
	get_tree().scene_changed.connect(_on_scene_changed)


func is_open() -> bool:
	return is_instance_valid(_root) and _root.visible


func _input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close()


func _can_use() -> bool:
	if not OS.is_debug_build() or _switching or CampaignRun.is_replay() or SceneTransition.is_busy():
		return false
	var scene := get_tree().current_scene
	if scene == null:
		return false
	var desk = scene.get("desk")
	if is_instance_valid(desk) and not desk.modal.kind.is_empty():
		return false
	if not get_tree().root.get_embedded_subwindows().is_empty():
		return false
	for path in ["SaveSelection", "StageSelection", "Overlay/Panels"]:
		var panel := scene.get_node_or_null("MainMenuInterface/" + path) as Control
		if panel and panel.is_visible_in_tree():
			return false
	return true


func open() -> void:
	if is_open() or not _can_use():
		return
	_was_paused = get_tree().paused
	get_tree().paused = true
	_root.show()
	_first_button.grab_focus()


func close() -> void:
	if is_open():
		_root.hide()
		get_tree().paused = _was_paused


func go_to_day(dia: int) -> void:
	if dia >= 1 and CampaignRun.schedule_for_day(dia) != null:
		_start_isolated(dia)


func _start_isolated(day: int) -> void:
	if not _can_use():
		return
	# Even from an active campaign, only this disposable store is written.
	var directory := DirAccess.create_temp("elevator-cheat")
	if directory == null:
		push_warning("Não foi possível criar a sessão temporária do CheatMenu.")
		return
	var save := CampaignSaveStore.new(directory.get_current_dir())
	var result := save.create_campaign(1, true)
	var checkpoints := CampaignSaveStore.CHECKPOINTS
	for previous_day in day:
		if result.error != OK:
			break
		var history := {} if previous_day == 0 else {"day": previous_day}
		result = save.register_checkpoint(1, checkpoints[previous_day + 2], history)
	if result.error == OK:
		result = CampaignRun.continue_slot(1, save)
	if result.error != OK:
		push_warning("CheatMenu: " + result.message)
		return
	_temporary_directory = directory
	_finish_departure()


func go_to_menu() -> void:
	if not _can_use():
		return
	var scene := get_tree().current_scene
	if scene.has_method("cancel_preview"):
		scene.cancel_preview()
	_finish_departure()
	SceneTransition.transition_to(CampaignRun.URBAN_MENU_SCENE)


## Entrada isolada do Dia 5 (day5_reception), sem campanha: a ligação é da sprint 44.
func go_to_day5_scene() -> void:
	if not _can_use():
		return
	_finish_departure()
	SceneTransition.transition_to(DAY5_RECEPTION_SCENE)


## Homologação dos finais de fuga: grava a escolha do Geraldo no Dia 4 (geraldo_d4: "S" = -1,
## "X" = 999, os códigos do CampaignState) e abre o Dia 5 (cena), sem jogar o Dia 4.
func go_to_day5_scene_with_geraldo(choice: String) -> void:
	if not _can_use() or choice not in ["S", "X"]:
		return
	CampaignState.set_choice(CampaignState.GERALDO_D4, -1 if choice == "S" else 999)
	go_to_day5_scene()


## Homologação da mochila de Lucas: grava a escolha dele no Dia 2 (lucas_d2: "S" = -1, "X" = 999)
## e abre o Dia 5 (cena), sem jogar o Dia 2.
func go_to_day5_scene_with_lucas(choice: String) -> void:
	if not _can_use() or choice not in ["S", "X"]:
		return
	CampaignState.set_choice(CampaignState.LUCAS_D2, -1 if choice == "S" else 999)
	go_to_day5_scene()


func _finish_departure() -> void:
	_switching = true
	_root.hide()
	get_tree().paused = false
	Dialogue.clear_dialogue()
	Audio.stop_loop()
	Audio.stop_music()
	for child in Audio.get_children():
		if child is AudioStreamPlayer:
			child.stop()
	MusicMenu.stop_music()


func _on_scene_changed() -> void:
	_switching = false
	if get_tree().current_scene.scene_file_path == CampaignRun.URBAN_MENU_SCENE:
		_temporary_directory = null


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP # bloqueia cliques no jogo por baixo
	add_child(_root)

	var fundo := ColorRect.new()
	fundo.color = Color(0.0, 0.0, 0.0, 0.75)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(fundo)

	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(centro)

	var painel := PanelContainer.new()
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.08, 0.08, 0.1)
	estilo.border_color = Color(0.75, 0.1, 0.1)
	estilo.set_border_width_all(2)
	estilo.set_content_margin_all(14)
	painel.add_theme_stylebox_override("panel", estilo)
	centro.add_child(painel)

	var lista := VBoxContainer.new()
	lista.add_theme_constant_override("separation", 6)
	painel.add_child(lista)

	var titulo := Label.new()
	titulo.text = "CHEATS"
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titulo.add_theme_font_override("font", FONTE_BOLD)
	titulo.add_theme_font_size_override("font_size", 16)
	titulo.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2))
	lista.add_child(titulo)

	_first_button = _add_button(lista, "Tutorial", _start_isolated.bind(0))
	for day in range(1, CampaignSaveStore.Format.FINAL_DAY + 1):
		var button := _add_button(lista, "Dia %d" % day, go_to_day.bind(day))
		button.disabled = CampaignRun.schedule_for_day(day) == null
	_add_button(lista, "Dia 5 (cena)", go_to_day5_scene)
	_add_button(lista, tr("Dia 5 · Geraldo S"), go_to_day5_scene_with_geraldo.bind("S"))
	_add_button(lista, tr("Dia 5 · Geraldo X"), go_to_day5_scene_with_geraldo.bind("X"))
	_add_button(lista, "Dia 5 · Lucas S", go_to_day5_scene_with_lucas.bind("S"))
	_add_button(lista, "Dia 5 · Lucas X", go_to_day5_scene_with_lucas.bind("X"))
	_add_button(lista, "Menu inicial", go_to_menu)

	var dica := Label.new()
	dica.text = "[Esc] fechar"
	dica.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dica.add_theme_font_override("font", FONTE)
	dica.add_theme_font_size_override("font_size", 8)
	dica.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	lista.add_child(dica)


func _add_button(parent: Control, texto: String, acao: Callable) -> Button:
	var botao := Button.new()
	botao.text = texto
	botao.custom_minimum_size = Vector2(170, 22)
	botao.focus_mode = Control.FOCUS_ALL
	botao.add_theme_font_override("font", FONTE)
	botao.add_theme_font_size_override("font_size", 10)
	botao.pressed.connect(acao)
	parent.add_child(botao)
	return botao
