extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_retry_button_test.gd
## D5-CENA item 2: "Tentar novamente" do Game Over em vermelho (normal, foco e hover), no estilo
## da tela (variação ModalAction do tema urbano, mesma fonte), sem amarelo.

const EndingScreen := preload("res://src/gameplay/day5/endings/day5_ending.gd")
const THEME := preload("res://src/ui/menus/assets/menu_urban_interface.tres")

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _is_red(color: Color) -> bool:
	return color.r >= 0.5 and color.g <= 0.35 and color.b <= 0.35 and color.r > color.g * 2.0


func _run() -> void:
	var screen: CanvasLayer = EndingScreen.new()
	root.add_child(screen)
	await process_frame
	_check(screen.play("captured", "S") == OK, "Game Over aceito")
	await process_frame
	var retry: Button = screen._retry
	_check(retry.visible, "Botão visível no Game Over")
	_check(retry.theme_type_variation == &"ModalAction", "Mantém a variação ModalAction")
	_check(
		(
			retry.get_theme_font("font") == screen._title.get_theme_font("font")
			or retry.get_theme_font("font") == THEME.default_font
			or retry.get_theme_font("font").resource_path.contains("pixeloid")
		),
		"Fonte do tema da tela"
	)
	var yellow: Color = THEME.get_color(&"font_hover_color", &"ModalAction")
	for state: StringName in [&"font_color", &"font_focus_color", &"font_hover_color"]:
		var color: Color = retry.get_theme_color(state)
		_check(_is_red(color), "%s vermelho (%s)" % [state, color])
		_check(not color.is_equal_approx(yellow), "%s sem o amarelo do tema" % state)
	_check(
		retry.get_theme_color(&"font_hover_color") != retry.get_theme_color(&"font_color"),
		"Hover destaca em relação ao normal"
	)
	# O tema compartilhado não foi alterado: o amarelo segue lá para os outros menus.
	_check(yellow.r > 0.8 and yellow.g > 0.6 and yellow.b < 0.4, "Tema urbano intacto (amarelo)")
	# Nos finais de fuga o botão não aparece.
	screen.queue_free()
	await process_frame
	var escaped: CanvasLayer = EndingScreen.new()
	root.add_child(escaped)
	await process_frame
	_check(escaped.play("escaped", "S") == OK, "Final de fuga aceito")
	_check(not escaped._retry.visible, "Sem Tentar novamente na fuga")
	escaped.queue_free()
	for frame in 3:
		await process_frame
	print("DAY5_RETRY_BUTTON_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
