class_name ReceptionSession
extends Node
## Autoridade de dados do atendimento. A apresentação informa os marcos, sem atores aqui.

enum State { IDLE, INTRO, READY, ARRIVING, SERVING, RESOLVED, INTERVAL, RULE, CONCLUDING, FAILED, TRANSITION, CLOSED }

var _schedule: DayScheduleConfig
var _queue: Array[Dictionary] = []
var _entry: Dictionary = {}
var _active_rules: Array[MartaRule] = []
var _rules: Array[MartaRule] = []
var _pending_rule: MartaRule
var _rule_activated: bool = false
## Modo de marcos (roteiro v4.1): atendimentos concluídos no anúncio de cada regra, alinhado com _rules.
var _rule_marcos: Array[int] = []
## Regra -> fala de lore (MartaRule sem efeito) que a acompanha.
var _complements: Dictionary = {}
## Estado para onde a sessão volta quando a regra termina (READY, ou INTRO nas regras de abertura).
var _rule_return: State = State.READY
## Opt-in for the final 3D game; legacy presentations keep immediate failure.
var allow_wrong_dispatches: bool = false
var wrong_dispatches: int = 0
var agenda_error: String = ""
var _served: int = 0
var _next_rule: int = 0
var _state: State = State.IDLE
var _generation: int = 0
var _visit_serial: int = 0
var _visit_id: String = ""
var _started_names: Dictionary = {}
var _arrival_preview: bool = false
var _service_preview: bool = false
var _dispatch_preview: bool = false

var schedule_config: DayScheduleConfig:
	get: return _schedule
var day_number: int:
	get: return _schedule.dia_numero if _schedule else 1
var generation: int:
	get: return _generation
var state: State:
	get: return _state
var current_visit_id: String:
	get: return _visit_id
var current_entry: Dictionary:
	get: return _visit_view(_entry)
## Coleções de consulta: não permitem que a apresentação retire visitas ou ative regras.
## Cada visita em espera já tem visit_id. Os Resources autorais continuam compartilhados.
var queue_data: Array[Dictionary]:
	get:
		var view: Array[Dictionary] = _queue.duplicate()
		for index in view.size():
			view[index] = _visit_view(view[index])
		view.make_read_only()
		return view
var active_rules: Array[MartaRule]:
	get:
		var view: Array[MartaRule] = _active_rules.duplicate()
		view.make_read_only()
		return view
var rules_today: Array[MartaRule]:
	get:
		var view: Array[MartaRule] = _rules.duplicate()
		view.make_read_only()
		return view
var pending_rule: MartaRule:
	get: return _pending_rule
var served_count: int:
	get: return _served
var next_rule_index: int:
	get: return _next_rule
var is_processing_decision: bool:
	get: return _state in [State.RESOLVED, State.FAILED]
var is_arrival_preview: bool:
	get: return _arrival_preview


## Uma chamada a montar_dia por início/reinício; nenhum sorteio durante o atendimento.
func start_day(config: DayScheduleConfig) -> void:
	_generation += 1
	_arrival_preview = false
	_service_preview = false
	_dispatch_preview = false
	_schedule = config
	_queue.clear()
	_entry = {}
	_entry.make_read_only()
	_active_rules.clear()
	_rules.clear()
	_pending_rule = null
	_rule_activated = false
	_rule_marcos.clear()
	_complements.clear()
	_rule_return = State.READY
	_served = 0
	wrong_dispatches = 0
	_next_rule = 0
	_visit_id = ""
	_started_names.clear()
	agenda_error = ""
	if config:
		var day: Dictionary = config.montar_dia()
		agenda_error = day.get("agenda_error", "")
		if not agenda_error.is_empty():
			_state = State.FAILED
			return
		for generated: Dictionary in day["fila"]:
			# Copia somente os containers, mantendo identidade dos Resources autorais.
			var snapshot: Dictionary = generated.duplicate(true)
			_visit_serial += 1
			snapshot["visit_id"] = "%d:%d:%d" % [get_instance_id(), _generation, _visit_serial]
			snapshot.make_read_only()
			_queue.append(snapshot)
		_rules.assign(day["regras"])
		_rule_marcos.assign(day.get("marcos", []))
		var complements: Array = day.get("complementos", [])
		for k in mini(complements.size(), _rules.size()):
			if complements[k] != null:
				_complements[_rules[k]] = complements[k]
	_state = State.INTRO


## Somente o teste de chegada I2: não representa uma introdução narrativa concluída.
## Usa a agenda real, permite uma ocorrência e bloqueia decisões nesta prévia.
func start_arrival_preview(config: DayScheduleConfig) -> void:
	start_day(config)
	if not agenda_error.is_empty():
		return
	_arrival_preview = true
	_state = State.READY


