class_name DayScheduleConfig
extends Resource

@export var dia_numero: int = 1
## Dia que começa quando este termina (depois da fala de fim da Marta). Vazio = último dia.
@export var proximo_dia: DayScheduleConfig
## Último dia: cena aberta depois da fala de fim da Marta (ex.: tela de fim de jogo). Só vale sem proximo_dia.
@export_file("*.tscn") var cena_final: String = ""

@export_group("Mensagens da Supervisora (Marta)")
@export_multiline var mensagem_inicio: String = "Bom dia! Que alegria ter você aqui na nossa equipe! O trabalho é super tranquilo: tudo o que você precisa fazer é ouvir para onde o visitante quer ir e apertar o botão correto no painel."
@export_multiline var mensagem_fim: String = "Excelente trabalho por hoje! Você pegou o jeito muito rápido. Descanse um pouco e até amanhã!"
## Sprite da Marta só na fala de fim do dia (ex.: dia 2, ensanguentada). Vazio = o da cena Marta.tscn.
@export var sprite_marta_fim: Texture2D
## Suspense antes da fala de fim: depois que o último visitante entra no elevador, as luzes piscam,
## a sala escurece e fica esses segundos em silêncio até a Marta sair do elevador. 0 = sem suspense.
@export_range(0.0, 15.0, 0.5) var suspense_antes_do_fim: float = 0.0
## Som tocado no escuro do suspense, com a tela tremendo (dia 2: MartaSubsoloKetchup).
## Com som, a luz volta avermelhada quando a Marta fala. Vazio = só silêncio.
@export var som_no_escuro: AudioStream
@export_multiline var mensagem_falha: String = "Você tinha um trabalho tão simples... mas falhou. Vamos tentar de novo, certo?"

@export_group("Regras da Marta")
## A cada quantos atendimentos a Marta aparece para ditar uma regra. 0 = não aparece.
@export_range(0, 20) var intervalo_regras: int = 2
## Quantas regras a Marta dita por dia. Elas são sorteadas da lista abaixo
## (pelo menos uma que muda o jogo) e a ordem também é sorteada.
@export_range(0, 10) var regras_por_dia: int = 2
## Banco de regras do dia. Sem valor padrão "= []": com ele o editor descarta a lista salva.
@export var regras_marta: Array[MartaRule]
## Regras ditas todo dia, além do sorteio (contam em regras_por_dia). Ex.: dia 2, entrega para a Marta.
## Com marcos_regras preenchido elas NÃO entram no sorteio: a história do dia as comunica.
@export var regras_obrigatorias: Array[MartaRule]
## Marcos dos anúncios fixos, alinhados com regras_obrigatorias.
@export var marcos_regras_obrigatorias: PackedInt32Array = PackedInt32Array()
## Roteiro v4.1: quantos atendimentos já concluídos quando cada regra é anunciada, em ordem.
## Ex.: dia 1 = [1, 3]; dia 2 = [0, 0, 6] (duas na abertura, uma depois do 6º). Vazio = usa
## intervalo_regras/regras_por_dia (modo antigo). Cada marco viável recebe uma regra COM efeito, sem
## repetir o andar de origem no dia; as regras sem efeito (lore) viram complemento opcional da fala.
@export var marcos_regras: PackedInt32Array = PackedInt32Array()
## Marcos (mesmos valores de marcos_regras) em que a regra chega por telefone, não com a Marta no balcão.
## Ex.: dia 2 = [6]; dia 3 = [2, 6].
@export var marcos_telefone: PackedInt32Array = PackedInt32Array()
## Chance de uma regra vir acompanhada de uma fala de lore (regra sem efeito do banco). Só com marcos.
@export_range(0.0, 1.0, 0.05) var chance_complemento: float = 0.5

