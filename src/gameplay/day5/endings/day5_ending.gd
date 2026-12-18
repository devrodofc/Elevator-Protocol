extends CanvasLayer
## Sequências finais do Dia 5 em texto + fade. Versão simples, sem epílogo encenado.
##
## Uso na integração:
##   1. adicionar à árvore e chamar play(desfecho, escolha_do_geraldo); tratar retorno != OK;
##   2. nos finais de fuga, ouvir `report_requested`, mostrar o relatório acumulado e chamar
##      continue_after_report() — a sequência fica oculta e parada até essa chamada;
##   3. ouvir `finished`: nos finais de fuga, seguir para os créditos; no ruim, ele sai do botão
##      de tentar novamente e a integração reinicia o Dia 5.

## A cena do final acabou; falta o relatório, que vem antes da mensagem (roteiro, seção 16).
signal report_requested(ending: Ending)
## Término da sequência. Emitido uma única vez por play().
signal finished(ending: Ending)

enum Phase { IDLE, PLAYING, WAITING_REPORT, DONE }

const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Texts := preload("res://src/gameplay/day5/endings/day5_ending_texts.gd")
const Ending := Selector.Ending  # gdlint: ignore=constant-name
## Mesma fonte e cores do menu urbano (Pixeloid Sans), em vez da fonte padrão da engine.
const THEME := preload("res://src/ui/menus/assets/menu_urban_interface.tres")
## Cores do "Tentar novamente": vermelho apagado parado, vivo em foco/hover, escuro ao pressionar.
const RETRY_RED := Color(0.76, 0.16, 0.14)
const RETRY_RED_LIT := Color(0.95, 0.26, 0.21)
const RETRY_RED_PRESSED := Color(0.58, 0.1, 0.09)
const RETRY_COLORS: Dictionary[StringName, Color] = {
	&"font_color": RETRY_RED,
	&"font_focus_color": RETRY_RED_LIT,
	&"font_hover_color": RETRY_RED_LIT,
	&"font_hover_pressed_color": RETRY_RED_LIT,
	&"font_pressed_color": RETRY_RED_PRESSED,
}

@export_range(0.0, 3.0, 0.05, "suffix:s") var fade_time: float = 0.8

var phase: Phase = Phase.IDLE
var ending: Ending = Ending.NONE
## Motivo do último play() recusado.
var error_message: String = ""
## As falas dos personagens já foram encenadas em balão (day5_finale.gd): só restam o relatório e
## a mensagem final nos finais de fuga. O Game Over não muda.
var staged_speech: bool = false

var _pages: Array[Dictionary] = []
var _index: int = 0
## Índice da primeira página depois do relatório; -1 quando o final não tem relatório.
var _report_at: int = -1
var _fading: bool = false
var _tween: Tween

var _background: ColorRect
var _content: VBoxContainer
var _title: Label
var _body: Label
var _retry: Button


func _ready() -> void:
	layer = 50
	visible = false
	# Visível, o menu de pausa (pause.gd) não abre por cima: o Game Over tem o próprio botão.
	add_to_group(&"pause_blockers")
	_background = ColorRect.new()
	_background.name = "Background"
	_background.color = Color.BLACK
	_background.theme = THEME
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.gui_input.connect(_on_background_input)
	add_child(_background)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.add_child(center)
	_content = VBoxContainer.new()
	_content.custom_minimum_size.x = 440.0
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override("separation", 18)
	center.add_child(_content)
	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.custom_minimum_size.x = 440.0
	_title.theme_type_variation = &"ModalHeading"
	_title.add_theme_font_size_override("font_size", 18)
	_content.add_child(_title)
	_body = Label.new()
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = 440.0
	_body.add_theme_font_size_override("font_size", 13)
	_body.add_theme_constant_override("line_spacing", 3)
	_content.add_child(_body)
	_retry = Button.new()
	_retry.text = Texts.RETRY_LABEL
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.theme_type_variation = &"ModalAction"
	_retry.add_theme_font_size_override("font_size", 13)
	# Game Over: vermelho no lugar do amarelo do ModalAction, mesmo estilo (texto sem caixa).
	for state: StringName in RETRY_COLORS:
		_retry.add_theme_color_override(state, RETRY_COLORS[state])
	_retry.pressed.connect(_on_retry)
	_content.add_child(_retry)


