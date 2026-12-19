extends SceneTree
## F0 (plano de finalização, roteiro v4.1): agenda por marcos, regras compatíveis, casos garantidos,
## regras de abertura/telefone na sessão, visitas com botões limitados e CampaignState.
## Rodar: Godot --headless --path . -s res://tests/gameplay_regression/campaign_foundation_test.gd

const Session := preload("res://src/gameplay/scripts/reception_session.gd")
const Validator := preload("res://src/shared/scripts/rule_validator.gd")
const Campaign := preload("res://autoload/campaign/campaign_state.gd")
const NominalRule := preload("res://src/gameplay/scripts/phone_rule.gd")
const RECEPTION_SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SEEDS: int = 300

var checks: int = 0
var failures: int = 0


func _book_authorizations(scene: Node) -> Array[String]:
	var visible_names: Array[String] = []
	scene.desk._refresh_book()
	var contents: String = scene.desk.modal.right_page.get_parsed_text()
	for line in contents.split("\n"):
		if line.begins_with("• "):
			visible_names.append(line.trim_prefix("• "))
	return visible_names


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _rule(pedido: int, destino: int, text: String) -> MartaRule:
	var rule := MartaRule.new()
	rule.andar_pedido = pedido
	rule.andar_destino = destino
	rule.fala = text
	rule.texto_prancheta = text
	return rule


## Dia 1 do roteiro: regras depois do 1º e do 3º atendimento (RH 2→5, Marketing 4→negar) + 3 de lore.
func _day1_config() -> DayScheduleConfig:
	var day: DayScheduleConfig = (load("res://src/gameplay/schedules/day1.tres") as DayScheduleConfig).duplicate()
	var bank: Array[MartaRule] = [_rule(2, 5, "RH"), _rule(4, 999, "Marketing"),
		_rule(0, 999, "Rogério"), _rule(0, 999, "Batidas"), _rule(0, 999, "Câmeras")]
	day.regras_marta = bank
	day.marcos_regras = PackedInt32Array([1, 3])
	day.marcos_telefone = PackedInt32Array()
	return day


## Dia 2 do roteiro: 9 aleatórios + entregador (só S/X, escolha livre), regras em 0/0/6 (6 por telefone).
func _day2_config() -> DayScheduleConfig:
	var base: DayScheduleConfig = load("res://src/gameplay/schedules/day2.tres")
	var day: DayScheduleConfig = base.duplicate()
	var random := DayInteraction.new()
	random.modo = DayInteraction.Modo.ALEATORIO
	random.repeticoes = 9
	var fixed: DayInteraction = base.interacoes.back().duplicate()
	fixed.botoes_permitidos = PackedInt32Array([-1, 999])
	fixed.escolha_livre = true
	fixed.alarme_bloqueado = true
	fixed.chave_escolha = "lucas_d2"
	var interactions: Array[DayInteraction] = [random, fixed]
	day.interacoes = interactions
	var bank: Array[MartaRule] = [_rule(3, 999, "TI"), _rule(1, -1, "Refeitório"), _rule(4, 2, "Marketing"),
		_rule(5, 6, "Arquivo"), _rule(0, 999, "Recepcionista"), _rule(0, 999, "Painel"), _rule(0, 999, "Conta")]
	day.regras_marta = bank
	day.marcos_regras = PackedInt32Array([0, 0, 6])
	day.marcos_telefone = PackedInt32Array([6])
	return day