@export_group("Visitantes")
## Sorteio usado pelas interações aleatórias que não têm pool próprio
@export var pool_padrao: Array[VisitorData] = []
## Sequência do dia, na ordem em que os visitantes chegam
@export var interacoes: Array[DayInteraction] = []
## Andares que os visitantes aleatórios pedem. Todos aparecem pelo menos uma vez no dia
## (se houver visitantes aleatórios suficientes), em ordem sorteada.
## Dia 1: sem o 3º andar, que fica só para o entregador.
@export var andares_do_dia: PackedInt32Array = PackedInt32Array([1, 2, 3, 4, 5, 6])
## Falas que qualquer visitante aleatório pode usar, além das dele. O andar de cada fala
## (andar_desejado) decide em qual sorteio ela entra. Sem "= []" pelo mesmo motivo acima.
@export var falas_comuns: Array[NPCDialogue]
## Desligado: os aleatórios só usam falas_comuns (ex.: dia 2 com falas próprias, sem repetir
## as falas que ficam no recurso de cada visitante).
@export var usar_falas_do_visitante: bool = true
## D2-E: três viagens normais nos quatro primeiros atendimentos cobrem até dois erros tolerados.
@export var garantir_sabotagem_inicial: bool = false
## Reserva os pedidos do sexto andar para o protocolo nominal de Marta no Dia 4.
@export var autorizacoes_marta: bool = false


## Monta a fila completa do dia: {"visitor", "dialogue", "nome", "sprite", "fixo"} por visitante.
func build_queue() -> Array[Dictionary]:
	return montar_dia()["fila"]


## Monta o dia inteiro:
## - "fila": visitantes na ordem. Os aleatórios cobrem todos os andares_do_dia em ordem sorteada,
##   cada um com uma fala sorteada daquele andar, sem repetir fala no mesmo dia. Fixos (ex.:
##   entregador) mantêm a fala definida na interação.
## - "regras": regras_por_dia regras sorteadas, na ordem em que a Marta vai ditar. Pelo menos uma
##   muda o jogo e tem um visitante depois dela pedindo o andar afetado (caso garantido).
##   Quando há vagas, o caso fica depois da visita imediatamente seguinte ao anúncio.
func montar_dia() -> Dictionary:
	var visitantes_fixos: Dictionary = {}
	for interacao in interacoes:
		if interacao and interacao.modo == DayInteraction.Modo.FIXO and interacao.visitante:
			var visitante: VisitorData = interacao.visitante
			visitantes_fixos[visitante] = true
			if not visitante.id.is_empty():
				visitantes_fixos[visitante.id] = true

	var fila: Array[Dictionary] = []
	for interacao in interacoes:
		if interacao:
			fila.append_array(interacao.build_entries(pool_padrao, {}, visitantes_fixos))

	var livres: Array[int] = [] # índices da fila dos visitantes que recebem andar e fala sorteados
	for i in fila.size():
		if not fila[i].get("fixo", false):
			livres.append(i)

	if usa_marcos():
		if autorizacoes_marta:
			return _montar_dia_4(fila, livres)
		return _montar_por_marcos(fila, livres, _plano_de_andares(livres.size()))

	# Ordem dos sorteios preservada (regras, depois andares): as seeds congeladas dos testes I0/I1 dependem dela.
	var regras: Array[MartaRule] = _sortear_regras(fila)
	var plano: Array[int] = _plano_de_andares(livres.size())
	var caso: Dictionary = _garantir_caso_de_regra(regras, plano, livres)
	_evitar_caso_no_proximo(regras, plano, livres, caso)
	var casos: Dictionary = {}
	if not caso.is_empty():
		casos[caso["posicao_livre"]] = caso["regra"]
	_aplicar_falas(fila, livres, plano, casos)
	return {"fila": fila, "regras": regras}


func usa_marcos() -> bool:
	return not marcos_regras.is_empty()


# --- Roteiro v4.1: regras em marcos explícitos ---------------------------------------------------

