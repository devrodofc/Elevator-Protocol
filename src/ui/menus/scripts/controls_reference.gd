extends MarginContainer
## Referência dos controles do jogo (só leitura, sem remapear) na aba "Controles" das configurações.
##
## Três seções (teclado e mouse, gamepad, toque) com botões, e as linhas em páginas, como na aba
## Teclado. Cada linha é uma ação real: o teclado vem de day5_player.gd, pause.gd, reception_*.gd e
## prologue.gd; o gamepad, de gamepad_support.gd; o toque, de touch_support.gd. Texto vazio = a ação
## não existe naquele aparelho, e a linha some da seção.

const SECTIONS: Array[String] = ["Teclado e mouse", "Gamepad", "Toque"]
const ROWS_PER_PAGE := 4
## [ação, teclado e mouse, gamepad, toque]
const ROWS: Array[Array] = [
	[
		"Interagir na recepção",
		"Clique esquerdo",
		"A (o analógico esquerdo move o ponteiro)",
		"Tocar na tela",
	],
	["Mover o ponteiro na recepção", "Mouse", "Analógico esquerdo", "Arrastar o dedo"],
	[
		"Girar a câmera na recepção",
		"Mouse junto às bordas, A e D ou ← e →",
		"Ponteiro sobre as setas < > e A",
		"Setas < > na tela",
	],
	["Rolar o manual de regras", "Roda do mouse", "Analógico direito", "Arrastar o dedo"],
	[
		"Usar o teclado numérico do elevador",
		"Clique nas teclas",
		"Ponteiro e A",
		"Tocar nas teclas"
	],
	["Avançar falas e narração", "Enter, Espaço ou clique", "A", "Tocar na tela"],
	[
		"Avançar ou voltar no prólogo",
		"→ ou Enter avança, ← volta",
		"A avança, analógico esquerdo ← → também",
		"Tocar na tela avança",
	],
	["Pausar", "Esc", "Start", "Botão de pausa no canto superior direito"],
	["Fechar manual, painéis e a pausa", "Esc", "B", ""],
	["Pular a introdução da recepção", "Esc", "", ""],
	["Pular o tutorial (repetição)", "F", "", ""],
	["Navegar no menu", "Setas ou Tab", "Analógico esquerdo", "Tocar nos botões"],
	["Confirmar no menu", "Enter ou clique", "A", "Tocar nos botões"],
	["Andar no Dia 5", "W A S D", "Analógico esquerdo", "Joystick na metade esquerda"],
	["Olhar no Dia 5", "Mouse", "Analógico direito", "Arrastar na metade direita"],
	["Correr no Dia 5", "Shift", "RB ou clique no analógico esquerdo", "Botão Correr"],
	["Interagir no Dia 5", "E", "A", "Botão Interagir"],
]

var _section := 0
var _page := 0
var _buttons: Array[Button] = []
var _rows_box: VBoxContainer
var _previous: Button
var _next: Button
var _number: Label


func _ready() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 6)
	root.add_child(tabs)
	var group := ButtonGroup.new()
	for index in SECTIONS.size():
		var button := Button.new()
		button.name = "Section%d" % index
		button.text = tr(SECTIONS[index])
		button.toggle_mode = true
		button.button_group = group
		button.flat = true
		button.theme_type_variation = &"ModalAction"
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.pressed.connect(show_section.bind(index))
		tabs.add_child(button)
		_buttons.append(button)
	_rows_box = VBoxContainer.new()
	_rows_box.name = "Rows"
	_rows_box.add_theme_constant_override("separation", 6)
	root.add_child(_rows_box)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)
	var pager := HBoxContainer.new()
	pager.name = "Pager"
	pager.alignment = BoxContainer.ALIGNMENT_CENTER
	pager.add_theme_constant_override("separation", 3)
	root.add_child(pager)
	_previous = _pager_button("‹")
	_previous.pressed.connect(_turn_page.bind(-1))
	pager.add_child(_previous)
	_number = Label.new()
	_number.theme_type_variation = &"ModalMuted"
	_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pager.add_child(_number)
	_next = _pager_button("›")
	_next.pressed.connect(_turn_page.bind(1))
	pager.add_child(_next)
	show_section(0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and not _buttons.is_empty():
		for index in SECTIONS.size():
			_buttons[index].text = tr(SECTIONS[index])
		_render()


## Linhas [ação, controle] da seção (0 teclado e mouse, 1 gamepad, 2 toque), sem as vazias.
static func rows_for(section: int) -> Array[Array]:
	var rows: Array[Array] = []
	for row in ROWS:
		if not String(row[section + 1]).is_empty():
			rows.append([row[0], row[section + 1]])
	return rows


static func page_count(section: int) -> int:
	return maxi(1, ceili(float(rows_for(section).size()) / ROWS_PER_PAGE))


func show_section(section: int, page := 0) -> void:
	_section = clampi(section, 0, SECTIONS.size() - 1)
	_page = clampi(page, 0, page_count(_section) - 1)
	for index in _buttons.size():
		_buttons[index].set_pressed_no_signal(index == _section)
	_render()


func _turn_page(step: int) -> void:
	var had_focus := _previous.has_focus() or _next.has_focus()
	show_section(_section, _page + step)
	if had_focus:
		(_next if _previous.disabled else _previous).grab_focus()


func _render() -> void:
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.queue_free()
	var rows := rows_for(_section)
	var first := _page * ROWS_PER_PAGE
	for index in range(first, mini(first + ROWS_PER_PAGE, rows.size())):
		_rows_box.add_child(_make_row(rows[index][0], rows[index][1]))
	var pages := page_count(_section)
	_number.text = "%d/%d" % [_page + 1, pages]
	_previous.disabled = _page == 0
	_next.disabled = _page >= pages - 1


func _make_row(action: String, control: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var name_label := Label.new()
	name_label.theme_type_variation = &"ModalMuted"
	name_label.text = tr(action)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_stretch_ratio = 1.1
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(name_label)
	var control_label := Label.new()
	control_label.theme_type_variation = &"ModalText"
	control_label.text = tr(control)
	control_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	control_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	control_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(control_label)
	return row


func _pager_button(glyph: String) -> Button:
	var button := Button.new()
	button.text = glyph
	button.theme_type_variation = &"ModalAction"
	button.custom_minimum_size = Vector2(20, 18)
	button.flat = true
	return button