## I3: one real decision without inventing Marta's introduction or completing a visit.
func start_service_preview(config: DayScheduleConfig) -> void:
	start_day(config)
	if not agenda_error.is_empty():
		return
	_service_preview = true
	_state = State.READY


## I4: visitas em série com saída física, ainda sem Marta: nenhuma regra é anunciada ou ativada.
func start_dispatch_preview(config: DayScheduleConfig) -> void:
	start_day(config)
	if not agenda_error.is_empty():
		return
	_dispatch_preview = true
	_state = State.READY


func finish_intro(expected_generation: int) -> bool:
	if expected_generation != _generation or _state != State.INTRO:
		return false
	_state = State.READY
	return true


## Só READY consome a fila. INTERVAL preserva a cadência original, independente da saída física.
func request_next_visit(expected_generation: int) -> Dictionary:
	if expected_generation != _generation or _state != State.READY:
		return {}
	if (_arrival_preview or _service_preview) and not _visit_id.is_empty():
		return {}
	if _queue.is_empty():
		_state = State.CONCLUDING
		return {}
	_entry = _queue.pop_front()
	_started_names[_entry["nome"]] = true
	_visit_id = _entry["visit_id"]
	_state = State.ARRIVING
	return current_entry


func service_reached(visit_id: String) -> bool:
	if not _matches(visit_id, State.ARRIVING):
		return false
	_state = State.SERVING
	return true


## {} significa comando rejeitado, distinto de uma decisão aceita e incorreta.
func submit_decision(visit_id: String, floor_code: int) -> Dictionary:
	if _arrival_preview or not _matches(visit_id, State.SERVING) or floor_code not in [1, 2, 3, 4, 5, 6, -1, RuleValidator.DENY_ACTION]:
		return {}
	# Visita roteirizada: botão fora dos permitidos é rejeitado (não conta como erro).
	if not is_choice_allowed(floor_code):
		return {}
	var visitor: VisitorData = _entry["visitor"]
	var dialogue: NPCDialogue = _entry.get("dialogue")
	var free_choice: bool = _entry.get("escolha_livre", false)
	var correct: bool = free_choice or RuleValidator.validar_decisao(visitor, dialogue, floor_code, day_number, _active_rules, _entry)
	var tolerated := false
	# A wrong refusal counts like a wrong floor: only the third error (of either kind) fails the day.
	if allow_wrong_dispatches and not correct:
		wrong_dispatches += 1
		tolerated = wrong_dispatches < 3
	_state = State.RESOLVED if correct or tolerated else State.FAILED
	var result := {"visit_id": visit_id, "floor_code": floor_code, "correct": correct}
	if free_choice:
		result["escolha"] = floor_code
	return result


## Botão habilitado para a visita atual (visitas fixas podem limitar: ex. só S, ou S e X).
func is_choice_allowed(floor_code: int) -> bool:
	# Day 3 (roteiro D3-04): Rodolfo must board with Boris, so refusing him is not an option.
	if floor_code == RuleValidator.DENY_ACTION and day_number == 3 and _entry.has("visitor") \
			and (_entry["visitor"] as VisitorData).id == "rodolfo":
		return false
	var allowed: Array = Array(_entry.get("botoes", PackedInt32Array()))
	# Campaign day 1 (roteiro v4.1): S is only enabled when a scripted visit lists it (Lucas).
	if floor_code == -1 and day_number == 1 and _schedule and _schedule.usa_marcos():
		return allowed.has(-1)
	return allowed.is_empty() or allowed.has(floor_code)


## Contabiliza uma vez, no mesmo marco em que o manager original liberava o atendimento.
func complete_visit(visit_id: String) -> bool:
	if _service_preview or not _matches(visit_id, State.RESOLVED):
		return false
	_entry = {}
	_entry.make_read_only()
	_served += 1
	_state = State.INTERVAL
	return true


func take_due_rule(visit_id: String) -> MartaRule:
	if _dispatch_preview or not _matches(visit_id, State.INTERVAL) or _schedule == null or _queue.is_empty():
		return null
	if _schedule.usa_marcos():
		return _reserve_rule_if_due(State.READY)
	var interval: int = _schedule.intervalo_regras
	if interval <= 0 or _served % interval != 0 or _next_rule >= _rules.size():
		return null
	return _reserve_rule(State.READY)