## Mesmo formato do modo antigo, mais:
## - "marcos": atendimentos concluídos no anúncio de cada regra (alinhado com "regras");
## - "complementos": fala de lore (MartaRule sem efeito) ou null, alinhado com "regras".
## Cada regra tem um caso comum distinto, de preferência após a visita seguinte ao anúncio.
func _montar_por_marcos(fila: Array[Dictionary], livres: Array[int], plano: Array[int]) -> Dictionary:
	var candidatas := _candidatas_por_marco(fila)
	var opcoes := _opcoes_de_caso(fila, livres, candidatas)
	var sorteio := _sortear_regras_por_marco(candidatas, fila.size())
	var regras: Array[MartaRule] = sorteio["regras"]
	var marcos: Array[int] = sorteio["marcos"]
	plano.resize(livres.size())
	var tentativa := plano.duplicate()
	var casos := _garantir_casos_por_marco(regras, marcos, tentativa, livres, opcoes)
	if casos.size() == marcos_regras.size():
		plano = tentativa
	else:
		var ajuste := _redistribuir_casos(livres, opcoes)
		regras = ajuste["regras"]
		marcos = ajuste["marcos"]
		casos = ajuste["casos"]
		for j in casos:
			_reservar_andar(plano, j, casos[j], casos)
	_evitar_origem_no_proximo(regras, marcos, plano, livres, casos)
	_aplicar_falas(fila, livres, plano, casos)
	var erro := _diagnosticar_marcos(marcos, fila.size(), livres, opcoes)
	if erro.is_empty() and garantir_sabotagem_inicial and not _reservar_viagens_iniciais(fila, regras, marcos):
		erro = "A abertura precisa de três viagens comuns elegíveis para sabotagem."
	if dia_numero == 3 and not regras.is_empty() and erro.is_empty():
		_preparar_visitantes_dia_3(fila, livres, regras[0])
	var complementos := _sortear_complementos(regras.size())
	for k in mini(marcos_regras_obrigatorias.size(), regras_obrigatorias.size()):
		var marco := marcos_regras_obrigatorias[k]
		var posicao := marcos.bsearch(marco, false)
		marcos.insert(posicao, marco)
		regras.insert(posicao, regras_obrigatorias[k])
		complementos.insert(posicao, null)
	return {
		"fila": fila,
		"regras": regras,
		"marcos": marcos,
		"complementos": complementos,
		"agenda_error": erro,
	}


func _montar_dia_4(fila: Array[Dictionary], livres: Array[int]) -> Dictionary:
	const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
	# Preserve these six-floor requests when reserving cases for the common rules.
	var pedidos_sexto := [0, 2, 5, 10]
	var falas_sexto: Array = Lines.GUEST_LINES.duplicate()
	falas_sexto.shuffle()
	for i: int in pedidos_sexto:
		livres.erase(i)
		var fala := NPCDialogue.new()
		fala.texto = falas_sexto.pop_back()
		fala.andar_desejado = 6
		fila[i]["dialogue"] = fala

	var plano := _plano_de_andares(livres.size())
	for i in plano.size():
		if plano[i] == 6:
			plano[i] = 5
	var resultado := _montar_por_marcos(fila, livres, plano)
	_garantir_nomes_distintos(fila, "Geraldo")
	for i: int in Lines.DAY4_QUESTIONS:
		var pedido: NPCDialogue = fila[i]["dialogue"]
		var fala := pedido.duplicate() as NPCDialogue
		fala.texto = "\n\n".join([tr(Lines.DAY4_QUESTIONS[i]), tr(pedido.texto)])
		fila[i]["dialogue"] = fala
		fila[i]["questionamento"] = true
	return resultado


func _garantir_nomes_distintos(fila: Array[Dictionary], reservado: String) -> void:
	var nomes := {reservado: true}
	for entry in fila:
		if entry.get("fixo", false):
			continue
		var visitante: VisitorData = entry["visitor"]
		var nome: String = entry["nome"]
		if nomes.has(nome):
			var lista: NameList = visitante.lista_nomes
			if lista == null:
				lista = load(VisitorData.NOMES_PADRAO_PATH)
			var disponiveis := Array(lista.names)
			for usado in nomes:
				disponiveis.erase(usado)
			entry["nome"] = disponiveis.pick_random()
		nomes[entry["nome"]] = true


