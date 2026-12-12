class_name RuleValidator
extends RefCounted

const DENY_ACTION: int = 999


## Destino correto do visitante: andar, -1 (subsolo) ou DENY_ACTION (negar).
## regras: somente regras já comunicadas. Autorizações nominais prevalecem sobre regras comuns.
## visita: entrada da fila ({nome, ...}); só regras de telefone (PhoneRule, aplicar_visita) usam.
static func andar_esperado(visitor: VisitorData, dialogo: NPCDialogue, dia: int, regras: Array = [], visita: Dictionary = {}) -> int:
	# Intruso/recusa: o certo é negar o acesso
	if visitor.has_tag("intruder") or visitor.has_tag("deny_access"):
		return DENY_ACTION
	if visitor.has_tag("send_to_basement"):
		return -1
	var allowed: PackedInt32Array = visita.get("botoes", PackedInt32Array())
	if visita.get("fixo", false) and allowed.size() == 1:
		return allowed[0]

	var andar_pedido: int = dialogo.andar_desejado if dialogo != null else 1
	var andar_correto: int = andar_pedido

	# REGRA DO DIA 2+: Entregadores sempre vão para o 1º Andar (Área Comum)
	if dia >= 2 and (visitor.has_tag("delivery") or visitor.has_tag("generic_delivery")):
		andar_correto = 1

	# As regras comuns sempre leem o pedido original.
	for regra in regras:
		if regra != null and regra.has_method("aplicar") and not regra.has_method("aplicar_visita"):
			andar_correto = regra.aplicar(andar_pedido, andar_correto)

	# Primeiro as restrições nominais, depois as autorizações que podem liberá-las.
	for is_final in [false, true]:
		for regra in regras:
			if regra != null and regra.has_method("aplicar_visita") and regra.get("final") == is_final:
				andar_correto = regra.aplicar_visita(visita, andar_pedido, andar_correto)

	return andar_correto


static func validar_decisao(visitor: VisitorData, dialogo: NPCDialogue, decisao: int, dia: int, regras: Array = [], visita: Dictionary = {}) -> bool:
	return decisao == andar_esperado(visitor, dialogo, dia, regras, visita)
