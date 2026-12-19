extends SceneTree
## R1 PASSO 2: regras de lore dos Dias 1 e 2 da campanha.
## - nenhuma regra dos .tres dos Dias 1 e 2 (existente ou nova) menciona o 6º andar;
## - as 8 regras novas existem, só com fala e texto_prancheta exatos, ao final de regras_marta;
## - a lore não altera o número de regras de roteamento por dia nem entra no sorteio delas.
## Rodar: godot --headless --fixed-fps 60 --path . -s res://tests/gameplay_regression/campaign_lore_rules_test.gd

const DAYS := {
	1: "res://src/gameplay/schedules/campaign/campaign_day1.tres",
	2: "res://src/gameplay/schedules/campaign/campaign_day2.tres",
}
## Regras existentes antes do PASSO 2, na ordem do .tres (texto_prancheta).
const EXISTING := {
	1: [
		"Pediu o 2º andar? Mande para o 5º.",
		"Pediu o 4º andar? Negar acesso.",
		"Ninguém chamado Rogério trabalha aqui.",
		"Batidas no poço do elevador são normais.",
		"Sorria. As câmeras gravam a recepção.",
	],
	2: [
		"Pediu o 3º andar? Negar acesso.",
		"Pediu o 1º andar? Mande para o subsolo.",
		"Pediu o 4º andar? Mande para o 2º.",
		"Pediu o 5º andar? Mande para o 2º.",
		"A recepcionista anterior foi transferida.",
		"Botão S acendeu sozinho? Não aperte.",
		"Se os números não baterem, fale só com a Marta.",
	],
}
## [fala, texto_prancheta] das regras novas, na ordem.
const NEW_LORE := {
	1: [
		["Se alguém perguntar pelo elevador 4, diga que está em manutenção. Nunca existiu elevador 4, mas o povo insiste.",
			"Elevador 4? Está em manutenção."],
		["O café da recepção é só para funcionários. Se algum visitante pedir, diga que acabou. Acabou em 2019.",
			"Café: acabou."],
		["Não regue a planta do saguão. Ela é de plástico, mas o seu Godofredo ainda não percebeu.",
			"Não regue a planta."],
		["O relógio da parede está atrasado. Não corrija. Ele sempre foi assim e a gente já se acostumou.",
			"Não corrija o relógio."],
	],
	2: [
		["Se o telefone tocar três vezes e parar, não ligue de volta. Quem ligou já sabe que você não atendeu.",
			"Telefone tocou três vezes? Não ligue de volta."],
		["Visitante pediu uma caneta? Empreste. Mas conte as canetas depois. Elas somem.",
			"Emprestou caneta? Conte depois."],
		["Se o elevador tocar música, ignore. Se parar de tocar, ignore também.",
			"Música do elevador: ignore."],
		["Visitante esqueceu o guarda-chuva? Guarde na gaveta. Ninguém nunca volta para buscar.",
			"Guarda-chuva esquecido: gaveta."],
	],
}
## Regras de roteamento (com efeito) no banco e anúncios por dia, como antes do PASSO 2.
const ROUTING_BANK := {1: 2, 2: 4}
const ANNOUNCED := {1: 2, 2: 3}
const SEEDS: int = 200
const RECEPTION_SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const NominalRule := preload("res://src/gameplay/scripts/phone_rule.gd")

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	for number: int in DAYS:
		var day := load(DAYS[number]) as DayScheduleConfig
		_check(day != null, "Dia %d carrega" % number)
		if day == null:
			continue
		_no_sixth_floor(number, day)
		_bank_layout(number, day)
		_routing_unchanged(number, day)
	for language in ["pt_BR", "en"]:
		TranslationServer.set_locale(language)
		for number: int in DAYS:
			await _book(number, language)
	TranslationServer.set_locale("pt_BR")
	print("R1_LORE_RULES_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _mentions_sixth(rule: MartaRule) -> bool:
	if rule.andar_pedido == 6 or rule.andar_destino == 6:
		return true
	for text: String in [rule.fala, rule.texto_prancheta]:
		var lower := text.to_lower()
		if "6º" in lower or "sexto" in lower:
			return true
	return false


func _no_sixth_floor(number: int, day: DayScheduleConfig) -> void:
	for rule: MartaRule in day.regras_marta + day.regras_obrigatorias:
		_check(rule != null and not _mentions_sixth(rule),
			"Dia %d: regra não menciona o 6º andar: %s" % [number, rule.texto_prancheta if rule else "null"])


func _bank_layout(number: int, day: DayScheduleConfig) -> void:
	var existing: Array = EXISTING[number]
	var lore: Array = NEW_LORE[number]
	_check(day.regras_marta.size() == existing.size() + lore.size(),
		"Dia %d: banco com %d regras (achou %d)" % [number, existing.size() + lore.size(), day.regras_marta.size()])
	for k in mini(existing.size(), day.regras_marta.size()):
		_check(day.regras_marta[k].texto_prancheta == existing[k],
			"Dia %d: regra existente %d mantém posição e texto" % [number, k])
	for k in lore.size():
		var index: int = existing.size() + k
		if index >= day.regras_marta.size():
			_check(false, "Dia %d: lore nova %d ausente" % [number, k])
			continue
		var rule: MartaRule = day.regras_marta[index]
		_check(rule.fala == lore[k][0], "Dia %d: fala exata da lore nova %d" % [number, k])
		_check(rule.texto_prancheta == lore[k][1], "Dia %d: prancheta exata da lore nova %d" % [number, k])
		_check(not rule.tem_efeito() and rule.andar_pedido == MartaRule.SEM_EFEITO
			and rule.andar_destino == MartaRule.NEGAR and rule.falas_caso.is_empty(),
			"Dia %d: lore nova %d sem andar_pedido, andar_destino nem falas_caso" % [number, k])
		var shared := false
		for other: int in DAYS:
			if other != number:
				var other_day := load(DAYS[other]) as DayScheduleConfig
				shared = shared or other_day.regras_marta.has(rule)
		_check(not shared, "Dia %d: lore nova %d é sub-resource próprio do dia" % [number, k])


func _routing_unchanged(number: int, day: DayScheduleConfig) -> void:
	var routing := 0
	for rule: MartaRule in day.regras_marta:
		if rule.tem_efeito():
			routing += 1
	_check(routing == ROUTING_BANK[number], "Dia %d: %d regras de roteamento no banco" % [number, ROUTING_BANK[number]])
	_check(day.marcos_regras.size() == ANNOUNCED[number], "Dia %d: %d marcos de regra" % [number, ANNOUNCED[number]])
	var new_lore: Array[MartaRule] = []
	for k in NEW_LORE[number].size():
		var index: int = EXISTING[number].size() + k
		if index < day.regras_marta.size():
			new_lore.append(day.regras_marta[index])
	var spoken := 0
	var bad_count := 0
	var lore_drawn := 0
	for sample in SEEDS:
		seed(sample)
		var built := day.montar_dia()
		if not built.get("agenda_error", "").is_empty() or built.regras.size() != ANNOUNCED[number]:
			bad_count += 1
		for rule: MartaRule in built.regras:
			if not rule.tem_efeito():
				lore_drawn += 1
		for extra in built.get("complementos", []):
			if extra != null and new_lore.has(extra):
				spoken += 1
	_check(bad_count == 0, "Dia %d: %d anúncios e agenda válida em %d seeds (falhas: %d)" % [
		number, ANNOUNCED[number], SEEDS, bad_count])
	_check(lore_drawn == 0, "Dia %d: lore nunca é sorteada como regra de roteamento" % number)
	_check(spoken > 0, "Dia %d: lore nova pode ser dita como complemento" % number)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Livro de Regras na recepção 3D real com a agenda da campanha (rodar com --fixed-fps 60).
## Em jogo a lore só é falada (complemento); aqui todas as regras de lore do dia são postas nas
## regras ativas, junto com a regra permanente do 6º, para medir o pior caso de espaço no Livro.
func _book(number: int, language: String) -> void:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
	root.get_node("CampaignState").reset()
	Presenter.dia_em_andamento = load(DAYS[number])
	var scene: Node = load(RECEPTION_SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(5)
	var title := "%s · Dia %d" % [language, number]
	var lore: Array[MartaRule] = []
	for rule: MartaRule in scene.session.schedule_config.regras_marta:
		if not rule.tem_efeito():
			lore.append(rule)
			scene.session.add_extra_rule(rule)
	scene.session.add_extra_rule(NominalRule.guarda(
		"6º andar: só sobe quem o Godofredo ligar avisando. Os outros: negar."))
	scene.desk._open("book")
	await _frames(35)
	var page: RichTextLabel = scene.desk.modal.left_page
	var parsed := page.get_parsed_text()
	var missing: Array[String] = []
	for rule in lore:
		if not tr(rule.texto_prancheta) in parsed:
			missing.append(rule.texto_prancheta)
	_check(lore.size() == 3 + NEW_LORE[number].size() and missing.is_empty(),
		"%s: todas as lores no Livro (faltam: %s)" % [title, missing])
	var bar := page.get_v_scroll_bar()
	var fits := page.get_content_height() <= page.size.y
	if not fits:
		bar.value = bar.max_value
		await _frames(2)
	var last := tr(lore.back().texto_prancheta) if not lore.is_empty() else ""
	_check(fits or (page.scroll_active and bar.value > 0
		and is_equal_approx(bar.value, bar.max_value - bar.page) and last in page.get_parsed_text()),
		"%s: Livro cabe na página ou rola até a última linha (altura %d, página %d)" % [
			title, page.get_content_height(), page.size.y])
	print("  %s: altura do texto %d, página %d, %s" % [
		title, page.get_content_height(), page.size.y, "cabe" if fits else "com rolagem"])
	scene.desk.modal.close(true)
	Presenter.dia_em_andamento = null
	var transition := root.get_node("SceneTransition")
	if transition.is_busy():
		await transition.finished
	scene.queue_free()
	await _frames(5)