func _preparar_visitantes_dia_3(
	fila: Array[Dictionary], livres: Array[int], primeira_regra: MartaRule
) -> void:
	# Nomes únicos permitem autorizar uma visita real mesmo com casos reservados no fim da fila.
	var nomes := {"Rodolfo": true, fila.back()["nome"]: true}
	var textos: Dictionary = {}
	for i in livres:
		var entry := fila[i]
		var visitante: VisitorData = entry["visitor"]
		var nome: String = entry["nome"]
		if nomes.has(nome):
			var lista: NameList = visitante.lista_nomes
			if lista == null:
				lista = load(VisitorData.NOMES_PADRAO_PATH)
			var disponiveis := Array(lista.names)
			for usado in nomes:
				disponiveis.erase(usado)
			entry["nome"] = disponiveis.pick_random()
		nomes[entry["nome"]] = true
		textos[entry["dialogue"].texto] = true

	var rodolfo := fila[3]
	var guarda := preload("res://src/gameplay/scripts/phone_rule.gd").guarda("")
	var falas: Array[NPCDialogue] = []
	for fala in falas_comuns:
		var destino := RuleValidator.andar_esperado(
			rodolfo["visitor"], fala, dia_numero, [guarda, primeira_regra], rodolfo
		)
		if destino in [1, 2, 3, 4, 5] and not textos.has(fala.texto):
			falas.append(fala)
	rodolfo["dialogue"] = falas.pick_random()


func _reservar_viagens_iniciais(
	fila: Array[Dictionary], regras: Array[MartaRule], marcos: Array[int]
) -> bool:
	const BLOCO := 4
	const MINIMO := 3
	var acesso := preload("res://src/gameplay/scripts/phone_rule.gd").guarda("")
	var abertura: Array = [acesso]
	for i in regras.size():
		if marcos[i] == 0:
			abertura.append(regras[i])
	var elegiveis: Array[int] = []
	var vagas_tardias: Array[int] = []
	var falas_usadas: Dictionary = {}
	for i in fila.size():
		var visita := fila[i]
		var fala: NPCDialogue = visita.dialogue
		if fala:
			falas_usadas[fala.texto] = true
		if visita.get("fixo", false) or visita.get("alarme_bloqueado", false):
			continue
		# Um caso posterior fica onde está para preservar o marco da sua regra.
		if i >= BLOCO and visita.get("caso_regra", false):
			continue
		var destino := RuleValidator.andar_esperado(
			visita.visitor, visita.dialogue, dia_numero, abertura, visita
		)
		if destino >= 1 and destino <= 6 and not visita.visitor.has_tag("send_to_basement"):
			elegiveis.append(i)
		elif i >= BLOCO and not visita.visitor.has_tag("send_to_basement"):
			vagas_tardias.append(i)
	# If the original draw has too few normal trips, reuse unused dialogue from the day's bank.
	for i in vagas_tardias:
		if elegiveis.size() >= MINIMO:
			break
		var visita := fila[i]
		var opcoes: Array[NPCDialogue] = []
		for fala in falas_comuns:
			if fala and not falas_usadas.has(fala.texto):
				var destino := RuleValidator.andar_esperado(visita.visitor, fala, dia_numero, abertura, visita)
				if destino >= 1 and destino <= 6:
					opcoes.append(fala)
		if not opcoes.is_empty():
			var sorteada: NPCDialogue = opcoes.pick_random()
			visita["dialogue"] = sorteada
			falas_usadas[sorteada.texto] = true
			elegiveis.append(i)
	if elegiveis.size() < MINIMO or fila.size() < BLOCO:
		return false
	for i in MINIMO:
		var indice := elegiveis[i]
		if indice >= BLOCO:
			for vaga in BLOCO:
				if not elegiveis.has(vaga) and not fila[vaga].get("fixo", false) \
						and not fila[vaga].get("viagem_inicial_reservada", false):
					var deslocada := fila[vaga]
					fila[vaga] = fila[indice]
					fila[indice] = deslocada
					indice = vaga
					break
			if indice >= BLOCO:
				return false
		fila[indice]["viagem_inicial_reservada"] = true
	return true


