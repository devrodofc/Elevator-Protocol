extends Control
## Créditos finais rolantes, "estilo filme", ao fim do Dia 5. Sobe em velocidade constante;
## Espaço (segurar) acelera; Esc volta ao menu inicial na hora. No fim, "Obrigado por jogar!"
## para no meio da tela e aparece o botão Voltar. Os créditos das Opções (credits.tscn) e o
## painel do menu principal continuam como estão; só o fim do jogo passa por aqui.

## Equipe final: [nome, funções]. Constante, e não @export, para o editor não descartar a lista
## (ver KNOWN_ISSUES). O painel do menu principal mostra as funções do Rodrigo unidas por ", ".
const EQUIPE := [
	[
		"Rodrigo",
		[
			"Game Designer",
			"Programador",
			"Músico",
			"Efeitos Sonoros",
			"Roteirista",
			"Designer 3D e UI/UX"
		]
	],
	["Gustavo", ["Programador"]],
	["Clara", ["Artista 2D"]],
]

## Créditos de cima para baixo: [estilo, texto]. Estilos: titulo, sub, secao, nome, funcao, espaco.
## Os itens de EQUIPE entram no lugar do marcador ["equipe", ""].
const CREDITOS := [
	["titulo", "Elevator Protocol"],
	["sub", "Coffee & Games Studios"],
	["espaco", ""],
	["secao", "Equipe"],
	["equipe", ""],
	["espaco", ""],
	["secao", "Texturas"],
	# CC0 1.0, ver ATTRIBUTION.md (nenhum recurso exige crédito CC BY).
	["nome", "ambientCG (CC0 1.0)"],
	["nome", "Poly Haven (CC0 1.0)"],
	["espaco", ""],
	["secao", "Feito para a"],
	["nome", "GameJamPlus 2026/27"],
	["nome", "Tema: Something's Off"],
	["espaco", ""],
	["secao", "Feito com"],
	["nome", "Godot Engine"],
	["espaco", ""],
	["secao", "Nenhum entregador foi ferido na produção deste jogo."],
	["nome", "(A Marta garante.)"],
	["espaco", ""],
	["secao", "Nenhuma recepcionista foi substituída durante a produção."],
	["nome", "(Ainda.)"],
	["espaco", ""],
	["secao", "Vagas abertas."],
	["nome", "Sempre."],
	["espaco", ""],
	["espaco", ""],
	["titulo", "Obrigado por jogar!"],
]

const HINT := "[Espaço] acelerar   [Esc] pular"

## Pixels por segundo (cenário 640x360).
@export var scroll_speed: float = 36.0
@export var fast_multiplier: float = 4.0

var _fast: bool = false
var _finished: bool = false
var _target_y: float = 0.0
var _rolling: bool = false
var _leaving: bool = false

@onready var _roll: VBoxContainer = %Roll
@onready var _hint: Label = %Hint
@onready var _back: LinkButton = %Back


func _ready() -> void:
	var audio = get_node_or_null("/root/Audio")
	if audio:
		audio.fade_out_music(2.0)
		audio.stop_loop()
	var music = get_node_or_null("/root/MusicMenu")
	if music and music.has_method("play_if_stopped"):
		music.play_if_stopped()
	_hint.text = HINT
	_back.visible = false
	_back.pressed.connect(_go_to_menu)
	_build()
	await get_tree().process_frame
	# Começa logo abaixo da tela e sobe até "Obrigado por jogar!" ficar no meio.
	_roll.position.y = size.y
	var last: Control = _roll.get_child(_roll.get_child_count() - 1)
	_target_y = size.y * 0.42 - last.position.y
	_rolling = true


func current_speed() -> float:
	return scroll_speed * (fast_multiplier if _fast else 1.0)


func is_finished() -> bool:
	return _finished


func _process(delta: float) -> void:
	if _finished or not _rolling:
		return
	_roll.position.y = maxf(_roll.position.y - current_speed() * delta, _target_y)
	if _roll.position.y <= _target_y + 0.01:
		_finish()


func _finish() -> void:
	_finished = true
	_fast = false
	_hint.text = ""
	_back.visible = true
	_back.grab_focus()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_to_menu()
	elif event.is_action_pressed("ui_accept") and not _finished:
		_fast = true
	elif event.is_action_released("ui_accept"):
		_fast = false


func _go_to_menu() -> void:
	if _leaving:
		return
	_leaving = true
	var transition = get_node_or_null("/root/SceneTransition")
	if transition:
		transition.transition_to(CampaignRun.URBAN_MENU_SCENE)
	else:
		get_tree().change_scene_to_file(CampaignRun.URBAN_MENU_SCENE)


## Textos exibidos (chaves em português), na ordem de rolagem.
static func all_lines() -> Array[String]:
	var lines: Array[String] = [HINT]
	for item in CREDITOS:
		if item[0] == "equipe":
			for person in EQUIPE:
				lines.append(person[0])
				lines.append_array(person[1])
		elif item[1] != "":
			lines.append(item[1])
	return lines


func _build() -> void:
	for item in CREDITOS:
		if item[0] == "equipe":
			for person in EQUIPE:
				_add_line("nome", person[0])
				for role in person[1]:
					_add_line("funcao", role)
				_add_line("espaco", "")
		else:
			_add_line(item[0], item[1])


func _add_line(style: String, text: String) -> void:
	var font: Font = load("res://assets/fonts/pixeloid_sans.ttf")
	var bold: Font = load("res://assets/fonts/pixeloid_sans_bold.ttf")
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	match style:
		"titulo":
			label.add_theme_font_override("font", bold)
			label.add_theme_font_size_override("font_size", 26)
			label.add_theme_color_override("font_color", Color(0.94, 0.5, 0.5))
		"sub":
			label.add_theme_font_override("font", font)
			label.add_theme_font_size_override("font_size", 14)
		"secao":
			label.add_theme_font_override("font", font)
			label.add_theme_font_size_override("font_size", 10)
			label.add_theme_color_override("font_color", Color(0.65, 0.62, 0.58))
		"nome":
			label.add_theme_font_override("font", bold)
			label.add_theme_font_size_override("font_size", 14)
		"funcao":
			label.add_theme_font_override("font", font)
			label.add_theme_font_size_override("font_size", 10)
		_:
			label.custom_minimum_size.y = 12
	_roll.add_child(label)