func _run() -> void:
	_finished(_schedule_checks("day1", _day1_config(), 2), "schedule day1")
	_finished(_schedule_checks("day2", _day2_config(), 3), "schedule day2")
	_finished(_campaign_case_checks(), "campaign cases")
	_finished(_case_scarcity_checks(), "case scarcity")
	_finished(_reserved_case_call_checks(), "reserved cases and phone")
	_finished(_session_checks(), "session")
	_finished(_campaign_checks(), "campaign")
	_finished(_legacy_checks(), "legacy")
	_finished(_visitor_identity_checks(), "visitor identity")
	_finished(await _nominal_identity_checks(), "nominal identity")
	_finished(await _nominal_lifecycle_checks(), "nominal lifecycle")
	_finished(_precedence_checks(), "precedence")
	_finished(_shared_destination_checks(), "shared destination")
	_finished(_rule_activation_conflicts(), "rule activation conflicts")
	_finished(await _unannounced_retry_checks(), "retry announces opening rules")
	await process_frame
	print("F0_FOUNDATION_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _campaign_case_checks() -> bool:
	var run := root.get_node("CampaignRun")
	var guard: Resource = NominalRule.guarda("")
	for number in [1, 2, 3]:
		var day: DayScheduleConfig = run.schedule_for_day(number)
		for sample in SEEDS:
			seed(sample)
			var built := day.montar_dia()
			_check(built.get("agenda_error", "").is_empty(), "Active agenda passes preflight")
			_check(built.fila.size() == [6, 10, 7][number - 1]
				and built.fila.back().fixo and built.fila.back().visitor == day.interacoes.back().visitante,
				"The campaign keeps the same total and final fixed visitor")
			_check(built.regras.size() == [2, 3, 2][number - 1],
				"The campaign keeps all scheduled announcements")
			_check_effective_cases(built, day, guard)
	return true


func _check_effective_cases(built: Dictionary, day: DayScheduleConfig, guard: Resource) -> void:
	var rules: Array[MartaRule] = built.regras
	var covered: Dictionary = {}
	for index in built.fila.size():
		var entry: Dictionary = built.fila[index]
		if not entry.get("caso_regra", false):
			continue
		var active: Array = [guard]
		var tested: MartaRule
		for k in rules.size():
			var marco: int = built.marcos[k] if built.has("marcos") else (k + 1) * day.intervalo_regras
			if marco <= index:
				active.append(rules[k])
				if rules[k].tem_efeito() and entry.dialogue.andar_desejado == rules[k].andar_pedido:
					tested = rules[k]
		_check(tested != null and not entry.fixo, "A common case follows its announcement")
		if tested == null:
			continue
		_check(not covered.has(tested), "A reserved case covers a distinct rule")
		covered[tested] = true
		var actual := Validator.andar_esperado(
			entry.visitor, entry.dialogue, day.dia_numero, active, entry
		)
		active.erase(tested)
		var otherwise := Validator.andar_esperado(
			entry.visitor, entry.dialogue, day.dia_numero, active, entry
		)
		_check(actual == tested.andar_destino and actual != otherwise,
			"The reserved case is affected by its rule under effective precedence")
	_check(covered.size() == rules.filter(func(rule): return rule.tem_efeito()).size(),
		"Every announced gameplay rule has a distinct reserved case")


func _case_scarcity_checks() -> bool:
	var run := root.get_node("CampaignRun")
	var day: DayScheduleConfig = run.schedule_for_day(2).duplicate()
	day.banco_ampliado = false
	var viable := _rule(4, 2, "Valid")
	var blocked := _rule(6, 2, "Masked by direct-access restriction")
	day.marcos_regras = PackedInt32Array([8])
	day.regras_marta = [blocked, viable]
	for sample in 30:
		seed(sample)
		var built := day.montar_dia()
		_check(built.regras == [viable] and built.marcos == [8]
			and built.fila[8].get("caso_regra", false) and built.agenda_error.is_empty(),
			"Use an eligible immediate case when it is the only common slot after the milestone")
		_check_effective_cases(built, day, NominalRule.guarda(""))
	day.marcos_regras = PackedInt32Array([9])
	var diagnostic: String = day.montar_dia().agenda_error
	_check("9 atendimentos concluídos" in diagnostic and "sem visita comum" in diagnostic,
		"A fixed visitor cannot service a late common rule")

	day.marcos_regras = PackedInt32Array([0])
	day.regras_marta = [blocked]
	_check("sem combinação de fala e regra com efeito" in day.montar_dia().agenda_error,
		"A masked rule cannot be announced without a case")
	day.regras_marta = [viable]
	day.falas_comuns = []
	day.usar_falas_do_visitante = false
	var ordinary: DayInteraction = day.interacoes[0].duplicate()
	var dialogue := NPCDialogue.new()
	dialogue.andar_desejado = 2
	ordinary.dialogo = dialogue
	day.interacoes = [ordinary, day.interacoes.back()]
	_check("sem combinação de fala e regra com efeito" in day.montar_dia().agenda_error,
		"An origin without a matching dialogue is not a case")

	# A repeated milestone requests a second required announcement, not optional lore.
	day = run.schedule_for_day(2).duplicate()
	day.banco_ampliado = false
	day.marcos_regras = PackedInt32Array([0, 0])
	day.regras_marta = [viable]
	var session := Session.new()
	root.add_child(session)
	session.start_day(day)
	_check("Marco 2 (0 atendimentos concluídos)" in session.agenda_error
		and "origens distintas" in session.agenda_error, "Missing mandatory opening rule is diagnosed")
	_check(session.state == Session.State.FAILED and session.queue_data.is_empty()
		and not session.finish_intro(session.generation), "An invalid agenda cannot start")
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	Presenter.dia_em_andamento = day
	var scene = load(RECEPTION_SCENE).instantiate()
	root.add_child(scene)
	var dialog := scene.get_node_or_null("AgendaError") as AcceptDialog
	_check(scene.stage == scene.Stage.UNSUPPORTED
		and scene.presentation_error == session.agenda_error
		and dialog != null and dialog.dialog_text == session.agenda_error,
		"The reception rejects the shift and presents the same diagnostic")
	scene.queue_free()
	Presenter.dia_em_andamento = null
	day.marcos_regras = PackedInt32Array([0])
	day.chance_complemento = 0.0
	_check(day.montar_dia().complementos == [null], "Optional lore may be absent")
	session.start_day(day)
	_check(session.agenda_error.is_empty() and session.finish_intro(session.generation),
		"A viable retry starts even without optional lore")
	day.marcos_regras = PackedInt32Array([4, 1, 10])
	diagnostic = day.montar_dia().agenda_error
	_check("ordem crescente" in diagnostic and "fora da fila" in diagnostic,
		"Invalid milestone order and out-of-bounds milestones are diagnosed")
	session.queue_free()
	return true


func _reserved_case_call_checks() -> bool:
	var scene = load(RECEPTION_SCENE).instantiate()
	root.add_child(scene)
	var day: DayScheduleConfig = root.get_node("CampaignRun").schedule_for_day(1).duplicate()
	day.banco_ampliado = false
	day.marcos_regras = PackedInt32Array([3])
	day.regras_marta = [day.regras_marta[0]]
	for sample in [5, 17]:
		seed(sample)
		scene.session.start_day(day)
		var session: Node = scene.session
		session.finish_intro(session.generation)
		for index in 3:
			_serve(session)
			session.complete_visit(session.current_visit_id)
			session.finish_interval(session.current_visit_id)
		var before: Array = session.queue_data
		var guest: Dictionary = scene.story._plan_guest()
		var fallbacks := ["Sr. Albuquerque", "Dona Cecília", "Dr. Fontes"]
		_check(guest.name in fallbacks and guest.requests.is_empty(),
			"With no eligible guest, reuse the existing fallbacks")
		var request := NPCDialogue.new()
		request.andar_desejado = 6
		_check(before.size() == 3 and before[1].caso_regra and before[2].fixo
			and not session.override_upcoming(1, {"dialogue": request})
			and not session.override_upcoming(2, {"dialogue": request})
			and session.queue_data == before,
			"Restart reserves a new case; nominal changes cannot consume it or touch Lucas")
	scene.queue_free()
	return true


func _precedence_checks() -> bool:
	var visitor := VisitorData.new()
	var request := NPCDialogue.new()
	request.andar_desejado = 6
	var access: Resource = NominalRule.guarda("")
	var guest: Resource = NominalRule.convidado(access, "Ana", "")
	var redirect := _rule(6, 2, "Conflict")
	var announced: Array = [access, redirect, guest]
	for rules in [announced, [guest, redirect, access]]:
		_check(Validator.andar_esperado(visitor, request, 2, rules, {"nome": "Ana"}) == 6,
			"Communicated nominal approval prevails in either order")
		_check(Validator.andar_esperado(visitor, request, 2, rules, {"nome": "Bia"}) == 999,
			"Direct restricted request cannot bypass denial through a common redirect")
	_check(Validator.andar_esperado(visitor, request, 2, [access], {"nome": "Ana"}) == 999,
		"Constructing a guest rule does not authorize without activating it")
	visitor.tags = ["send_to_basement"]
	_check(Validator.andar_esperado(visitor, request, 3, announced, {"nome": "Ana"}) == -1,
		"Scripted basement travel has precedence over nominal and common rules")
	visitor.tags = ["deny_access", "send_to_basement"]
	_check(Validator.andar_esperado(visitor, request, 3, announced, {"nome": "Ana"}) == 999,
		"Explicit denial takes precedence even over special travel")
	visitor.tags.clear()
	request.andar_desejado = -1
	var scripted := {"fixo": true, "botoes": PackedInt32Array([-1])}
	_check(Validator.andar_esperado(visitor, request, 1, [_rule(-1, 2, "Conflict")], scripted) == -1,
		"A fixed one-button visit keeps its authored destination")
	request.andar_desejado = 5
	_check(Validator.andar_esperado(visitor, request, 2, [access, _rule(5, 6, "Archive")]) == 6,
		"An explicit redirect to the sixth is distinct from a direct request")
	var shared: Array = [_rule(2, 1, "First"), _rule(3, 1, "Second"), _rule(1, 999, "No chaining")]
	for origin in [2, 3]:
		request.andar_desejado = origin
		_check(Validator.andar_esperado(visitor, request, 2, shared) == 1,
			"Distinct origins can share a destination without chaining")
	return true


func _shared_destination_checks() -> bool:
	var config := _day1_config()
	config.marcos_regras = PackedInt32Array([1, 2, 3])
	config.regras_marta = [
		_rule(2, 5, "First"), _rule(2, 5, "Same origin"), _rule(4, 5, "Same destination")
	]
	for index in 30:
		seed(9110 + index)
		var rules: Array = config.montar_dia().regras
		_check(rules.size() == 2 and rules[0].andar_pedido != rules[1].andar_pedido
			and rules[0].andar_destino == 5 and rules[1].andar_destino == 5,
			"The draw excludes duplicate origins while allowing a shared destination")
	return true


func _rule_activation_conflicts() -> bool:
	var session := Session.new()
	root.add_child(session)
	var config := _day1_config()
	session.start_day(config)
	var planned: MartaRule = session.rules_today.front()
	session.add_extra_rule(planned)
	session.add_extra_rule(_rule(planned.andar_pedido, 6, "Conflicts with announcement"))
	_check(session.active_rules.is_empty(), "Planned origins cannot be installed as additional rules")
	var first := _rule(1, 5, "First communicated rule")
	var second := _rule(3, 5, "Distinct origin and same destination")
	session.add_extra_rule(first)
	session.add_extra_rule(second)
	session.add_extra_rule(_rule(1, 2, "Already active origin"))
	_check(session.active_rules == [first, second], "Only distinct common origins become active")
	session.start_day(config)
	_check(session.active_rules.is_empty(), "Restart clears communicated common rules")
	session.add_extra_rule(_rule(1, 2, "Origin available again"))
	_check(session.active_rules.size() == 1, "An origin can be reused in another attempt")
	session.queue_free()
	return true


func _unannounced_retry_checks() -> bool:
	var script = load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")
	script._retry_day = 2
	var scene = load(RECEPTION_SCENE).instantiate()
	scene.test_day = 2
	root.add_child(scene)
	for frame in 6:
		await process_frame
	var active: Array = scene.session.active_rules.filter(func(rule): return rule.tem_efeito())
	_check(active.is_empty() and scene.session.state == Session.State.RULE,
		"Fresh opening rules stay pending on a standalone retry until announced")
	_check(not scene.desk._can_choose() and scene.story.guard != null
		and scene.session.active_rules.has(scene.story.guard),
		"The desk waits for announcements while the permanent restriction remains")
	scene.queue_free()
	return true


func _visitor_identity_checks() -> bool:
	var run := root.get_node("CampaignRun")
	var days: Array[DayScheduleConfig] = []
	var special_ids: Dictionary = {}
	for number in [1, 2, 3]:
		var day: DayScheduleConfig = run.schedule_for_day(number)
		days.append(day)
		special_ids[day.interacoes.back().visitante.id] = true
	for day in days:
		var names: Dictionary = {}
		var sprites: Dictionary = {}
		var fixed: DayInteraction = day.interacoes.back()
		for index in SEEDS:
			seed(6100 + index)
			var queue: Array[Dictionary] = day.build_queue()
			var last: Dictionary = queue.back()
			_check(last.fixo and last.visitor == fixed.visitante and last.nome == fixed.visitante.nome
				and last.sprite == fixed.sprite and last.dialogue == fixed.dialogo,
				"Fixed character retains its name, sprite and original request")
			for entry in queue.slice(0, -1):
				names[entry.nome] = true
				sprites[entry.sprite] = true
				_check(not entry.fixo and not special_ids.has(entry.visitor.id),
					"Common pool excludes the authored narrative identities")
				_check(not entry.nome.is_empty() and entry.sprite in entry.visitor.sprites
					and entry.dialogue != null,
					"Common draw keeps name, sprite and request on the same entry")
		_check(names.size() > 1 and sprites.size() > 1, "Common names and sprites vary across seeds")

	var day: DayScheduleConfig = days[0].duplicate()
	var random: DayInteraction = day.interacoes[0].duplicate()
	var fixed: DayInteraction = day.interacoes.back()
	day.pool_padrao = [fixed.visitante, day.pool_padrao[0]]
	day.interacoes = [random, fixed]
	for explicit_pool in [false, true]:
		if explicit_pool:
			random.pool = [fixed.visitante.duplicate(), day.pool_padrao[1]]
		seed(6100)
		for entry in day.build_queue().slice(0, -1):
			_check(entry.visitor.id != fixed.visitante.id,
				"A fixed character cannot leak into a common pool, even as a copy")
	return true


func _nominal_identity_checks() -> bool:
	var scene = load(RECEPTION_SCENE).instantiate()
	root.add_child(scene)
	var session: Node = scene.session
	var day := DayScheduleConfig.new()
	day.regras_por_dia = 0
	var line := NPCDialogue.new()
	line.texto = "Segundo andar."
	line.andar_desejado = 2
	for display_name in ["Homônimo", "Atendido", "Próximo", "Homônimo"]:
		var template := VisitorData.new()
		template.nome = display_name
		var ordinary := DayInteraction.new()
		ordinary.pool = [template]
		ordinary.dialogo = line
		day.interacoes.append(ordinary)
	var authored: DayScheduleConfig = load("res://src/gameplay/schedules/campaign/campaign_day1.tres")
	day.interacoes.append(authored.interacoes.back())
	session.start_day(day)
	session.finish_intro(session.generation)
	var first_id := ""
	for index in 2:
		session.request_next_visit(session.generation)
		var visit_id: String = session.current_visit_id
		_check(not visit_id.is_empty() and visit_id != first_id, "Visit ID identifies the occurrence")
		first_id = visit_id
		session.service_reached(visit_id)
		session.submit_decision(visit_id, 2)
		session.complete_visit(visit_id)
		session.finish_interval(visit_id)
	var original: Dictionary = session.queue_data[1]
	_check(scene.story._plan_guest().name != original.nome and session.queue_data[1] == original,
		"A nominal authorization cannot reuse a name already seen at the desk")
	_check(not session.override_upcoming(1, {"nome": "Nome inconsistente"}),
		"The phone cannot replace the visitor identity")
	_check(not session.override_upcoming(2, {"dialogue": line}),
		"The phone cannot change the fixed visitor's request")

	day.interacoes.assign(day.interacoes.slice(2))
	session.start_day(day)
	scene._session_generation = session.generation
	original = session.queue_data[1]
	scene.story._ring({"caller": "Godofredo", "kind": "guest", "lines": ["Entrada para {nome}."]})
	scene.devices.phone_clicked.emit()
	_check(_book_authorizations(scene).is_empty() and session.queue_data[1] == original,
		"Picking up the phone cannot publish an uncommunicated authorization")
	scene.hud.hide_call()
	for frame in 8:
		scene.hud._call_skip = true
		await process_frame
	_check(_book_authorizations(scene).is_empty() and session.queue_data[1] == original,
		"Interrupting an authorization cannot change the visit or publish the rule")
	_check(scene.story._plan_guest().name == original.nome, "Restart clears the names seen this shift")
	scene.story._ring({"caller": "Godofredo", "kind": "guest", "lines": ["Entrada para {nome}."]})
	scene.devices.phone_clicked.emit()
	session.finish_intro(session.generation)
	session.request_next_visit(session.generation)
	scene.visit_id = session.current_visit_id
	for frame in 8:
		scene.hud._call_skip = true
		await process_frame
	_check(_book_authorizations(scene) == [original.nome] and scene.story.guard_has(original.nome),
		"Completing the call publishes exactly one authorization")
	var updated: Dictionary = session.queue_data[0]
	_check(updated.is_read_only()
		and updated.visit_id == original.visit_id
		and updated.nome == original.nome and updated.visitor == original.visitor
		and updated.sprite == original.sprite,
		"Authorization replaces only the request on an immutable snapshot")
	_check(updated.dialogue.andar_desejado == 6 and original.dialogue == line,
		"The new request is for the sixth floor without rewriting the old dialogue")
	_check(session.current_visit_id != first_id and not session.service_reached(first_id),
		"Restart invalidates the old service occurrence")
	scene.queue_free()
	return true


func _nominal_lifecycle_checks() -> bool:
	var scene = load(RECEPTION_SCENE).instantiate()
	root.add_child(scene)
	var session: Node = scene.session
	var day := DayScheduleConfig.new()
	day.regras_por_dia = 0
	for display_name in ["Próximo", "Convidado"]:
		var visitor := VisitorData.new()
		visitor.nome = display_name
		var interaction := DayInteraction.new()
		interaction.pool = [visitor]
		day.interacoes.append(interaction)
	session.start_day(day)
	scene._session_generation = session.generation
	session.finish_intro(session.generation)
	var call := {"caller": "Godofredo", "kind": "guest", "lines": ["Entrada para {nome}."]}
	var before: Array = session.queue_data
	scene.story._ring(call)
	scene.story._process(scene.story.RING_TIMEOUT)
	_check(scene.story.warnings == 1 and scene.story.missed == 1 and not scene.devices.ringing,
		"A missed Godofredo guest call warns once and does not repeat")
	_check(_book_authorizations(scene).is_empty() and session.queue_data == before,
		"A missed call leaves the queue and authorizations intact")

	scene.story._ring(call)
	scene.devices.phone_clicked.emit()
	for index in 2:
		_serve(session)
		session.complete_visit(session.current_visit_id)
		session.finish_interval(session.current_visit_id)
	scene.visit_id = session.current_visit_id
	await _finish_nominal_test_call(scene)
	_check(_book_authorizations(scene).is_empty() and not scene.story.guard_has("Convidado"),
		"An announcement cannot grant access to a guest who already left the queue")

	for index in 2:
		scene.story._rng.seed = 42
		scene.story._ring(call)
		scene.devices.phone_clicked.emit()
		await _finish_nominal_test_call(scene)
	var fallback: String = _book_authorizations(scene).back()
	var registrations: Array = session.active_rules.filter(func(rule):
		return rule.get("final") == true
	)
	_check(registrations.size() == 1 and _book_authorizations(scene) == [fallback]
		and scene.story.guard_has(fallback),
		"Repeated fallback calls publish one rule and one name for the same fallback")
	_check(session.queue_data.is_empty(), "Fallback does not create a visitor")

	day.interacoes.resize(1)
	day.interacoes[0].pool[0].nome = fallback
	session.start_day(day)
	scene._session_generation = session.generation
	scene.visit_id = ""
	scene.story._rng.seed = 42
	_check(scene.story._plan_guest().name != fallback,
		"A fallback name cannot match a real visitor already in the queue")
	day.interacoes.clear()
	for display_name in ["Sr. Albuquerque", "Dona Cecília", "Dr. Fontes"]:
		var fixed := DayInteraction.new()
		fixed.modo = DayInteraction.Modo.FIXO
		fixed.visitante = VisitorData.new()
		fixed.visitante.nome = display_name
		day.interacoes.append(fixed)
	session.start_day(day)
	_check(scene.story._plan_guest().is_empty(),
		"When every fallback would match a real visitor, withhold the authorization")
	scene.queue_free()
	return true


func _finish_nominal_test_call(scene: Node) -> void:
	for frame in 8:
		scene.hud._call_skip = true
		await process_frame


func _schedule_checks(label: String, day: DayScheduleConfig, expected_rules: int) -> bool:
	_check(day.usa_marcos(), "%s uses milestones" % label)
	for s in SEEDS:
		seed(1000 + s)
		var built: Dictionary = day.montar_dia()
		var queue: Array = built["fila"]
		var rules: Array = built["regras"]
		var marcos: Array = built["marcos"]
		var complements: Array = built["complementos"]
		_check(rules.size() == expected_rules, "%s seed %d: %d rules (got %d)" % [label, s, expected_rules, rules.size()])
		_check(marcos.size() == rules.size() and complements.size() == rules.size(), "%s: aligned arrays" % label)
		var origins: Dictionary = {}
		for k in rules.size():
			var rule: MartaRule = rules[k]
			_check(rule.tem_efeito(), "%s: every milestone rule has an effect" % label)
			_check(not origins.has(rule.andar_pedido), "%s seed %d: origin %d repeated" % [label, s, rule.andar_pedido])
			origins[rule.andar_pedido] = true
			_check(marcos[k] == day.marcos_regras[k], "%s: milestone kept in order" % label)
			# Guaranteed case: a random visitor after the next one asks for the rule's origin floor.
			var has_case := false
			for i in range(marcos[k] + 1, queue.size()):
				var entry: Dictionary = queue[i]
				if entry.get("caso_regra", false) and not entry.fixo and entry.dialogue.andar_desejado == rule.andar_pedido:
					has_case = true
			_check(has_case, "%s seed %d: rule %d->%d has a later case" % [label, s, rule.andar_pedido, rule.andar_destino])
			# The visitor right after the announcement does not ask for the rule's origin.
			var next: Dictionary = queue[marcos[k]]
			if not next.fixo:
				_check(next.dialogue.andar_desejado != rule.andar_pedido,
					"%s seed %d: visitor right after milestone %d asks for the rule's floor" % [label, s, marcos[k]])
		var cases := 0
		for entry in queue:
			if entry.get("caso_regra", false):
				cases += 1
				_check(not entry.fixo, "%s: fixed visitors are never cases" % label)
		_check(cases == rules.size(), "%s seed %d: one distinct case per rule (%d/%d)" % [label, s, cases, rules.size()])
		var lore_seen: Dictionary = {}
		for extra in complements:
			if extra != null:
				_check(not extra.tem_efeito(), "%s: complements are lore only" % label)
				_check(not lore_seen.has(extra), "%s: complement not repeated" % label)
				lore_seen[extra] = true
		var texts: Dictionary = {}
		for entry in queue:
			if not entry.fixo:
				_check(not texts.has(entry.dialogue.texto), "%s seed %d: line repeated in the day" % [label, s])
				texts[entry.dialogue.texto] = true
	return true


func _serve(session: Node, floor_code: int = 0) -> Dictionary:
	var entry: Dictionary = session.request_next_visit(session.generation)
	if entry.is_empty():
		return {}
	session.service_reached(session.current_visit_id)
	var code: int = floor_code if floor_code != 0 else Validator.andar_esperado(entry.visitor, entry.dialogue,
		session.day_number, session.active_rules, entry)
	return session.submit_decision(session.current_visit_id, code)


func _session_checks() -> bool:
	seed(77)
	var session: Node = Session.new()
	root.add_child(session)
	session.start_day(_day2_config())
	var generation: int = session.generation
	_check(session.state == Session.State.INTRO, "Day starts in INTRO")
	# Two opening rules (milestone 0), then back to INTRO.
	for k in 2:
		var rule: MartaRule = session.take_waiting_rule(generation)
		_check(rule != null, "Opening rule %d is due" % k)
		if rule == null:
			break
		_check(not session.is_phone_rule(rule), "Opening rule is in person")
		_check(session.take_waiting_rule(generation) == null, "Opening rule reserved once")
		_check(session.activate_pending_rule(generation, rule) and session.finish_rule(generation, rule), "Opening rule %d done" % k)
		_check(session.state == Session.State.INTRO, "Back to INTRO after opening rule")
	_check(session.take_waiting_rule(generation) == null, "No third opening rule")
	_check(session.active_rules.size() == 2, "Two rules active before the first visitor")
	_check(session.finish_intro(generation), "Intro finishes after the opening rules")
	_check(session.take_waiting_rule(generation) == null, "Nothing due at READY with 0 served")

	# Visits 1..6; the phone rule is due after the 6th.
	var phone_rule: MartaRule = null
	for i in 6:
		var result: Dictionary = _serve(session)
		_check(result.get("correct", false), "Visit %d answered correctly" % (i + 1))
		var id: String = session.current_visit_id
		session.complete_visit(id)
		var due: MartaRule = session.take_due_rule(id)
		if i < 5:
			_check(due == null, "No rule after visit %d" % (i + 1))
			session.finish_interval(id)
		else:
			phone_rule = due
	_check(phone_rule != null and session.is_phone_rule(phone_rule), "Third rule due after 6, by phone")
	if phone_rule:
		_check(session.request_next_visit(generation).is_empty(), "No visitor while the phone rule is pending")
		_check(session.activate_pending_rule(generation, phone_rule) and session.finish_rule(generation, phone_rule), "Phone rule done")
		_check(session.state == Session.State.READY, "READY after the phone rule")
	# Visits 7..9, then the scripted delivery visit.
	for i in 3:
		_serve(session)
		var id: String = session.current_visit_id
		session.complete_visit(id)
		_check(session.take_due_rule(id) == null, "No more rules")
		session.finish_interval(id)
	var last: Dictionary = session.request_next_visit(generation)
	_check(last.get("fixo", false) and last.get("chave_escolha", "") == "lucas_d2", "Scripted visit last")
	session.service_reached(session.current_visit_id)
	_check(not session.is_choice_allowed(3) and session.is_choice_allowed(-1) and session.is_choice_allowed(999), "Only S/X allowed")
	_check(session.submit_decision(session.current_visit_id, 3).is_empty(), "Disallowed button rejected")
	_check(session.state == Session.State.SERVING and session.wrong_dispatches == 0, "Rejected button is not an error")
	var choice: Dictionary = session.submit_decision(session.current_visit_id, 999)
	_check(choice.get("correct", false) and choice.get("escolha", 0) == 999, "Free choice X is valid and recorded")
	session.queue_free()

	# Day 1 shape: rules after 1 and 3, both in person.
	seed(5)
	var day1: Node = Session.new()
	root.add_child(day1)
	day1.start_day(_day1_config())
	day1.finish_intro(day1.generation)
	_check(day1.take_waiting_rule(day1.generation) == null, "Day 1: no opening rule")
	var announced: Array[int] = []
	for i in 6:
		var result: Dictionary = _serve(day1)
		if result.is_empty():
			break
		var id: String = day1.current_visit_id
		day1.complete_visit(id)
		var due: MartaRule = day1.take_due_rule(id)
		if due:
			announced.append(day1.served_count)
			_check(not day1.is_phone_rule(due), "Day 1 rules are in person")
			day1.activate_pending_rule(day1.generation, due)
			day1.finish_rule(day1.generation, due)
		else:
			day1.finish_interval(id)
	_check(announced == [1, 3], "Day 1 rules after 1 and 3 (got %s)" % [announced])
	day1.queue_free()
	return true


func _campaign_checks() -> bool:
	var state: Node = Campaign.new()
	state.record_day(1, {"atendidos": 6, "salvos": 0, "subsolo": 1, "desaparecidos": 0, "erros": 1, "advertencias": 0})
	state.record_day(2, {"atendidos": 10, "salvos": 1, "subsolo": 2, "desaparecidos": 1, "erros": 0, "advertencias": 2, "incerto": true})
	state.record_day(2, {"atendidos": 10, "salvos": 1, "subsolo": 2, "desaparecidos": 1, "erros": 0, "advertencias": 2, "incerto": true})
	var totals: Dictionary = state.totals()
	_check(totals["dias"] == 2 and totals["atendidos"] == 16 and totals["subsolo"] == 3, "Totals sum each day once")
	_check(totals["incerto"] == true, "Uncertain marker kept as a flag")
	state.set_choice(Campaign.GERALDO_D4, 999)
	_check(state.get_choice(Campaign.GERALDO_D4) == 999 and state.has_choice(Campaign.GERALDO_D4), "Choice stored")
	state.reset()
	_check(state.snapshots.is_empty() and state.choices.is_empty(), "Reset clears the campaign")
	state.restore_history([
		{"day": 1, "report": {"served": 6}, "story": {"lucas": {"destination": -1}}},
		{"day": 2, "report": {"missed_calls": 2, "refusals": 1},
			"story": {"lucas": {"decision": "refuse", "outcome": "left_alive"}}},
		{"day": 3, "story": {"choices": {"tiao_d3": -1.0}}},
		{"day": 4, "story": {"choices": {"geraldo_d4": 999.0}}},
	])
	_check(state.get_choice(Campaign.LUCAS_D2) == 999, "Restores explicit legacy refusal")
	_check(state.get_choice(Campaign.TIAO_D3) is int and state.get_choice(Campaign.TIAO_D3) == -1,
		"Normalizes an explicit Tião choice read from JSON")
	_check(state.get_choice(Campaign.GERALDO_D4) is int
		and state.get_choice(Campaign.GERALDO_D4) == 999, "Restores a recorded Geraldo choice")
	totals = state.totals()
	_check(totals.recusas == 1 and totals.chamadas_perdidas == 2,
		"Projects refusals and missed calls into totals")
	_check(not state.snapshots[2].has("incerto") and state.snapshots[1].size() == 1,
		"Missing legacy fields stay absent")
	var facts: Dictionary = state.facts_for_day(2)
	facts.lucas.outcome = "alterado"
	_check(state.facts_for_day(2).lucas.outcome == "left_alive",
		"Fact queries return independent copies")
	state.restore_history([{"day": 2, "story": {"choices": {"lucas_d2": 999.5}}}])
	_check(state.choices.is_empty() and state.facts_for_day(1).is_empty(),
		"Replacing history clears old choices and rejects an invalid code")
	state.free()
	return true


## The real days (no milestones) still use the old interval mode.
func _legacy_checks() -> bool:
	for number in [1, 2, 3]:
		var day: DayScheduleConfig = load("res://src/gameplay/schedules/day%d.tres" % number)
		_check(not day.usa_marcos(), "Day %d still on the interval mode" % number)
		var built: Dictionary = day.montar_dia()
		_check(not built.has("marcos"), "Day %d legacy result shape" % number)
	return true


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