func _diagnosticar_marcos(
	marcos: Array[int], tamanho_fila: int, livres: Array[int], opcoes: Array[Array]
) -> String:
	var restantes := marcos.duplicate()
	var erros := PackedStringArray()
	var anterior := -1
	for k in marcos_regras.size():
		var marco := marcos_regras[k]
		var causa := ""
		if marco < 0 or marco >= tamanho_fila:
			causa = "fora da fila de %d atendimentos" % tamanho_fila
		elif marco < anterior:
			causa = "marcos devem estar em ordem crescente ou coincidir"
		elif restantes.has(marco):
			restantes.erase(marco)
		else:
			causa = "faltam vagas distintas ou regras de origens distintas para cobrir todos os marcos"
			var vaga := false
			var elegivel := false
			for j in livres.size():
				if livres[j] >= marco:
					vaga = true
					if not opcoes[j].is_empty():
						elegivel = true
						break
			if not vaga:
				causa = "sem visita comum após o anúncio"
			elif not elegivel:
				causa = "sem combinação de fala e regra com efeito após o anúncio"
		if not causa.is_empty():
			erros.append("Marco %d (%d atendimentos concluídos): %s." % [k + 1, marco, causa])
		anterior = marco
	return "\n".join(erros)


func _candidatas_por_marco(fila: Array[Dictionary]) -> Array[MartaRule]:
	var andares_fixos: Dictionary = {}
	for entry in fila:
		if entry.get("fixo", false) and not entry.get("escolha_livre", false) and entry.get("dialogue"):
			andares_fixos[entry["dialogue"].andar_desejado] = true
	var candidatas: Array[MartaRule] = []
	for regra in regras_marta:
		if regra and regra.tem_efeito() and not andares_fixos.has(regra.andar_pedido):
			candidatas.append(regra)
	candidatas.shuffle()
	return candidatas


## Sorteio inicial preservado quando todos os marcos recebem um caso elegível.
func _sortear_regras_por_marco(banco: Array[MartaRule], tamanho_fila: int) -> Dictionary:
	var candidatas := banco.duplicate()
	var regras: Array[MartaRule] = []
	var marcos: Array[int] = []
	var origens: Dictionary = {}
	for marco in marcos_regras:
		if marco < 0 or marco >= tamanho_fila:
			continue
		for i in candidatas.size():
			if not origens.has(candidatas[i].andar_pedido):
				var regra: MartaRule = candidatas.pop_at(i)
				origens[regra.andar_pedido] = true
				regras.append(regra)
				marcos.append(marco)
				break
	return {"regras": regras, "marcos": marcos}


## A origem precisa de uma fala e de um efeito mesmo com a restrição nominal ativa.
func _opcoes_de_caso(
	fila: Array[Dictionary], livres: Array[int], banco: Array[MartaRule]
) -> Array[Array]:
	var opcoes: Array[Array] = []
	var acesso: Resource = preload("res://src/gameplay/scripts/phone_rule.gd").guarda("")
	for i in livres:
		var entry: Dictionary = fila[i]
		var visitante: VisitorData = entry["visitor"]
		var falas: Array[NPCDialogue] = falas_comuns.duplicate()
		if usar_falas_do_visitante:
			falas.append_array(visitante.dialogos)
		falas.append(entry["dialogue"])
		var elegiveis: Array[MartaRule] = []
		for regra in banco:
			for fala in falas + regra.falas_caso:
				if not fala or fala.andar_desejado != regra.andar_pedido:
					continue
				var antes := RuleValidator.andar_esperado(visitante, fala, dia_numero, [acesso], entry)
				var depois := RuleValidator.andar_esperado(visitante, fala, dia_numero, [acesso, regra], entry)
				if antes != depois and depois == regra.andar_destino:
					elegiveis.append(regra)
				break
		opcoes.append(elegiveis)
	return opcoes


