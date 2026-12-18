extends SceneTree
## Créditos finais rolantes (fim do Dia 5) e equipe atualizada no menu principal.
## Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##     XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" \
##     godot --headless --fixed-fps 60 --path . -s res://src/ui/menus/tests/credits_roll_test.gd

const ROLL := "res://src/ui/menus/scenes/credits_roll.tscn"
const PANELS := "res://src/ui/menus/scenes/menu_urban_panels.tscn"
const THEME := "res://src/ui/menus/assets/menu_urban_interface.tres"
const CSV := "res://translations/strings.csv"
const Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
const RollScript := preload("res://src/ui/menus/scripts/credits_roll.gd")

const RODRIGO_ROLES := (
	"Game Designer, Programador, Direção de Áudio, Efeitos Sonoros, Roteirista, " + "Designer 3D e UI/UX"
)

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)


func _settle() -> void:
	for frame in 600:
		if not root.get_node("SceneTransition").is_busy():
			break
		await process_frame
	await _frames(3)


func _open_roll() -> Control:
	change_scene_to_file(ROLL)
	await scene_changed
	await _frames(3)
	return current_scene


func _run() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path()
		or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	root.get_node("Locale").apply_language("pt_BR")
	_team_and_translations()
	await _width_both_languages()
	await _scroll_and_speed()
	await _escape()
	await _ending()
	_routing()
	await _menu_panel()
	print("CREDITS_ROLL_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _csv_rows() -> Dictionary:
	var rows := {}
	var file := FileAccess.open(CSV, FileAccess.READ)
	file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() == 3:
			rows[row[0].replace("\\n", "\n")] = row
	return rows


func _team_and_translations() -> void:
	var team: Array = RollScript.EQUIPE
	_check(team.size() == 3, "equipe com 3 pessoas")
	_check(
		team[0][0] == "Rodrigo" and ", ".join(team[0][1]) == RODRIGO_ROLES,
		"Rodrigo: " + ", ".join(team[0][1])
	)
	_check(team[1] == ["Gustavo", ["Programador"]], "Gustavo - Programador")
	_check(team[2] == ["Clara", ["Artista 2D"]], "Clara - Artista 2D")
	var lines := RollScript.all_lines()
	for gone in ["Daniel", "Mari"]:
		_check(not lines.has(gone), "créditos finais sem " + gone)
	for text in [
		"Elevator Protocol",
		"Coffee & Games Studios",
		"ambientCG (CC0 1.0)",
		"Poly Haven (CC0 1.0)",
		"GameJamPlus 2026/27",
		"Tema: Something's Off",
		"Godot Engine",
		"Obrigado por jogar!"
	]:
		_check(lines.has(text), "linha presente: " + text)
	_check(not lines.has("Coffe&Games"), "sem a grafia errada do estúdio")
	var rows := _csv_rows()
	_check(not rows.has("Coffe&Games"), "CSV sem Coffe&Games")
	var wanted: Array[String] = lines.duplicate()
	wanted.append(RODRIGO_ROLES)
	wanted.append("Rodrigo - " + RODRIGO_ROLES)
	for key in wanted:
		var row: PackedStringArray = rows.get(key, PackedStringArray())
		_check(
			row.size() == 3 and not row[1].is_empty() and not row[2].is_empty(),
			"CSV en e pt_BR: " + key
		)


func _width_both_languages() -> void:
	for language in ["pt_BR", "en"]:
		root.get_node("Locale").apply_language(language)
		var scene := await _open_roll()
		await _frames(2)
		var width: float = scene.get_node("%Roll").size.x
		var wide := 0
		for label: Label in scene.get_node("%Roll").find_children("*", "Label", false, false):
			if label.get_line_count() > 1:
				wide += 1
				push_error("quebra de linha em %s: %s" % [language, label.text])
		_check(wide == 0, "nenhuma linha estoura em " + language)
		_check(width >= 500, "largura da rolagem " + str(width))
		var hint: Label = scene.get_node("%Hint")
		_check(
			hint.get_line_count() == 1 and hint.size.x >= hint.get_minimum_size().x,
			"dica cabe em " + language
		)
		_check(
			(
				(
					hint
					. get_theme_font("font")
					. get_string_size(tr(hint.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
					. x
				)
				<= hint.size.x
			),
			"dica não vaza em " + language
		)
		if language == "en":
			_check(tr(RollScript.HINT) == "[Space] speed up   [Esc] skip", "dica em inglês")
	root.get_node("Locale").apply_language("pt_BR")


func _scroll_and_speed() -> void:
	var scene := await _open_roll()
	var roll: Control = scene.get_node("%Roll")
	_check(scene.get_node("Background").color.get_luminance() < 0.1, "fundo escuro")
	_check(not scene.get_node("%Back").visible, "Voltar escondido durante a rolagem")
	_check(roll.get_child_count() > 20, "créditos montados")
	scene.scroll_speed = 60.0
	var start: float = roll.position.y
	await _frames(30)
	var slow: float = start - roll.position.y
	_check(
		slow > 0.0 and absf(slow - 60.0 * 30.0 / 60.0) < 4.0,
		"sobe em velocidade constante: %f" % slow
	)
	_key(KEY_SPACE, true)
	await _frames(1)
	_check(is_equal_approx(scene.current_speed(), 240.0), "Espaço acelera 4x")
	start = roll.position.y
	await _frames(30)
	var fast: float = start - roll.position.y
	_check(absf(fast - slow * 4.0) < 12.0, "deslocamento 4x: %f" % fast)
	_key(KEY_SPACE, false)
	await _frames(1)
	_check(is_equal_approx(scene.current_speed(), 60.0), "soltar volta ao normal")
	start = roll.position.y
	await _frames(30)
	_check(absf((start - roll.position.y) - slow) < 4.0, "velocidade normal retomada")
	_check(not scene.is_finished(), "ainda rolando")


func _escape() -> void:
	var scene := await _open_roll()
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _settle()
	_check(
		current_scene.scene_file_path == root.get_node("CampaignRun").URBAN_MENU_SCENE,
		"Esc volta ao menu inicial: " + str(current_scene.scene_file_path)
	)


func _ending() -> void:
	var scene := await _open_roll()
	scene.scroll_speed = 20000.0
	await _frames(10)
	_check(
		scene.is_finished(),
		(
			"rolagem termina: y=%f alvo=%f rolling=%s"
			% [scene.get_node("%Roll").position.y, scene._target_y, scene._rolling]
		)
	)
	var back: Button = scene.get_node("%Back")
	_check(back.visible, "Voltar aparece no fim")
	_check(back.has_focus(), "Voltar recebe foco ao terminar a rolagem")
	_check(back.alignment == HORIZONTAL_ALIGNMENT_CENTER, "Voltar tem texto centralizado")
	_check(
		back.get_theme_color("font_focus_color") != back.get_theme_color("font_color"),
		"Voltar indica o foco pela cor do texto"
	)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		_check(back.get_theme_stylebox(state) is StyleBoxEmpty, "Voltar sem caixa em " + state)
	var last: Label = scene.get_node("%Roll").get_child(
		scene.get_node("%Roll").get_child_count() - 1
	)
	_check(last.text == "Obrigado por jogar!", "último item: " + last.text)
	var middle: float = last.get_global_rect().get_center().y
	_check(absf(middle - scene.size.y * 0.42) < 24.0, "Obrigado por jogar! no meio: %f" % middle)
	_check(
		back.get_global_rect().position.y > last.get_global_rect().end.y, "Voltar abaixo do texto"
	)
	var pos: float = scene.get_node("%Roll").position.y
	await _frames(5)
	_check(scene.get_node("%Roll").position.y == pos, "para no fim")
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await _settle()
	_check(
		current_scene.scene_file_path == root.get_node("CampaignRun").URBAN_MENU_SCENE,
		"Enter no Voltar leva ao menu inicial"
	)


func _routing() -> void:
	_check(Campaign.CREDITS_SCENE == ROLL, "o fim do Dia 5 termina em credits_roll")
	_check(ResourceLoader.exists(Campaign.CREDITS_SCENE), "cena existe")
	var options := FileAccess.get_file_as_string("res://src/ui/menus/scripts/options.gd")
	_check(
		options.contains("scenes/credits.tscn") and not options.contains("credits_roll"),
		"Opções seguem em credits.tscn"
	)


func _menu_panel() -> void:
	var panel: Control = load(PANELS).instantiate()
	panel.theme = load(THEME)
	root.add_child(panel)
	await _frames(2)
	for gone in ["Daniel", "Mari"]:
		_check(not panel.has_node("Credits/Content/Team/" + gone), "painel sem nó " + gone)
	for label: Label in panel.find_children("*", "Label", true, false):
		_check(label.text != "Daniel" and label.text != "Mari", "painel sem texto de saída")
	var team: Node = panel.get_node("Credits/Content/Team")
	_check(team.get_child_count() == 3, "painel com 3 colunas: %d" % team.get_child_count())
	var roles: Label = team.get_node("Rodrigo/Roles")
	_check(roles.text == RODRIGO_ROLES, "cargos do Rodrigo no painel")
	_check(team.get_node("Gustavo/Roles").text == "Programador", "Gustavo")
	_check(team.get_node("Clara/Roles").text == "Artista 2D", "Clara")
	panel.open_credits()
	await _frames(25)
	var screen: Rect2 = panel.get_viewport_rect()
	var box: Rect2 = panel.get_node("Credits").get_global_rect()
	_check(screen.encloses(box), "painel de créditos dentro da tela: %s" % str(box))
	_check(
		panel.get_node("Credits/Content").get_minimum_size().y <= box.size.y + 1.0,
		"conteúdo cabe no painel"
	)
	_check(
		roles.get_line_count() <= 5, "cargos quebram em até 5 linhas: %d" % roles.get_line_count()
	)
	_check(panel.get_node("Credits/Content/Footer/Back").has_focus(), "foco no Voltar")
	panel.get_node("Credits/Content/Footer/TeamLinks").pressed.emit()
	await _frames(2)
	_check(
		panel.get_node("TeamLinks").visible and not panel.get_node("Credits").visible,
		"TeamLinks abre"
	)
	_check(panel.get_node("TeamLinks/Content/Footer/Open").has_focus(), "foco em Abrir")
	panel.request_back()
	await _frames(2)
	_check(
		panel.get_node("Credits").visible and not panel.get_node("TeamLinks").visible,
		"TeamLinks volta aos créditos"
	)
	_check(panel.get_node("Credits/Content/Footer/TeamLinks").has_focus(), "foco volta ao botão")
	panel.queue_free()
