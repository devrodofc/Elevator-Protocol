extends Node
## Projeção em memória dos resultados confirmados, com ou sem slot.

## Chaves de escolha usadas pelo roteiro. Valor = código do painel escolhido (-1 = subsolo, 999 = negar).
const LUCAS_D2 := "lucas_d2"
const TIAO_D3 := "tiao_d3"
const GERALDO_D4 := "geraldo_d4"

const REPORT_FIELDS := {
	"served": "atendidos",
	"rescues": "salvos",
	"basement_dispatches": "subsolo",
	"disappearances": "desaparecidos",
	"errors": "erros",
	"warnings": "advertencias",
	"refusals": "recusas",
	"missed_calls": "chamadas_perdidas",
}
const NUMERIC_FIELDS: Array[String] = [
	"atendidos", "salvos", "subsolo", "desaparecidos", "erros", "advertencias",
	"recusas", "chamadas_perdidas",
]
const CHOICE_ORIGINS := {
	LUCAS_D2: {"day": 2, "character": "lucas"},
	TIAO_D3: {"day": 3, "character": "tiao"},
	GERALDO_D4: {"day": 4, "character": "geraldo"},
}
const SaveFormat = preload("res://src/gameplay/saves/campaign_save_format.gd")
const PANEL_CODES: Array[int] = [-1, 1, 2, 3, 4, 5, 6, 999]

## dia -> relatório do dia concluído ({atendidos, salvos, subsolo, desaparecidos, erros, advertencias, incerto})
var snapshots: Dictionary = {}
## chave -> valor (ver constantes acima)
var choices: Dictionary = {}
var _facts: Dictionary = {}


func reset() -> void:
	snapshots.clear()
	choices.clear()
	_facts.clear()


func restore_history(history: Array) -> void:
	reset()
	for result: Dictionary in history:
		publish_day(result)


func publish_day(result: Dictionary) -> void:
	var day: int = result.day
	var saved_report: Dictionary = result.get("report", {})
	var story: Dictionary = result.get("story", {})
	var report := {}
	for field: String in REPORT_FIELDS:
		if saved_report.has(field):
			report[REPORT_FIELDS[field]] = int(saved_report[field])
	var uncertain: Variant = story.get("uncertain_fate")
	if uncertain is bool:
		report["incerto"] = uncertain
	record_day(day, report)
	_facts[day] = story.duplicate(true)
	_publish_choices(day, story)


func facts_for_day(day: int) -> Dictionary:
	var facts: Dictionary = _facts.get(day, {})
	return facts.duplicate(true)


func _publish_choices(day: int, story: Dictionary) -> void:
	var geraldo: Variant = story.get(GERALDO_D4)
	if day == 4 and geraldo in ["S", "X"]:
		set_choice(GERALDO_D4, 999 if geraldo == "X" else -1)
	var recorded: Variant = story.get("choices", {})
	if not recorded is Dictionary:
		recorded = {}
	for key: String in recorded:
		if key == GERALDO_D4 and day == 4 and geraldo in ["S", "X"]:
			continue
		if not CHOICE_ORIGINS.has(key) or CHOICE_ORIGINS[key].day == day:
			_publish_choice(key, recorded[key])
	for key: String in CHOICE_ORIGINS:
		var origin: Dictionary = CHOICE_ORIGINS[key]
		if origin.day != day or recorded.has(key) \
				or (key == GERALDO_D4 and geraldo in ["S", "X"]):
			continue
		# Versão 1 também aceitava uma decisão explícita no registro do personagem.
		var fact: Variant = story.get(origin.character)
		if fact is Dictionary and fact.has("decision"):
			var decision: Variant = fact.decision
			_publish_choice(key, 999 if decision == "refuse" else decision)


func _publish_choice(key: String, value: Variant) -> void:
	if not SaveFormat.is_integer(value, -1):
		return
	var code := int(value)
	if key in CHOICE_ORIGINS:
		if code in [-1, 999]:
			set_choice(key, code)
	elif code in PANEL_CODES:
		set_choice(key, code)


## Guarda o relatório de um dia concluído. Repetir o dia (reinício) substitui, nunca soma duas vezes.
func record_day(day: int, report: Dictionary) -> void:
	snapshots[day] = report.duplicate(true)


func set_choice(key: String, value: Variant) -> void:
	choices[key] = value


func get_choice(key: String, default: Variant = null) -> Variant:
	return choices.get(key, default)


func has_choice(key: String) -> bool:
	return choices.has(key)


## Soma dos dias concluídos. "incerto" fica verdadeiro se algum dia teve destino incerto (Lucas no Dia 2):
## é um marcador, nunca um número.
func totals() -> Dictionary:
	var result := {"dias": snapshots.size(), "incerto": false}
	for field in NUMERIC_FIELDS:
		result[field] = 0
	for day in snapshots:
		var report: Dictionary = snapshots[day]
		for field in NUMERIC_FIELDS:
			result[field] += int(report.get(field, 0))
		if report.get("incerto", false):
			result["incerto"] = true
	return result