## {posição em "livres": regra} — um caso por regra, depois do visitante logo seguinte ao anúncio.
func _garantir_casos_por_marco(
	regras: Array[MartaRule], marcos: Array[int], plano: Array[int],
	livres: Array[int], opcoes: Array[Array]
) -> Dictionary:
	var casos: Dictionary = {}
	for k in regras.size():
		var regra: MartaRule = regras[k]
		var vagas: Array[int] = []
		for j in mini(livres.size(), plano.size()):
			if livres[j] > marcos[k] and not casos.has(j) and regra in opcoes[j]:
				vagas.append(j)
		if vagas.is_empty():
			continue
		var alvo: int = -1
		for j in vagas:
			if plano[j] == regra.andar_pedido:
				alvo = j
				break
		if alvo == -1:
			alvo = vagas.pick_random()
			_reservar_andar(plano, alvo, regra, casos)
		casos[alvo] = regra
	return casos


func _reservar_andar(plano: Array[int], alvo: int, regra: MartaRule, casos: Dictionary) -> void:
	if plano[alvo] == regra.andar_pedido:
		return
	for t in plano.size():
		if plano[t] == regra.andar_pedido and not casos.has(t):
			plano[t] = plano[alvo]
			break
	plano[alvo] = regra.andar_pedido


## Preserva primeiro os marcos tardios. Se necessário, usa o atendimento logo após o marco.
## Uma vaga já reservada pode trocar de regra sem deslocar a ocorrência ou o anúncio.
func _redistribuir_casos(livres: Array[int], opcoes: Array[Array]) -> Dictionary:
	var vagas_por_marco: Dictionary = {}
	var origens: Dictionary = {}
	var casos: Dictionary = {}
	for k in range(marcos_regras.size() - 1, -1, -1):
		var marco := marcos_regras[k]
		if marco < 0:
			continue
		for j in range(livres.size() - 1, -1, -1):
			if livres[j] < marco:
				break
			if not casos.has(j) and _encaixar_caso(j, opcoes, origens, casos, {}):
				vagas_por_marco[k] = j
				break
	var regras: Array[MartaRule] = []
	var marcos: Array[int] = []
	for k in marcos_regras.size():
		if vagas_por_marco.has(k):
			regras.append(casos[vagas_por_marco[k]])
			marcos.append(marcos_regras[k])
	return {"regras": regras, "marcos": marcos, "casos": casos}


func _encaixar_caso(
	vaga: int, opcoes: Array[Array], origens: Dictionary, casos: Dictionary, tentadas: Dictionary
) -> bool:
	for regra: MartaRule in opcoes[vaga]:
		var origem := regra.andar_pedido
		if tentadas.has(origem):
			continue
		tentadas[origem] = true
		if not origens.has(origem) or _encaixar_caso(origens[origem], opcoes, origens, casos, tentadas):
			origens[origem] = vaga
			casos[vaga] = regra
			return true
	return false


## O visitante logo depois de um anúncio não pede o andar de origem de nenhuma regra dita naquele marco.
func _evitar_origem_no_proximo(regras: Array[MartaRule], marcos: Array[int], plano: Array[int], livres: Array[int], casos: Dictionary) -> void:
	var proibido: Dictionary = {} # posição em "plano" -> {andar: true}
	for k in regras.size():
		var j: int = livres.find(marcos[k])
		if j != -1 and j < plano.size():
			if not proibido.has(j):
				proibido[j] = {}
			proibido[j][regras[k].andar_pedido] = true
	for j in proibido:
		if casos.has(j) or not proibido[j].has(plano[j]):
			continue
		var trocas: Array[int] = []
		for t in plano.size():
			if t == j or casos.has(t) or proibido.has(t) or proibido[j].has(plano[t]):
				continue
			trocas.append(t)
		if not trocas.is_empty():
			var t: int = trocas.pick_random()
			var andar: int = plano[j]
			plano[j] = plano[t]
			plano[t] = andar


## Para cada regra, talvez uma fala de lore (sem repetir no dia).
func _sortear_complementos(quantidade: int) -> Array:
	var lore: Array[MartaRule] = []
	for regra in regras_marta:
		if regra and not regra.tem_efeito():
			lore.append(regra)
	lore.shuffle()
	var complementos: Array = []
	for k in quantidade:
		if not lore.is_empty() and randf() < chance_complemento:
			complementos.append(lore.pop_back())
		else:
			complementos.append(null)
	return complementos


