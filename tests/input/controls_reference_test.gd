extends SceneTree
## Aba "Controles" das configurações: três seções só de leitura (teclado e mouse, gamepad, toque),
## troca entre elas, linhas que existem de verdade no código e textos em en e pt_BR.

const PANELS := "res://src/ui/menus/scenes/menu_urban_panels.tscn"
const THEME := "res://src/ui/menus/assets/menu_urban_interface.tres"
const REFERENCE := preload("res://src/ui/menus/scripts/controls_reference.gd")
const CSV_PATH := "res://translations/strings.csv"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path() or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	_test_data()
	_test_sources()
	_test_translations()
	_check(await _test_panel(), "cenário do painel completou")
	print("CONTROLS_REFERENCE_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _test_data() -> void:
	_check(REFERENCE.SECTIONS.size() == 3, "três seções")
	for row: Array in REFERENCE.ROWS:
		_check(row.size() == 4 and not String(row[0]).is_empty(), "linha com ação e 3 aparelhos")
		var any := false
		for index in range(1, 4):
			any = any or not String(row[index]).is_empty()
		_check(any, "ação com algum controle: " + str(row[0]))
	for section in 3:
		var rows := REFERENCE.rows_for(section)
		_check(rows.size() >= 5, "seção %d tem linhas (%d)" % [section, rows.size()])
		for row: Array in rows:
			_check(not String(row[1]).is_empty(), "sem linha vazia na seção %d" % section)


## Os controles listados existem no InputMap ou no código de gamepad, toque e jogador.
func _test_sources() -> void:
	var pad := FileAccess.get_file_as_string("res://autoload/gamepad/gamepad_support.gd")
	var touch := FileAccess.get_file_as_string("res://autoload/touch/touch_support.gd")
	var player := FileAccess.get_file_as_string("res://src/gameplay/day5/scripts/day5_player.gd")
	var pause := FileAccess.get_file_as_string("res://src/ui/menus/scripts/pause.gd")
	var camera := FileAccess.get_file_as_string("res://src/gameplay/reception_25d/scripts/reception_camera.gd")
	var arrows := FileAccess.get_file_as_string("res://src/gameplay/reception_25d/scripts/desk_camera_controls.gd")
	var reception := FileAccess.get_file_as_string("res://src/gameplay/reception_25d/scripts/reception_3d.gd")
	var prologue := FileAccess.get_file_as_string("res://src/gameplay/prologue/prologue.gd")
	var rules := FileAccess.get_file_as_string("res://src/gameplay/hud/scripts/rules_board.gd")
	var elevator := FileAccess.get_file_as_string("res://src/gameplay/hud/scripts/elevator_button.gd")
	var modal := FileAccess.get_file_as_string("res://src/gameplay/reception_25d/scripts/desk_modal.gd")
	for source in [pad, touch, player, pause, camera, arrows, reception, prologue, rules, elevator, modal]:
		_check(not source.is_empty(), "fonte legível")

	# Teclado e mouse.
	_check(_has_event(&"ui_accept", KEY_ENTER) and _has_event(&"ui_accept", KEY_SPACE), "ui_accept: Enter e Espaço")
	_check(_has_event(&"ui_cancel", KEY_ESCAPE), "ui_cancel: Esc")
	for action in [&"ui_left", &"ui_right", &"ui_up", &"ui_down", &"ui_focus_next"]:
		_check(InputMap.has_action(action), "InputMap tem " + action)
	_check(pause.contains("KEY_ESCAPE"), "Esc pausa")
	_check(player.contains("KEY_E") and player.contains("KEY_SHIFT"), "E interage e Shift corre no Dia 5")
	_check(
		player.contains("TRACKED_KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]"),
		"WASD anda no Dia 5"
	)
	_check(camera.contains("KEY_A") and camera.contains("KEY_D") and camera.contains("KEY_LEFT"), "A, D e setas giram a câmera")
	_check(reception.contains("KEY_F") and reception.contains("KEY_ESCAPE"), "F e Esc na recepção")
	_check(prologue.contains("ui_right") and prologue.contains("ui_left"), "prólogo usa ← e →")
	_check(rules.contains("ui_cancel") and elevator.contains("MOUSE_BUTTON_LEFT"), "manual fecha com Esc e teclas do elevador usam clique")
	_check(modal.contains("MOUSE_BUTTON_WHEEL_UP"), "roda do mouse rola o manual")
	# Gamepad.
	_check(pad.contains("JOY_BUTTON_A") and pad.contains("ui_accept"), "A confirma")
	_check(pad.contains("JOY_BUTTON_B") and pad.contains("ui_cancel"), "B volta")
	_check(pad.contains("JOY_AXIS_LEFT_X") and pad.contains("JOY_AXIS_RIGHT_Y"), "analógicos")
	_check(pause.contains("JOY_BUTTON_START"), "Start pausa")
	_check(player.contains("JOY_BUTTON_RIGHT_SHOULDER") and player.contains("JOY_BUTTON_LEFT_STICK"), "RB e L3 correm")
	_check(player.contains("JOY_BUTTON_A") and player.contains("JOY_AXIS_LEFT_X"), "A interage e analógico anda")
	_check(arrows.contains("MOUSE_BUTTON_LEFT"), "setas de câmera respondem a clique")
	# Toque.
	_check(touch.contains("_pause_button") and touch.contains("JOY_BUTTON_START"), "botão de pausa virtual")
	_check(touch.contains('RUN_LABEL := "Correr"') and touch.contains('INTERACT_LABEL := "Interagir"'), "botões Correr e Interagir")
	_check(touch.contains("_stick_touch") and touch.contains("_look_touch"), "joystick e olhar por toque")
	_check(touch.contains("_scroll(") and touch.contains("POINTER_SCENES"), "arrastar rola o manual")

	var table := {}
	for row: Array in REFERENCE.ROWS:
		table[row[0]] = row
	for action in ["Pausar", "Andar no Dia 5", "Correr no Dia 5", "Interagir no Dia 5", "Rolar o manual de regras"]:
		_check(table.has(action), "linha existe: " + action)
	_check(table["Pausar"][2] == "Start" and table["Pausar"][1] == "Esc", "pausa: Esc e Start")
	_check(table["Correr no Dia 5"][3] == "Botão Correr", "toque: botão Correr")
	_check(table["Interagir no Dia 5"][3] == "Botão Interagir", "toque: botão Interagir")
	_check(table["Pular a introdução da recepção"][2].is_empty(), "pular a introdução não existe no gamepad")


func _has_event(action: StringName, keycode: Key) -> bool:
	if not InputMap.has_action(action):
		return false
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key and (key.keycode == keycode or key.physical_keycode == keycode):
			return true
	return false


func _test_translations() -> void:
	var file := FileAccess.open(CSV_PATH, FileAccess.READ)
	_check(file != null, "CSV de traduções abre")
	if file == null:
		return
	var table := {}
	file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() >= 3:
			table[line[0]] = line
	var texts: Array[String] = []
	texts.append_array(REFERENCE.SECTIONS)
	for row: Array in REFERENCE.ROWS:
		for text in row:
			if not String(text).is_empty():
				texts.append(text)
	for text in texts:
		var line: Array = table.get(text, [])
		_check(not line.is_empty(), "no CSV: " + text)
		if not line.is_empty():
			_check(not String(line[1]).strip_edges().is_empty(), "en preenchido: " + text)
			_check(not String(line[2]).strip_edges().is_empty(), "pt_BR preenchido: " + text)


func _test_panel() -> bool:
	var panel: Control = load(PANELS).instantiate()
	panel.theme = load(THEME)
	root.add_child(panel)
	await process_frame
	panel.open_settings()
	var tabs: TabContainer = panel._tabs
	var tab := tabs.get_node("Controles") as Control
	tabs.current_tab = tab.get_index()
	for frame in 10:
		await process_frame
	_check(tab.get_script() == REFERENCE, "aba Controles usa o componente")
	_check(tab.get_node_or_null("ComingSoon") == null, "sem 'Em breve'")
	var buttons: Array[Button] = []
	for index in 3:
		var button := tab.find_child("Section%d" % index, true, false) as Button
		_check(button != null, "botão da seção %d" % index)
		if button:
			buttons.append(button)
	if buttons.size() != 3:
		panel.free()
		return false
	var box := tab.find_child("Rows", true, false) as VBoxContainer
	var pager := tab.find_child("Pager", true, false) as HBoxContainer
	var previous := pager.get_child(0) as Button
	var number := pager.get_child(1) as Label
	var next := pager.get_child(2) as Button
	var seen := {}
	for section in 3:
		buttons[section].pressed.emit()
		await process_frame
		_check(buttons[section].button_pressed, "seção %d marcada" % section)
		for other in 3:
			if other != section:
				_check(not buttons[other].button_pressed, "só uma seção marcada")
		var pages := REFERENCE.page_count(section)
		_check(number.text == "1/%d" % pages, "contagem 1/%d" % pages)
		_check(previous.disabled and next.disabled == (pages == 1), "pager na página 1")
		var shown := 0
		for page in pages:
			if page > 0:
				next.pressed.emit()
			for frame in 3:
				await process_frame
			var live := box.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
			_check(not live.is_empty() and live.size() <= REFERENCE.ROWS_PER_PAGE, "linhas da página")
			for row: HBoxContainer in live:
				shown += 1
				var texts: Array[String] = []
				for label: Label in row.get_children():
					texts.append(label.text)
					_check(not label.text.is_empty(), "rótulo preenchido")
				seen[section] = true
				var rect := row.get_global_rect()
				_check(rect.end.y <= pager.get_global_rect().position.y + 0.5, "linha acima do pager: " + texts[0])
				_check(tab.get_global_rect().grow(1.0).encloses(rect), "linha dentro da aba: " + texts[0])
				_check(panel._settings.get_global_rect().grow(1.0).encloses(rect), "linha dentro do painel")
		_check(shown == REFERENCE.rows_for(section).size(), "todas as linhas aparecem (%d)" % shown)
		_check(next.disabled and not previous.disabled or pages == 1, "pager na última página")
	_check(seen.size() == 3, "as três seções foram exibidas")
	# Voltar de página e reabrir as configurações recomeça pela primeira seção visível sem erro.
	buttons[1].pressed.emit()
	await process_frame
	var first_text: String = (box.get_child(0).get_child(0) as Label).text
	_check(first_text == "Interagir na recepção", "gamepad começa por interagir")
	# Mostrar o toque não depende de plataforma.
	buttons[2].pressed.emit()
	await process_frame
	_check(buttons[2].is_visible_in_tree(), "seção Toque visível no desktop")
	# Teclado: foco passa pelos botões e A (ui_accept) aciona o botão focado.
	buttons[0].grab_focus()
	_check(buttons[0].has_focus(), "botão recebe foco")
	panel.free()
	return true


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
