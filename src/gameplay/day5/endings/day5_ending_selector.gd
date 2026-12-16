extends RefCounted
## Seleção determinística do final do Dia 5 (roteiro v4.1, seção 16).
## A escolha do Geraldo é injetada por quem chama e é exigida nos dois desfechos, inclusive na
## captura: ausência é erro de continuidade, nunca motivo para escolher um final.

enum Ending { NONE, GOOD, INTERMEDIATE, BAD }

const ESCAPED := "escaped"
const CAPTURED := "captured"
const SENT_TO_S := "S"
const REFUSED_X := "X"


## Devolve {"ending": Ending, "error": String}. Com erro, `ending` é NONE e `error` diz o motivo.
## Os valores são exatos: sem conversão de caixa nem corte de espaços.
static func select(outcome: Variant, geraldo_choice: Variant) -> Dictionary:
	if not _is_one_of(outcome, [ESCAPED, CAPTURED]):
		return _failure(
			"desfecho da perseguição inválido: %s (esperado escaped ou captured)" % _show(outcome)
		)
	if geraldo_choice == null or (_is_text(geraldo_choice) and String(geraldo_choice).is_empty()):
		return _failure("escolha do Geraldo ausente (esperado S ou X): erro de continuidade")
	if not _is_one_of(geraldo_choice, [SENT_TO_S, REFUSED_X]):
		return _failure("escolha do Geraldo inválida: %s (esperado S ou X)" % _show(geraldo_choice))
	if String(outcome) == CAPTURED:
		return {"ending": Ending.BAD, "error": ""}
	if String(geraldo_choice) == REFUSED_X:
		return {"ending": Ending.GOOD, "error": ""}
	return {"ending": Ending.INTERMEDIATE, "error": ""}


static func _is_text(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME


static func _is_one_of(value: Variant, accepted: Array) -> bool:
	return _is_text(value) and String(value) in accepted


static func _show(value: Variant) -> String:
	return '"%s"' % value if _is_text(value) else var_to_str(value)


static func _failure(message: String) -> Dictionary:
	return {"ending": Ending.NONE, "error": message}
