@tool
class_name DayInteraction
extends Resource

## Uma interação do dia: um visitante sorteado ou um predeterminado.

enum Modo { ALEATORIO, FIXO }

@export var modo: Modo = Modo.ALEATORIO:
	set(value):
		modo = value
		notify_property_list_changed()
## Quantos visitantes seguidos esta interação gera (cada aleatório é sorteado de novo)
@export_range(1, 50) var repeticoes: int = 1

## [Fixo] Visitante que vai aparecer
@export var visitante: VisitorData
## [Fixo] Aparência forçada (opcional). Vazio = sorteia entre os sprites do visitante.
@export var sprite: Texture2D

## [Aleatório] Visitantes possíveis. Vazio = usa o pool padrão do dia.
@export var pool: Array[VisitorData] = []

## Fala forçada (opcional). Vazio = sorteia entre os diálogos do visitante.
@export var dialogo: NPCDialogue

@export_group("Decisão roteirizada")
## [Fixo] Únicos botões do painel habilitados para esta visita (1–6, -1 = subsolo, 999 = negar).
## Vazio = todos. Ex.: Lucas no dia 1 = [-1]; Lucas no dia 2 = [-1, 999]. Clicar fora não é erro.
@export var botoes_permitidos: PackedInt32Array = PackedInt32Array()
## [Fixo] Qualquer botão permitido é uma resposta válida (escolha narrativa, sem erro de andar).
## A escolha fica no resultado da decisão ("escolha").
@export var escolha_livre: bool = false
## [Fixo] O alarme não interrompe a viagem desta visita.
@export var alarme_bloqueado: bool = false
## [Fixo, escolha livre] Chave em CampaignState onde a escolha fica guardada (ex.: "lucas_d2").
@export var chave_escolha: String = ""
## [Fixo] Evento de história ligado à visita (ex.: "lucas_d1"); a recepção 3D decide o que acontece.
@export var evento: String = ""
## [Fixo] Fala do visitante depois de uma decisão que o manda ao elevador (ex.: Lucas, "Valeu! É rapidinho.").
@export var fala_saida: String = ""


## Gera as entradas da fila para esta interação.
## textos_usados: falas já sorteadas no dia, compartilhado entre as interações para não repetir.
func build_entries(
	pool_padrao: Array[VisitorData], textos_usados: Dictionary = {}, visitantes_fixos: Dictionary = {}
) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var opcoes: Array[VisitorData] = pool if not pool.is_empty() else pool_padrao
	if modo == Modo.ALEATORIO and not visitantes_fixos.is_empty():
		opcoes = opcoes.filter(func(v: VisitorData) -> bool:
			return v != null and not visitantes_fixos.has(v) and not visitantes_fixos.has(v.id)
		)
	for i in range(repeticoes):
		var v: VisitorData = _escolher_visitante(opcoes)
		if v == null:
			push_warning("DayInteraction sem visitante: defina 'visitante' (Fixo) ou um pool (Aleatório).")
			continue
		var entry: Dictionary = v.pick_visit(dialogo, sprite if modo == Modo.FIXO else null, textos_usados)
		# Visitantes fixos (ex.: entregador) mantêm a fala definida no dia
		entry["fixo"] = modo == Modo.FIXO
		if modo == Modo.FIXO:
			if not botoes_permitidos.is_empty():
				entry["botoes"] = botoes_permitidos.duplicate()
			if escolha_livre:
				entry["escolha_livre"] = true
			if alarme_bloqueado:
				entry["alarme_bloqueado"] = true
			if not chave_escolha.is_empty():
				entry["chave_escolha"] = chave_escolha
			if not evento.is_empty():
				entry["evento"] = evento
			if not fala_saida.is_empty():
				entry["fala_saida"] = fala_saida
		entries.append(entry)
	return entries


func _escolher_visitante(opcoes: Array[VisitorData]) -> VisitorData:
	if modo == Modo.FIXO:
		return visitante
	return opcoes.pick_random() if not opcoes.is_empty() else null


## Esconde no inspector os campos que não valem para o modo atual.
func _validate_property(property: Dictionary) -> void:
	var so_fixo: bool = property.name in ["visitante", "sprite", "botoes_permitidos", "escolha_livre", "alarme_bloqueado", "chave_escolha", "evento", "fala_saida"]
	var so_aleatorio: bool = property.name == "pool"
	if (so_fixo and modo != Modo.FIXO) or (so_aleatorio and modo != Modo.ALEATORIO):
		property.usage = PROPERTY_USAGE_NO_EDITOR
