extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/ui/menus/tests/pause_menu_test.gd
## Menu de pausa: Esc e foco por teclado, confirmação das saídas e layout sem estouro em PT e EN.

const PAUSE := "res://src/ui/menus/scenes/pause.tscn"

var failures: int = 0
var checks: int = 0
var _pause: CanvasLayer


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _frames(count := 2) -> void:
	for frame in count:
		await process_frame


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	var scene := Node.new()
	root.add_child(scene)
	current_scene = scene
	_pause = load(PAUSE).instantiate()
	scene.add_child(_pause)
	await _frames()
	await _test_keyboard()
	await _test_confirm()
	for locale: String in ["pt_BR", "en"]:
		await _test_layout(locale)
	await _test_skip_and_blockers()
	TranslationServer.set_locale("pt_BR")
	_pause.resume_game()
	print("PAUSE_MENU_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _test_keyboard() -> void:
	_check(not paused and not _pause.overlay.visible, "começa fechado e sem pausa")
	_key(KEY_ESCAPE)
	await _frames()
	_check(paused and _pause.overlay.visible, "Esc pausa e abre o menu")
	_check(_focus() == _pause.continue_button, "foco inicial em Continuar")
	_key(KEY_DOWN)
	await _frames()
	_check(_focus() == _pause.options_button, "seta para baixo leva a Configurações")
	_key(KEY_ENTER)
	await _frames()
	_check(_pause.options_pause.visible and not _pause.overlay.visible, "Enter abre Configurações")
	_check(_focus() == _pause.options_pause.fullscreen_button, "foco no primeiro ajuste")
	_key(KEY_ESCAPE)
	await _frames()
	_check(
		_pause.overlay.visible and not _pause.options_pause.visible and paused,
		"Esc fecha Configurações e mantém a pausa"
	)
	_check(_focus() == _pause.options_button, "foco volta a Configurações")
	_pause.options_pause.back_button.pressed.emit()
	await _frames()
	_check(_pause.overlay.visible, "Voltar também retorna à pausa")
	_key(KEY_ESCAPE)
	await _frames()
	_check(not paused and not _pause.overlay.visible, "Esc retoma o jogo")
	_check(_focus() == null, "retomar solta o foco do menu")


func _test_confirm() -> void:
	_pause.pause_game()
	_pause.main_menu_entry.pressed.emit()
	await _frames()
	_check(
		_pause.confirm.visible and not _pause.overlay.visible and paused,
		"Menu principal pede confirmação"
	)
	_check(
		_pause.main_menu_button.visible and not _pause.quit_button.visible,
		"confirmação do menu mostra só o Sim do menu"
	)
	_check(_focus() == _pause.cancel_button, "foco inicial no Não")
	_check(current_scene != null and current_scene.is_inside_tree(), "sem confirmar, a cena fica")
	_key(KEY_ESCAPE)
	await _frames()
	_check(not _pause.confirm.visible and _pause.overlay.visible and paused, "Esc cancela")
	_check(_focus() == _pause.main_menu_entry, "foco volta a Menu principal")
	_pause.quit_entry.pressed.emit()
	await _frames()
	_check(
		(
			_pause.confirm.visible
			and _pause.quit_button.visible
			and not _pause.main_menu_button.visible
		),
		"Sair do jogo pede confirmação própria"
	)
	_check(_pause.confirm_title.text == tr("Deseja sair do jogo?"), "título da saída do jogo")
	_pause.cancel_button.pressed.emit()
	await _frames()
	_check(not _pause.confirm.visible and _pause.overlay.visible, "Não cancela")
	_pause.main_menu_entry.pressed.emit()
	await _frames()
	_check(_pause.confirm_title.text == tr("Voltar ao menu principal?"), "título do menu via tr()")
	_pause.close_confirm()
	_pause.resume_game()


## PAUSA-2: "Pular cena" só onde a cena liga; telas com saída própria bloqueiam o Esc.
func _test_skip_and_blockers() -> void:
	TranslationServer.set_locale("pt_BR")
	_pause.pause_game()
	await _frames()
	_check(not _pause.skip_button.visible, '"Pular cena" escondido por padrão')
	_key(KEY_DOWN)
	await _frames()
	_check(_focus() == _pause.options_button, 'sem "Pular cena", Continuar → Configurações')
	_pause.resume_game()
	_pause.set_skip_enabled(true)
	_key(KEY_ESCAPE)
	await _frames()
	_check(_pause.skip_button.visible and paused, '"Pular cena" aparece quando ligado')
	_key(KEY_DOWN)
	await _frames()
	_check(_focus() == _pause.skip_button, 'seta para baixo chega a "Pular cena"')
	var skips := [0]
	_pause.skip_requested.connect(func() -> void: skips[0] += 1)
	_key(KEY_ENTER)
	await _frames()
	_check(skips[0] == 1 and not paused and not _pause.overlay.visible, "Enter pula e retoma")
	_pause.set_skip_enabled(false)
	for locale: String in ["pt_BR", "en"]:
		TranslationServer.set_locale(locale)
		_pause.set_skip_enabled(true)
		_pause.pause_game()
		await _frames(3)
		var overflow := _overflow(_pause.get_node("Overlay/Center/Panel"))
		_check(overflow.is_empty(), '%s: "Pular cena" sem estouro %s' % [locale, overflow])
		_pause.resume_game()
		_pause.set_skip_enabled(false)
	TranslationServer.set_locale("pt_BR")
	var blocker := CanvasLayer.new()
	blocker.add_to_group(_pause.BLOCKERS)
	current_scene.add_child(blocker)
	_key(KEY_ESCAPE)
	await _frames()
	_check(not paused and not _pause.overlay.visible, "tela bloqueadora visível: Esc não pausa")
	blocker.visible = false
	_key(KEY_ESCAPE)
	await _frames()
	_check(paused and _pause.overlay.visible, "bloqueadora escondida: Esc volta a pausar")
	_pause.resume_game()
	blocker.queue_free()
	await _frames()


func _test_layout(locale: String) -> void:
	TranslationServer.set_locale(locale)
	var screen := root.get_visible_rect()
	for state in ["overlay", "options", "confirm"]:
		_pause.pause_game()
		var panel: Control
		match state:
			"overlay":
				panel = _pause.get_node("Overlay/Center/Panel")
			"options":
				_pause.open_options()
				panel = _pause.options_pause.get_node("Center/Panel")
			"confirm":
				_pause.confirm_main_menu()
				panel = _pause.get_node("Confirm/Center/Panel")
		await _frames(3)
		var rect := panel.get_global_rect()
		_check(screen.encloses(rect), "%s/%s: painel cabe em %s" % [locale, state, screen.size])
		_check(
			absf(rect.get_center().x - screen.get_center().x) < 1.0,
			"%s/%s: painel centralizado" % [locale, state]
		)
		var overflow := _overflow(panel)
		_check(overflow.is_empty(), "%s/%s: texto estoura em %s" % [locale, state, overflow])
		if state == "options":
			var back: Control = _pause.options_pause.back_button
			_check(
				absf(back.get_global_rect().get_center().x - rect.get_center().x) < 1.0,
				"%s: Voltar centralizado" % locale
			)
		_pause.resume_game()
		await _frames()


func _overflow(panel: Control) -> Array[String]:
	var bad: Array[String] = []
	var area := panel.get_global_rect().grow(0.5)
	for control: Control in panel.find_children("*", "Control", true, false):
		if not control.is_visible_in_tree() or not (control is Label or control is BaseButton):
			continue
		var minimum := control.get_combined_minimum_size()
		if (
			minimum.x > control.size.x + 0.5
			or minimum.y > control.size.y + 0.5
			or not area.encloses(control.get_global_rect())
		):
			bad.append(control.name)
	return bad
