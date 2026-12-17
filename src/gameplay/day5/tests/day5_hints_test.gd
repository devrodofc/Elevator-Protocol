extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_hints_test.gd
## D5-AJUSTES itens 3 e 6: a dica "Shift · Correr" aparece no início da perseguição e some sozinha;
## os textos finais sobre o preto usam a fonte do jogo, com quebra de linha dentro da tela.

const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const EndingScreen := preload("res://src/gameplay/day5/endings/day5_ending.gd")
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts := preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")
const GAME_FONTS: Array[String] = [
	"res://assets/fonts/pixeloid_sans.ttf", "res://assets/fonts/pixeloid_sans_bold.ttf"
]

var failures: int = 0
var checks: int = 0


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
	await _sprint_hint()
	for locale: String in ["pt_BR", "en"]:
		TranslationServer.set_locale(locale)
		for ending: Array in [
			[Selector.CAPTURED, "S"], [Selector.ESCAPED, "S"], [Selector.ESCAPED, "X"]
		]:
			await _ending_screen(locale, ending[0], ending[1])
	TranslationServer.set_locale("pt_BR")
	print("DAY5_HINTS_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _sprint_hint() -> void:
	var scene: Node3D = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(2)
	var hud: CanvasLayer = scene.hud
	var hint: Control = hud.sprint_hint
	_check(not hint.visible, "Dica de correr escondida antes da perseguição")
	_check(
		scene.room.chase_ready.is_connected(hud.show_sprint_hint),
		"A dica é ligada ao início da perseguição"
	)
	_check(
		(
			scene.chaser.captured.is_connected(hud.hide_sprint_hint)
			and scene.chaser.escaped.is_connected(hud.hide_sprint_hint)
		),
		"A dica some no desfecho"
	)
	hud.show_sprint_hint()
	await _frames(2)
	var key: Label = hint.get_node("KeyShift")
	var label: Label = hint.get_node("SprintLabel")
	_check(hint.visible and key.text == "Shift", "Tecla Shift visível")
	_check(
		label.text == "Correr" and label.auto_translate_mode != Node.AUTO_TRANSLATE_MODE_DISABLED,
		"Rótulo traduzível"
	)
	var screen := root.get_visible_rect()
	_check(
		(
			absf(hint.get_global_rect().get_center().x - screen.get_center().x) < 1.0
			and hint.get_global_rect().end.y < screen.end.y
		),
		"Dica centralizada embaixo, como a de mover"
	)
	_check(_game_font(label) and _game_font(key), "Dica na fonte do jogo")
	await _frames(ceili(hud.sprint_hint_time * 60.0) - 30)
	_check(hint.visible, "Dica ainda visível antes do tempo")
	await _frames(ceili(hud.sprint_hint_fade * 60.0) + 45)
	_check(not hint.visible, "Dica some sozinha")
	scene.queue_free()
	await _frames(3)


func _ending_screen(locale: String, outcome: String, choice: String) -> void:
	var screen_node: CanvasLayer = EndingScreen.new()
	screen_node.staged_speech = true
	root.add_child(screen_node)
	screen_node.report_requested.connect(
		func(_ending: int) -> void: screen_node.continue_after_report()
	)
	_check(screen_node.play(outcome, choice) == OK, "Final %s/%s aceito" % [outcome, choice])
	await _frames(int(screen_node.fade_time * 60.0) + 10)
	var tag := "%s %s/%s" % [locale, outcome, choice]
	var title: Label = screen_node._title
	var body: Label = screen_node._body
	_check(body.visible and not body.text.is_empty(), "Texto final na tela " + tag)
	_check(_game_font(body), "Texto final na fonte do jogo " + tag)
	if title.visible:
		_check(_game_font(title), "Título na fonte do jogo " + tag)
	_check(body.autowrap_mode != TextServer.AUTOWRAP_OFF, "Texto final quebra linhas " + tag)
	var visible_area := root.get_visible_rect().grow(0.5)
	_check(
		(
			visible_area.encloses(body.get_global_rect())
			and (not title.visible or visible_area.encloses(title.get_global_rect()))
		),
		"Texto final dentro da tela " + tag
	)
	screen_node.queue_free()
	await _frames(2)


func _game_font(label: Label) -> bool:
	var font := label.get_theme_font("font")
	return font != null and font.resource_path in GAME_FONTS