## Quantas vezes a Marta consegue aparecer: depois de cada intervalo, se ainda houver visitante.
func _aparicoes_possiveis(tamanho_fila: int) -> int:
	if intervalo_regras <= 0:
		return 0
	return maxi(0, ceili(float(tamanho_fila) / intervalo_regras) - 1)


## Sorteia as regras do dia, em ordem fixa: a 1ª aparição da Marta dita uma regra de andar (com
## efeito) e as seguintes só regras de lore (sem efeito, não limitam nenhum andar). As obrigatórias
## entram no grupo delas (as de lore vêm antes das sorteadas). Regras que mudariam o destino de um
## visitante fixo (ex.: entregador) ficam de fora no dia, para não alterar eventos roteirizados.
func _sortear_regras(fila: Array[Dictionary]) -> Array[MartaRule]:
	var quantidade: int = mini(regras_por_dia, _aparicoes_possiveis(fila.size()))
	var escolhidas: Array[MartaRule] = []
	if quantidade <= 0:
		return escolhidas

	var andares_fixos: Dictionary = {}
	for entry in fila:
		if entry.get("fixo", false) and entry.get("dialogue"):
			andares_fixos[entry["dialogue"].andar_desejado] = true

	var de_andar: Array[MartaRule] = []
	var de_lore: Array[MartaRule] = []
	for regra in regras_marta:
		if regra == null or regras_obrigatorias.has(regra):
			continue
		if not regra.tem_efeito():
			de_lore.append(regra)
		elif not andares_fixos.has(regra.andar_pedido):
			de_andar.append(regra)
	de_andar.shuffle()
	de_lore.shuffle()
	for regra in regras_obrigatorias:
		if regra:
			if regra.tem_efeito():
				de_andar.push_front(regra)
			else:
				de_lore.push_front(regra)

	# 1ª aparição: regra de andar
	if not de_andar.is_empty():
		escolhidas.append(de_andar[0])
	# Depois: só lore
	while escolhidas.size() < quantidade and not de_lore.is_empty():
		escolhidas.append(de_lore.pop_front())
	return escolhidas


## Lista de andares para os visitantes aleatórios: cada andar_do_dia aparece uma vez em ordem
## sorteada; se houver mais visitantes que andares, começa outra rodada sorteada.
func _plano_de_andares(quantidade: int) -> Array[int]:
	var plano: Array[int] = []
	var rodada: Array[int] = []
	while plano.size() < quantidade and not andares_do_dia.is_empty():
		if rodada.is_empty():
			for andar in andares_do_dia:
				rodada.append(andar)
			rodada.shuffle()
		plano.append(rodada.pop_back())
	return plano


## Garante que uma regra com efeito tenha um visitante, depois de ser dita, pedindo o andar que ela
## afeta. Não muda a ordem das regras (a de andar é sempre a 1ª); só ajusta o plano de andares.
## Devolve {"posicao_livre": j, "regra": regra} do visitante que é o caso, ou {} se não deu.
func _garantir_caso_de_regra(regras: Array[MartaRule], plano: Array[int], livres: Array[int]) -> Dictionary:
	if intervalo_regras <= 0 or regras.is_empty() or plano.is_empty():
		return {}

	# A regra da posição k é dita depois de (k + 1) * intervalo atendimentos e vale para quem vem depois.
	# O caso não pode ser o visitante logo em seguida (índice "limite"): fica previsível demais.
	var aparicoes: Array[Dictionary] = []
	for k in regras.size():
		if not regras[k].tem_efeito():
			continue
		var limite: int = (k + 1) * intervalo_regras
		var vagas: Array[int] = [] # posições em "livres" (e em "plano") depois do próximo visitante
		for j in livres.size():
			if livres[j] > limite:
				vagas.append(j)
		if not vagas.is_empty():
			aparicoes.append({"posicao": k, "vagas": vagas})
	if aparicoes.is_empty():
		return {}

	var aparicao: Dictionary = aparicoes.pick_random()
	var regra: MartaRule = regras[aparicao["posicao"]]

	# O andar da regra tem de cair numa vaga depois da aparição
	var vagas_aparicao: Array[int] = aparicao["vagas"]
	var alvo: int = -1
	for j in vagas_aparicao:
		if plano[j] == regra.andar_pedido:
			alvo = j
			break
	if alvo == -1:
		alvo = vagas_aparicao.pick_random()
		var atual: int = plano.find(regra.andar_pedido)
		if atual != -1:
			plano[atual] = plano[alvo] # troca: o andar continua aparecendo no dia
		plano[alvo] = regra.andar_pedido
	return {"posicao_livre": alvo, "regra": regra}


