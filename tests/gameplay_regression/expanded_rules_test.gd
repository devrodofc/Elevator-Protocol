extends SceneTree

const SAMPLES := 300
const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const PhoneRule = preload("res://src/gameplay/scripts/phone_rule.gd")
const SCHEDULES := [
	preload("res://src/gameplay/schedules/campaign/campaign_day1.tres"),
	preload("res://src/gameplay/schedules/campaign/campaign_day2.tres"),
	preload("res://src/gameplay/schedules/day3.tres"),
	preload("res://src/gameplay/schedules/day4.tres"),
]

var checks := 0
var failures := 0
var visits := 0
var cases := 0
var boardings := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var session := ReceptionSession.new()
	root.add_child(session)
	for schedule: DayScheduleConfig in SCHEDULES:
		var frequencies := _frequencies(schedule)
		var seeds := RandomNumberGenerator.new()
		seeds.seed = 20000
		for sample in SAMPLES:
			seed(seeds.randi())
			session.start_day(schedule)
			_play(session, frequencies, "%d/%d" % [schedule.dia_numero, sample])
		_report(schedule, frequencies)
	for locale in ["en", "pt_BR"]:
		TranslationServer.set_locale(locale)
		for row: Array in Lines.NEW_RULES:
			for key: String in [row[3], row[4]]:
				_check((tr(key) == key) == (locale == "pt_BR"), "Translation for " + key)
	session.free()
	print(
		(
			"EXPANDED_RULES_RESULT checks=%d failures=%d visits=%d cases=%d rodolfo=%d"
			% [
				checks,
				failures,
				visits,
				cases,
				boardings,
			]
		)
	)
	quit(int(failures > 0))


func _frequencies(schedule: DayScheduleConfig) -> Dictionary:
	var frequencies: Dictionary = {}
	for rule in schedule.regras_marta:
		if rule.tem_efeito():
			frequencies[Vector2i(rule.andar_pedido, rule.andar_destino)] = 0
	for row: Array in Lines.NEW_RULES.slice(0, [6, 9, 12, 12][schedule.dia_numero - 1]):
		frequencies[Vector2i(row[1], row[2])] = 0
	return frequencies


func _play(session: ReceptionSession, frequencies: Dictionary, label: String) -> void:
	_check(session.agenda_error.is_empty(), label + ": " + session.agenda_error)
	if not session.agenda_error.is_empty():
		return
	var day := session.day_number
	var planned := session.rules_today.filter(
		func(rule: MartaRule) -> bool: return rule.tem_efeito()
	)
	_check(planned.size() == [2, 3, 2, 4][day - 1], label + ": number of announcements")
	var origins: Dictionary = {}
	for rule: MartaRule in planned:
		var route := Vector2i(rule.andar_pedido, rule.andar_destino)
		_check(
			frequencies.has(route) and not origins.has(route.x),
			label + ": eligible distinct origin"
		)
		frequencies[route] = frequencies.get(route, 0) + 1
		origins[route.x] = route.y
	for destination: int in origins.values():
		_check(not origins.has(destination), label + ": no chaining")

	var guard := PhoneRule.guarda("")
	session.add_extra_rule(guard)
	var validated_cases: Dictionary = {}
	var initial_trips := 0
	var generation := session.generation
	session.finish_intro(generation)
	for index in session.queue_data.size():
		var due := session.take_waiting_rule(generation)
		while due:
			_check(due not in session.active_rules, label + ": pending rule is inactive")
			_check(session.activate_pending_rule(generation, due), label + ": rule activated")
			_check(session.finish_rule(generation, due), label + ": rule finished")
			due = session.take_waiting_rule(generation)
		_check(
			(
				(
					session
					. active_rules
					. filter(func(rule: MartaRule) -> bool: return rule.tem_efeito())
					. size()
				)
				== _announced_at(day, index)
			),
			label + ": rule timing"
		)
		var entry := session.request_next_visit(generation)
		var requested: int = entry.dialogue.andar_desejado
		var nominal: Array = [guard]
		if day == 4 and index in [2, 5, 10]:
			var authorization := PhoneRule.convidado(guard, entry.nome, "", -1)
			session.add_extra_rule(authorization)
			nominal.append(authorization)
		var expected := RuleValidator.andar_esperado(
			entry.visitor, entry.dialogue, day, nominal, entry
		)
		for rule in session.active_rules:
			if rule.tem_efeito() and rule.andar_pedido == requested:
				expected = rule.andar_destino
				if entry.get("caso_regra", false):
					validated_cases[rule] = true
		if day == 2 and index < 4 and expected >= 1 and expected <= 6:
			initial_trips += 1
		if day == 3 and index == 3:
			_check(
				entry.nome == "Rodolfo" and expected in [1, 2, 3, 4, 5], label + ": Rodolfo boards"
			)
			boardings += int(expected in [1, 2, 3, 4, 5])
		if entry.get("escolha_livre", false):
			expected = entry.botoes[0]
		var visit_id := session.current_visit_id
		session.service_reached(visit_id)
		var decision := session.submit_decision(visit_id, expected)
		_check(
			decision.get("correct", false), label + ": correct dispatch at visit %d" % (index + 1)
		)
		if not decision.get("correct", false):
			return
		visits += 1
		session.complete_visit(visit_id)
		session.finish_interval(visit_id)
	if day == 2:
		_check(initial_trips >= 3, label + ": opening sabotage has three eligible trips")
	_check(session.wrong_dispatches == 0, label + ": perfect shift")
	_check(validated_cases.size() == planned.size(), label + ": one later case per rule")
	cases += validated_cases.size()


func _announced_at(day: int, served: int) -> int:
	var marks: Array = [[1, 3], [0, 0, 6], [2, 6], [0, 0, 4, 8]][day - 1]
	return marks.filter(func(mark: int) -> bool: return mark <= served).size()


func _report(schedule: DayScheduleConfig, frequencies: Dictionary) -> void:
	var day := schedule.dia_numero
	var count := schedule.marcos_regras.size()
	var average := float(SAMPLES * count) / frequencies.size()
	var chi_squared := 0.0
	for route: Vector2i in frequencies:
		var observed: int = frequencies[route]
		_check(observed > 0, "Day %d: eligible route %s appeared" % [day, route])
		chi_squared += pow(observed - average, 2) / average
		print("RULE_FREQ day=%d route=%d:%d count=%d" % [day, route.x, route.y, observed])
	if day <= 3:
		var tickets: Array = DayScheduleConfig.COMBINACOES_EQUILIBRADAS[day]
		var appearances: Dictionary = {}
		for ticket: Array in tickets:
			for position: int in ticket:
				appearances[position] = appearances.get(position, 0) + 1
		_check(
			(
				appearances.size() == frequencies.size()
				and appearances.values().all(func(n: int) -> bool: return n == count)
			),
			"Day %d: equal probability of inclusion" % day
		)
		_check(chi_squared < 35, "Day %d: sample deviation from equal frequencies" % day)
	print(
		(
			"RULE_SAMPLE day=%d seeds=%d expected_equal=%.2f chi_square=%.4f"
			% [
				day,
				SAMPLES,
				average,
				chi_squared,
			]
		)
	)


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		if failures <= 24:
			push_error(message)