## Seleciona e inicia o final. Entrada inválida: nada é mostrado, nenhum sinal sai e o retorno é
## ERR_INVALID_DATA, com o motivo em `error_message`. Com um final já iniciado: ERR_BUSY.
func play(outcome: Variant, geraldo_choice: Variant) -> Error:
	if phase != Phase.IDLE:
		error_message = "já existe um final iniciado nesta instância"
		push_error("Dia 5, finais: " + error_message)
		return ERR_BUSY
	var selection: Dictionary = Selector.select(outcome, geraldo_choice)
	error_message = selection["error"]
	if not error_message.is_empty():
		push_error("Dia 5, finais: " + error_message)
		return ERR_INVALID_DATA
	ending = selection["ending"]
	_build_pages()
	phase = Phase.PLAYING
	_index = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _report_at == 0:
		# Encenado: a cena já está no preto; o relatório vem antes da primeira página.
		_background.modulate.a = 1.0
		_content.modulate.a = 0.0
		phase = Phase.WAITING_REPORT
		report_requested.emit(ending)
		return OK
	visible = true
	_background.modulate.a = 0.0
	_content.modulate.a = 0.0
	_show_page()
	_fade([[_background, 1.0], [_content, 1.0]])
	return OK


## Passa à página seguinte. Ignorado durante um fade e na tela de Game Over, que só sai pelo botão.
func advance() -> void:
	if phase != Phase.PLAYING or _fading or ending == Ending.BAD:
		return
	_fade([[_content, 0.0]], _next_page)


func continue_after_report() -> void:
	if phase != Phase.WAITING_REPORT:
		push_error("Dia 5, finais: continue_after_report() fora do ponto do relatório")
		return
	phase = Phase.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	_show_page()
	_fade([[_content, 1.0]])


func is_fading() -> bool:
	return _fading


func _build_pages() -> void:
	_pages = []
	_report_at = -1
	match ending:
		Ending.GOOD:
			if not staged_speech:
				for line in Texts.GOOD_POLICE:
					_pages.append(_page(Texts.GERALDO, line))
				# O corte para a tela preta, entre a chegada da polícia e o epílogo.
				_pages.append(_page("", ""))
				for line in Texts.GOOD_EPILOGUE:
					_pages.append(_page(Texts.GODOFREDO, line))
			_report_at = _pages.size()
			_pages.append(_page("", Texts.GOOD_MESSAGE))
		Ending.INTERMEDIATE:
			if not staged_speech:
				_pages.append(_page(Texts.GODOFREDO, Texts.INTERMEDIATE_LINE))
			_report_at = _pages.size()
			_pages.append(_page("", Texts.INTERMEDIATE_MESSAGE))
		Ending.BAD:
			_pages.append(_page(Texts.BAD_TITLE, Texts.BAD_MESSAGE))


func _page(title: String, body: String) -> Dictionary:
	return {"title": title, "body": body}


func _show_page() -> void:
	var page: Dictionary = _pages[_index]
	_title.text = page["title"]
	_title.visible = not _title.text.is_empty()
	_body.text = page["body"]
	_body.visible = not _body.text.is_empty()
	_retry.visible = ending == Ending.BAD
	_retry.disabled = false


func _next_page() -> void:
	_index += 1
	if _index == _report_at:
		phase = Phase.WAITING_REPORT
		visible = false
		report_requested.emit(ending)
	elif _index == _pages.size():
		_finish()
	else:
		_show_page()
		_fade([[_content, 1.0]])


func _finish() -> void:
	phase = Phase.DONE
	finished.emit(ending)


func _fade(targets: Array, then: Callable = Callable()) -> void:
	_fading = true
	_tween = create_tween().set_parallel()
	for target: Array in targets:
		_tween.tween_property(target[0], "modulate:a", target[1], fade_time)
	_tween.chain().tween_callback(
		func() -> void:
			_fading = false
			if then.is_valid():
				then.call()
	)


func _on_retry() -> void:
	if phase != Phase.PLAYING or _fading:
		return
	_retry.disabled = true
	_finish()


func _on_background_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		advance()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventJoypadButton and event.is_action_pressed("ui_accept"):
		# Controle: A passa a página como o Espaço; no Game Over, tenta de novo como o botão.
		get_viewport().set_input_as_handled()
		if _retry.visible:
			_on_retry()
		else:
			advance()
		return
	var key := event as InputEventKey
	if not visible or not key or not key.pressed or key.echo:
		return
	if key.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		advance()