## O visitante logo depois de cada regra com efeito não pede o andar dela: troca o andar dele
## com o de outro visitante aleatório (que não seja o caso garantido nem o próximo de outra regra).
func _evitar_caso_no_proximo(regras: Array[MartaRule], plano: Array[int], livres: Array[int], caso: Dictionary) -> void:
	if intervalo_regras <= 0:
		return
	var proibido: Dictionary = {} # posição em "plano" -> andar que ela não pode pedir
	for k in regras.size():
		if regras[k].tem_efeito():
			var j: int = livres.find((k + 1) * intervalo_regras)
			if j != -1 and j < plano.size():
				proibido[j] = regras[k].andar_pedido

	for j in proibido:
		if plano[j] != proibido[j]:
			continue
		var trocas: Array[int] = []
		for t in plano.size():
			if t == j or plano[t] == plano[j] or proibido.has(t):
				continue
			if not caso.is_empty() and caso["posicao_livre"] == t:
				continue
			trocas.append(t)
		if not trocas.is_empty():
			var t: int = trocas.pick_random()
			var andar: int = plano[j]
			plano[j] = plano[t]
			plano[t] = andar


## Dá a cada visitante aleatório uma fala do andar planejado, sem repetir texto no dia.
## casos: {posição em "livres": regra} dos visitantes que são caso garantido de uma regra.
func _aplicar_falas(fila: Array[Dictionary], livres: Array[int], plano: Array[int], casos: Dictionary) -> void:
	var usados: Dictionary = {}
	for entry in fila:
		if entry.get("fixo", false) and entry.get("dialogue"):
			usados[entry["dialogue"].texto] = true

	for j in livres.size():
		if j >= plano.size():
			break
		if plano[j] == MartaRule.SEM_EFEITO:
			continue
		var entry: Dictionary = fila[livres[j]]
		var preferidas: Array[NPCDialogue] = []
		if casos.has(j):
			entry["caso_regra"] = true
			preferidas = casos[j].falas_caso
		var fala: NPCDialogue = _sortear_fala(entry["visitor"], plano[j], usados, preferidas)
		if fala:
			entry["dialogue"] = fala
			usados[fala.texto] = true


## Fala para o andar pedido: primeiro as preferidas, depois as do visitante (se usar_falas_do_visitante)
## + falas_comuns.
## Evita textos já usados; se todas daquele andar já saíram, repete uma delas.
func _sortear_fala(visitante: VisitorData, andar: int, usados: Dictionary, preferidas: Array[NPCDialogue]) -> NPCDialogue:
	var do_dia: Array[NPCDialogue] = falas_comuns.duplicate()
	if usar_falas_do_visitante:
		do_dia = visitante.dialogos + falas_comuns
	var grupos: Array = [preferidas, do_dia]
	var fallback: Array[NPCDialogue] = []
	for grupo in grupos:
		var livres: Array[NPCDialogue] = []
		var do_andar: Array[NPCDialogue] = []
		for fala in grupo:
			if fala and fala.andar_desejado == andar:
				do_andar.append(fala)
				if not usados.has(fala.texto):
					livres.append(fala)
		if not livres.is_empty():
			return livres.pick_random()
		if not do_andar.is_empty():
			fallback = do_andar
	return fallback.pick_random() if not fallback.is_empty() else null
