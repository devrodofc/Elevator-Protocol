extends Control
## Cena de teste isolada dos finais (F6). Cada botão roda o seletor com uma escolha injetada.
## O relatório acumulado é um marcador: a tela real entra na integração.

const Ending := preload("res://src/gameplay/day5/endings/day5_ending.gd")
## Rótulo, desfecho da perseguição, escolha do Geraldo injetada.
const CASES: Array[Array] = [
	["Bom — fuga + X", "escaped", "X"],
	["Intermediário — fuga + S", "escaped", "S"],
	["Ruim — captura + X", "captured", "X"],
	["Ruim — captura + S", "captured", "S"],
	["Erro — fuga sem escolha", "escaped", null],
	['Erro — captura com escolha "Z"', "captured", "Z"],
]

@export_range(0.0, 3.0, 0.05, "suffix:s") var fade_time: float = 0.8

var ending: CanvasLayer
var status: Label
var menu: VBoxContainer
var report: VBoxContainer
var buttons: Array[Button] = []
var report_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	center.add_child(stack)
	menu = VBoxContainer.new()
	stack.add_child(menu)
	for case: Array in CASES:
		var button := _button(case[0])
		button.pressed.connect(run.bind(case[1], case[2]))
		menu.add_child(button)
		buttons.append(button)
	report = VBoxContainer.new()
	report.visible = false
	stack.add_child(report)
	var placeholder := Label.new()
	placeholder.text = "[relatório acumulado dos 4 dias: entra na integração]"
	placeholder.add_theme_font_size_override("font_size", 12)
	report.add_child(placeholder)
	report_button = _button("Continuar para a mensagem")
	report_button.pressed.connect(_on_report_continue)
	report.add_child(report_button)
	status = Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 11)
	stack.add_child(status)


func run(outcome: Variant, geraldo_choice: Variant) -> void:
	if is_instance_valid(ending):
		return
	ending = Ending.new()
	ending.fade_time = fade_time
	add_child(ending)
	ending.report_requested.connect(_on_report_requested)
	ending.finished.connect(_on_finished)
	if ending.play(outcome, geraldo_choice) != OK:
		status.text = ending.error_message
		ending.queue_free()
		ending = null
		return
	status.text = ""
	menu.visible = false


func _button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 12)
	return button


func _on_report_requested(_which: int) -> void:
	report.visible = true


func _on_report_continue() -> void:
	report.visible = false
	ending.continue_after_report()


func _on_finished(which: int) -> void:
	status.text = "finished: " + Ending.Ending.find_key(which)
	ending.queue_free()
	ending = null
	menu.visible = true
