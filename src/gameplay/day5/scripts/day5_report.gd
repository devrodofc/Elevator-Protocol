extends Control
## Balanço dos turnos confirmados. Lê a projeção antes de CampaignRun limpar o histórico
## em SceneTree.scene_changed, quando a campanha deixa as cenas do Dia 5.

const Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
const BOLD := preload("res://assets/fonts/pixeloid_sans_bold.ttf")
const AMBER := Color(0.94, 0.80, 0.53)
const FIELDS := [
	["atendidos", "Atendimentos"],
	["erros", "Erros de encaminhamento"],
	["advertencias", "Advertências"],
	["subsolo", "Enviados ao Subsolo"],
	["salvos", "Salvos pelo alarme"],
	["desaparecidos", "Desaparecidos no elevador"],
	["recusas", "Recusas registradas"],
	["chamadas_perdidas", "Ligações perdidas"],
]

var _leaving := false

@onready var _grid: GridContainer = %Counters
@onready var _next: Button = %Next


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# A faixa do Dia 5 segue do epílogo sem reiniciar; os créditos trocam com fade.
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.play_track(audio.TRACK_DIA5)
	%Heading.text = tr("RELATÓRIO FINAL")
	_next.text = tr("Créditos")
	%Controls.text = tr("[Espaço] avançar   [Esc] pular")
	_next.pressed.connect(_advance)

	var state := get_node_or_null(^"/root/CampaignState")
	var snapshots: Dictionary = state.snapshots if state else {}
	var ending: String = state.facts_for_day(Campaign.DAY).get("ending", "") if state else ""
	match ending:
		"good":
			%Ending.text = tr("Final bom")
		"intermediate":
			%Ending.text = tr("Final intermediário")
	%Ending.visible = not %Ending.text.is_empty()
	_fill_counters(snapshots)


func _fill_counters(snapshots: Dictionary) -> void:
	_add_cell("", false, true)
	_add_cell(tr("Total"), true, true)
	for day in range(1, Campaign.DAY):
		_add_cell(tr("Dia %d") % day, true, true)

	var incomplete := false
	var uncertain: bool = snapshots.get(2, {}).get("incerto", false) == true
	for field: Array in FIELDS:
		var key: String = field[0]
		var total := 0
		var present := false
		var values := PackedStringArray()
		for day in range(1, Campaign.DAY):
			var turn: Dictionary = snapshots.get(day, {})
			if turn.has(key):
				present = true
				var count: int = turn[key]
				total += count
				values.append(
					str(count) + (" ?" if key == "desaparecidos" and day == 2 and uncertain else "")
				)
			else:
				incomplete = true
				values.append("—")
		_add_cell(tr(field[1]))
		var total_text := str(total) if present else "—"
		if key == "desaparecidos" and uncertain:
			total_text += " ?"
		_add_cell(total_text, true, true)
		for value in values:
			_add_cell(value, true)

	%Uncertain.text = tr("? Destino de Lucas no Dia 2 incerto.")
	%Uncertain.visible = uncertain
	%Incomplete.text = tr("— Dado indisponível. Os totais somam os valores registrados.")
	%Incomplete.visible = incomplete


func _add_cell(text: String, numeric := false, emphasized := false) -> void:
	var cell := Label.new()
	cell.text = text
	cell.add_theme_font_size_override("font_size", 13)
	if numeric:
		cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.custom_minimum_size.x = 45
	else:
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if emphasized:
		cell.add_theme_font_override("font", BOLD)
		cell.add_theme_color_override("font_color", AMBER)
	_grid.add_child(cell)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_advance()


func _advance() -> void:
	if _leaving or SceneTransition.is_busy():
		return
	_leaving = true
	_next.disabled = true
	SceneTransition.transition_to(Campaign.CREDITS_SCENE)