## Modo de marcos: regra devida fora do intervalo pós-visita — na abertura (INTRO, marco 0) ou outra
## regra no mesmo marco logo depois da anterior (READY). Ao terminar, a sessão volta ao mesmo estado.
func take_waiting_rule(expected_generation: int) -> MartaRule:
	if expected_generation != _generation or _dispatch_preview or _schedule == null or not _schedule.usa_marcos():
		return null
	if _state not in [State.INTRO, State.READY] or _queue.is_empty():
		return null
	return _reserve_rule_if_due(_state)


func _reserve_rule_if_due(return_state: State) -> MartaRule:
	if _next_rule >= _rules.size() or _next_rule >= _rule_marcos.size() or _rule_marcos[_next_rule] != _served:
		return null
	return _reserve_rule(return_state)


func _reserve_rule(return_state: State) -> MartaRule:
	_pending_rule = _rules[_next_rule]
	_next_rule += 1
	_rule_activated = false
	_rule_return = return_state
	_state = State.RULE
	return _pending_rule


## A regra chega por telefone (marcos_telefone da agenda), não com a Marta no balcão.
func is_phone_rule(rule: MartaRule) -> bool:
	var k: int = _rules.find(rule)
	return _schedule != null and k != -1 and k < _rule_marcos.size() and _schedule.marcos_telefone.has(_rule_marcos[k])


## Fala de lore sorteada para acompanhar a regra, ou null.
func complement_for(rule: MartaRule) -> MartaRule:
	return _complements.get(rule)


## A apresentação chama somente após o último avanço da fala de Marta.
func activate_pending_rule(expected_generation: int, rule: MartaRule) -> bool:
	if expected_generation != _generation or _state != State.RULE or rule != _pending_rule or _rule_activated:
		return false
	_active_rules.append(rule)
	_rule_activated = true
	return true


func finish_rule(expected_generation: int, rule: MartaRule) -> bool:
	if expected_generation != _generation or _state != State.RULE or rule != _pending_rule or not _rule_activated:
		return false
	_pending_rule = null
	_state = _rule_return
	_rule_return = State.READY
	return true


func finish_interval(visit_id: String) -> bool:
	if not _matches(visit_id, State.INTERVAL):
		return false
	_state = State.READY
	return true


## Recepção 3D: regra que não vem da agenda (ligação do Godofredo/Marta). Vale a partir de agora,
## como as regras da Marta, e aparece na prancheta. Não muda fila, contagem nem estado.
func add_extra_rule(rule: MartaRule) -> void:
	if rule == null or _state in [State.TRANSITION, State.CLOSED]:
		return
	if _active_rules.has(rule) or _rules.has(rule):
		return
	if rule.tem_efeito():
		for existing: MartaRule in _rules + _active_rules:
			if existing.tem_efeito() and existing.andar_pedido == rule.andar_pedido:
				return
	_active_rules.append(rule)


func has_started_visit_named(display_name: String) -> bool:
	return _started_names.has(display_name)


## Um Dictionary somente leitura ainda expõe o PackedInt32Array por referência.
func _visit_view(entry: Dictionary) -> Dictionary:
	if not entry.has("botoes"):
		return entry
	var view := entry.duplicate()
	var buttons: PackedInt32Array = entry["botoes"]
	view["botoes"] = buttons.duplicate()
	view.make_read_only()
	return view


## Troca apenas a fala de uma visita comum futura (index 0 = a próxima).
## A autorização do telefone preserva a identidade e os casos de regra reservados.
func override_upcoming(index: int, changes: Dictionary) -> bool:
	if index < 0 or index >= _queue.size() or _state in [State.TRANSITION, State.CLOSED]:
		return false
	var original: Dictionary = _queue[index]
	if original.get("fixo", false) or original.get("caso_regra", false) \
			or original.get("viagem_inicial_reservada", false):
		return false
	if changes.size() != 1 or not changes.get("dialogue") is NPCDialogue:
		return false
	var entry: Dictionary = original.duplicate()
	entry["dialogue"] = changes["dialogue"]
	entry.make_read_only()
	_queue[index] = entry
	return true


func has_next_day() -> bool:
	return _schedule != null and (_schedule.proximo_dia != null or not _schedule.cena_final.is_empty())


## Invalida inclusive continuações assíncronas que já capturaram a geração anterior.
func begin_transition() -> void:
	if _state in [State.TRANSITION, State.CLOSED]:
		return
	_generation += 1
	_state = State.TRANSITION


func close() -> void:
	if _state == State.CLOSED:
		return
	_generation += 1
	_state = State.CLOSED


func _matches(visit_id: String, expected_state: State) -> bool:
	return not visit_id.is_empty() and visit_id == _visit_id and _state == expected_state


func _exit_tree() -> void:
	close()
