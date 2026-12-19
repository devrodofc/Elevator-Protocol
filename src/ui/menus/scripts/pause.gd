extends CanvasLayer

## Esc: confirmação aberta → cancela; opções abertas → volta à pausa; pausa aberta → retoma.
## "Menu principal" e "Sair do jogo" pedem confirmação. `main_menu_button` e `quit_button`
## são os "Sim" dessa confirmação: emitir `pressed` neles executa a ação direto.
## "Pular cena" só aparece onde a cena liga `set_skip_enabled` (Prólogo): retoma e emite
## `skip_requested`. Telas com saída própria (final, Game Over) entram no grupo BLOCKERS e, enquanto
## visíveis, o Esc não pausa sobre elas. O mouse fica livre no menu e volta ao modo anterior.

signal skip_requested

const BLOCKERS := &"pause_blockers"

var _confirm_origin: Control
var _mouse_before: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

@onready var overlay: Control = $Overlay
@onready var options_pause: Control = $OptionsPause
@onready var confirm: Control = $Confirm

@onready var continue_button: BaseButton = $Overlay/Center/Panel/Content/Actions/Continue
@onready var skip_button: BaseButton = $Overlay/Center/Panel/Content/Actions/Skip
@onready var options_button: BaseButton = $Overlay/Center/Panel/Content/Actions/Options
@onready var main_menu_entry: BaseButton = $Overlay/Center/Panel/Content/Actions/MainMenu
@onready var quit_entry: BaseButton = $Overlay/Center/Panel/Content/Actions/Quit

@onready var confirm_title: Label = $Confirm/Center/Panel/Content/Title
@onready var confirm_message: Label = $Confirm/Center/Panel/Content/Message
@onready var main_menu_button: BaseButton = $Confirm/Center/Panel/Content/Buttons/ConfirmMenu
@onready var quit_button: BaseButton = $Confirm/Center/Panel/Content/Buttons/ConfirmQuit
@onready var cancel_button: BaseButton = $Confirm/Center/Panel/Content/Buttons/Cancel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	overlay.hide()
	options_pause.hide()
	confirm.hide()
	options_pause.back_requested.connect(close_options)

	continue_button.pressed.connect(resume_game)
	continue_button.set_meta(&"sfx_press", false) # fechar o pause já soa (F02, em resume_game)
	skip_button.pressed.connect(skip_scene)
	skip_button.set_meta(&"sfx_press", false) # skip_scene fecha pelo resume_game, que já soa
	options_button.pressed.connect(open_options)
	main_menu_entry.pressed.connect(confirm_main_menu)
	quit_entry.pressed.connect(confirm_quit)
	main_menu_button.pressed.connect(go_to_main_menu)
	quit_button.pressed.connect(quit_game)
	cancel_button.pressed.connect(close_confirm)
	for button: BaseButton in [
		continue_button,
		skip_button,
		options_button,
		main_menu_entry,
		quit_entry,
		main_menu_button,
		quit_button,
		cancel_button,
	]:
		button.mouse_entered.connect(_hover_focus.bind(button))


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_escape()


## Controle: Start faz o mesmo que o Esc; B também, mas só com o menu de pausa aberto.
func _unhandled_input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button == null or not button.pressed:
		return
	var menu_open := confirm.visible or options_pause.visible or overlay.visible
	if button.button_index == JOY_BUTTON_START or (menu_open and button.button_index == JOY_BUTTON_B):
		_escape()


func _escape() -> void:
	if confirm.visible:
		close_confirm()
	elif options_pause.visible:
		close_options()
	elif overlay.visible:
		resume_game()
	elif is_blocked():
		return
	else:
		pause_game()

	get_viewport().set_input_as_handled()


func pause_game() -> void:
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	overlay.show()
	get_tree().paused = true
	continue_button.grab_focus()
	_play(&"F02")


func resume_game() -> void:
	var was_open := overlay.visible or options_pause.visible or confirm.visible
	confirm.hide()
	options_pause.hide()
	overlay.hide()
	_release_focus()
	get_tree().paused = false
	if was_open:
		_play(&"F02")
	if was_open and Input.mouse_mode != _mouse_before:
		Input.mouse_mode = _mouse_before


## Sprint 45.6: abrir/fechar o pause (F02, o mesmo clique de Configurações), pela voz da interface (toca com o jogo pausado).
func _play(id: StringName) -> void:
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_id(id, 0.0, 1.0, true)


## Mostra (Prólogo) ou esconde o "Pular cena" do menu.
func set_skip_enabled(enabled: bool) -> void:
	skip_button.visible = enabled


## Retoma e pede à cena que pule (o que o Esc fazia no Prólogo).
func skip_scene() -> void:
	resume_game()
	skip_requested.emit()


## Uma tela com saída própria (final, Game Over) está visível: Esc fica com ela.
func is_blocked() -> bool:
	for node in get_tree().get_nodes_in_group(BLOCKERS):
		var layer := node as CanvasLayer
		if layer and layer.visible and layer.is_inside_tree():
			return true
		var item := node as CanvasItem
		if item and item.is_visible_in_tree():
			return true
	return false


func open_options() -> void:
	overlay.hide()
	options_pause.refresh()
	options_pause.show()
	options_pause.focus_first()
	get_tree().paused = true


func close_options() -> void:
	options_pause.hide()
	overlay.show()
	get_tree().paused = true
	options_button.grab_focus()


func confirm_main_menu() -> void:
	_open_confirm(
		main_menu_entry,
		tr("Voltar ao menu principal?"),
		tr("O andamento desde o último salvamento será perdido."),
		main_menu_button,
	)


func confirm_quit() -> void:
	_open_confirm(
		quit_entry,
		tr("Deseja sair do jogo?"),
		tr("O andamento desde o último salvamento será perdido."),
		quit_button,
	)


func close_confirm() -> void:
	confirm.hide()
	overlay.show()
	get_tree().paused = true
	if _confirm_origin:
		_confirm_origin.grab_focus()


func go_to_main_menu() -> void:
	if CampaignRun.is_replay():
		CampaignRun.return_from_replay()
		return
	_hide_global_dialogue()
	get_tree().paused = false
	get_tree().change_scene_to_file(CampaignRun.URBAN_MENU_SCENE)


func quit_game() -> void:
	get_tree().paused = false
	get_tree().quit()


## Mesmo painel para as duas saídas; só o "Sim" da ação pedida fica visível.
func _open_confirm(origin: Control, title: String, message: String, accept: BaseButton) -> void:
	_confirm_origin = origin
	confirm_title.text = title
	confirm_message.text = message
	main_menu_button.visible = accept == main_menu_button
	quit_button.visible = accept == quit_button
	overlay.hide()
	confirm.show()
	get_tree().paused = true
	# "Não" primeiro: Enter por engano não descarta o andamento.
	cancel_button.grab_focus()


func _hover_focus(button: BaseButton) -> void:
	if button.is_visible_in_tree():
		button.grab_focus()


func _release_focus() -> void:
	var owner_control := get_viewport().gui_get_focus_owner()
	if owner_control and is_ancestor_of(owner_control):
		owner_control.release_focus()


func _hide_global_dialogue() -> void:
	var dialogue = get_node_or_null("/root/Dialogue")

	# clear_dialogue também encerra o wait_for_advance pendente da recepção
	if dialogue and dialogue.has_method("clear_dialogue"):
		dialogue.clear_dialogue()
	elif dialogue is CanvasLayer or dialogue is CanvasItem:
		dialogue.visible = false
