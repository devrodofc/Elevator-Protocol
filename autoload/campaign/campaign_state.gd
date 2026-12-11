extends Node
## Estado da campanha (roteiro v4.1), em memória: escolhas narrativas e o relatório de cada dia concluído.
## Não é salvo em disco. Zera ao começar uma campanha nova (tutorial) e ao voltar ao menu pela tela final.
## Os dias leem as escolhas anteriores (ex.: mochila do Lucas no Dia 5, final pelo Geraldo).

## Chaves de escolha usadas pelo roteiro. Valor = código do painel escolhido (-1 = subsolo, 999 = negar).
const LUCAS_D2 := "lucas_d2"
const TIAO_D3 := "tiao_d3"
const GERALDO_D4 := "geraldo_d4"

## Campos numéricos de um relatório de dia (somados no relatório acumulado).
const NUMERIC_FIELDS: Array[String] = ["atendidos", "salvos", "subsolo", "desaparecidos", "erros", "advertencias"]

## dia -> relatório do dia concluído ({atendidos, salvos, subsolo, desaparecidos, erros, advertencias, incerto})
var snapshots: Dictionary = {}
## chave -> valor (ver constantes acima)
var choices: Dictionary = {}


func reset() -> void:
	snapshots.clear()
	choices.clear()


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
