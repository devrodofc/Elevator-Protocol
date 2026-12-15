extends SceneTree
## F1 (plano de finalização, roteiro v4.1: G04 + G06) jogada na recepção 3D:
## - visitantes entram pela porta esquerda; recusados saem pela direita;
## - a Marta usa a cabine mais distante (Elevator03);
## - cada visitante que subiu em segurança volta pela cabine 2 (E2) e sai pela direita, inclusive no fim do dia;
## - quem sumiu não volta.
## Rodar SEMPRE com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_circulation_test.gd

const SCENE = "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const TEXTURE = preload("res://src/npcs/assets/npc_male_1/npc_male_1_frame_1.png")
const MAX_FRAMES: int = 60 * 420

var checks: int = 0
## Member, not a local: GDScript lambdas capture locals by value.
var safe_rides: int = 0
var returns_seen: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _config() -> DayScheduleConfig:
	var base: DayScheduleConfig = load("res://src/gameplay/schedules/day1.tres")
	var day: DayScheduleConfig = base.duplicate()
	var random := DayInteraction.new()
	random.modo = DayInteraction.Modo.ALEATORIO
	random.repeticoes = 5
	var fixed: DayInteraction = base.interacoes.back().duplicate()
	# Exercise an ordinary refusal at the last desk slot without the scripted closing trigger.
	fixed.visitante = base.pool_padrao.front()
	fixed.botoes_permitidos = PackedInt32Array([999])
	fixed.escolha_livre = true
	var interactions: Array[DayInteraction] = [random, fixed]
	day.interacoes = interactions
	day.marcos_regras = PackedInt32Array([1])
	day.marcos_telefone = PackedInt32Array()
	return day


func _run() -> void:
	_finished(await _cabins_scenario(), "independent cabins")
	_finished(await _scenario(), "F1_CIRCULATION")
	print("F1_CIRCULATION_RESULT checks=%d failures=%d safe=%d returns=%d" % [checks, failures, safe_rides, returns_seen])
	quit(1 if failures > 0 else 0)


func _cabins_scenario() -> bool:
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	scene.set_process(false)
	scene.story.set_process(false)
	scene.session.start_dispatch_preview(scene.session.schedule_config)
	scene.session.request_next_visit(scene.session.generation)
	var watch: Node = scene.watch
	var returns: Node = scene.returns
	var e1: Node = watch.cabin
	var e2: Node = returns.actor.cabin
	var e3: Node = scene.marta.cabin
	var unboarded_id: String = scene.session.current_visit_id
	var manifest: Array[String] = [unboarded_id]
	var reservation: int = e1.reserve(manifest)
	check(not scene.story.begin_ride(unboarded_id, 3, TEXTURE, reservation),
		"A reservation without an occupant cannot start a visit's ride")
	e1.board(reservation, unboarded_id)
	e1.open()
	check(not scene.story.begin_ride(unboarded_id, 3, TEXTURE, reservation)
		and watch.active_ride.is_empty(), "An occupied cabin with open doors has not begun its ride")
	e1.release(reservation)
	watch.start_ride(3, TEXTURE, "Primeiro visitante", false, false, false, {
		"visit_id": "first", "generation": scene.session.generation,
	})
	watch.finish_now()
	watch.start_ride(-1, TEXTURE, "Visitante resgatado", false, false, false, {
		"visit_id": "second", "generation": scene.session.generation,
	})
	for frame in 120:
		if watch.alarm_open:
			break
		await process_frame
	check(watch.press_alarm(), "A basement rescue can resolve as eligible")
	watch.finish_now()
	check(returns.pending.size() == 2 and returns.pending.back().effective_floor == 0,
		"The rescue returns from its actual floor")
	watch.start_ride(3, TEXTURE, "Turno anterior", false, false, false, {
		"visit_id": "stale", "generation": scene.session.generation - 1,
	})
	watch.finish_now()
	watch.start_ride(3, TEXTURE, "Não retorna", true, false, false, {
		"visit_id": "taken", "generation": scene.session.generation,
	})
	watch.finish_now()
	watch.start_ride(-1, TEXTURE, "Destino incerto", false, false, true, {
		"visit_id": "uncertain", "generation": scene.session.generation, "event": "lucas_d2",
		"story_character": "lucas",
	})
	watch.finish_now()
	watch.start_ride(2, TEXTURE, "Cancelado", false, false, false, {
		"visit_id": "cancelled", "generation": scene.session.generation,
	})
	watch.cancel()
	returns.on_boarding("cancelled")
	returns.on_boarding("first")
	check(returns.pending.size() == 2 and returns.active_return.is_empty(),
		"Stale, uncertain, taken and cancelled rides cannot return or release the waiting visits")
	watch.ride_resolved.emit(returns.pending[0])
	check(returns.pending.size() == 2, "Resending a result does not queue another return")

	var companion: Node = scene.story._lucas_actor()
	var side := Marker3D.new()
	scene.service_point.add_child(side)
	side.position = Vector3(1.4, 0.0, 0.0)
	var occupants: Array[String] = [companion.passenger_id, scene.marta.passenger_id]
	var operation: int = e3.reserve(occupants, false, true)
	# Stage the accompanied return from S explicitly. E3 starts at T on Day 1.
	scene.director._set_indicator("Elevator03", -1)
	scene.director.travel("Elevator03", 0, false, operation)
	watch.start_ride(6, TEXTURE, "Embarque", false, false, false, {
		"visit_id": "boarding", "generation": scene.session.generation,
	})
	returns.on_boarding("boarding")
	returns.on_boarding("boarding")
	check(e1.moving and e2.moving and e3.moving, "All three cabins can travel independently")
	check(e1.occupants == ["boarding"] and e2.occupants == ["first"] and e3.occupants == occupants,
		"Cabins track the occupants of their own operations")
	e3.open()
	check(e3.state == e3.State.CLOSED, "A traveling cabin keeps its doors closed")
	check(not await scene.story.godofredo.arrive_from_cabin(),
		"An actor outside the reservation cannot use E3")
	companion.arrive_from_cabin(null, null, side, false, operation)
	scene.marta.arrive_from_cabin(null, null, null, true, operation)
	var overlapped := false
	var return_ids: Array[String] = []
	var served: int = scene.session.served_count
	var counters: Array[int] = [scene.story.saved, scene.story.taken, scene.story.basement]
	for frame in 1500:
		await process_frame
		if companion.ground.visible and scene.marta.ground.visible:
			var distance: float = companion.ground.global_position.distance_to(
				scene.marta.ground.global_position
			)
			overlapped = overlapped or distance < 0.1
		if returns.actor.ground.visible:
			var id: String = returns.actor.ground.get_meta("visit_id")
			if id not in return_ids:
				return_ids.append(id)
		if e3.is_available() and returns.is_idle() and e1.is_available():
			break
	check(not overlapped and e3.is_available() and e3.occupants.is_empty(),
		"Accompanied arrival exits in sequence and releases E3")
	check(return_ids == ["first", "second"] and e2.is_available(),
		"Visits sharing artwork return exactly once and keep their occurrence IDs")
	var exit_position: Vector3 = scene._exit_door.departure_point().global_position
	check(returns.actor.ground.global_position.is_equal_approx(exit_position),
		"Returned visits leave through the right door")
	check(scene.session.served_count == served
		and counters == [scene.story.saved, scene.story.taken, scene.story.basement],
		"Returning through E2 does not count another service or ride outcome")

	var departure: int = e3.reserve(occupants)
	companion.leave_into_cabin(departure)
	scene.marta.leave_into_cabin(departure)
	for frame in 660:
		if e3.all_aboard(departure) and e3.state == e3.State.CLOSED:
			break
		await process_frame
	check(e3.occupants.size() == 2 and e3.state == e3.State.CLOSED,
		"The group can board in sequence and travel once the doors close")
	scene.director.travel("Elevator03", -1, false, departure)
	watch.start_ride(6, TEXTURE, "Interrompido", false, false, false, {"visit_id": "interrupted"})
	returns.on_boarding("interrupted")
	check(e1.moving and e2.moving and e3.moving, "All cabins are in use before shift cancellation")
	var e2_floor: int = e2.floor
	scene.cancel_preview()
	for frame in 90:
		await process_frame
	check(e1.is_available() and e2.is_available(false) and e3.is_available()
		and not e1.moving and not e2.moving and not e3.moving
		and e1.occupants.is_empty() and e2.occupants.is_empty() and e3.occupants.is_empty(),
		"Cancellation releases all cabins and stale movement cannot resume")
	check(e2.floor == e2_floor and returns.is_idle() and returns.active_return.is_empty()
		and returns.pending.is_empty(),
		"An interrupted return cannot move the cabin or restart the walk")
	scene.queue_free()
	await process_frame
	return true


func _scenario() -> bool:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	var campaign: Node = root.get_node("CampaignState")
	campaign.reset()
	Presenter.dia_em_andamento = _config()
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	check(scene.marta.cabin_name == "Elevator03", "Marta uses the farthest cabin (E3)")
	check(scene.returns != null and scene.returns.actor.cabin_name == "Elevator02", "Returns use cabin 2 (E2)")

	var returner_was_visible := false
	var entrances: Dictionary = {}
	var exit_x: Array[float] = []
	var confirmed: Dictionary = {}
	var resolved: Dictionary = {}
	var boarded: Array[String] = []
	var returned: Array[String] = []
	var waiting_ids: Array = scene.session.queue_data.map(func(entry: Dictionary):
		return entry.visit_id)
	var arrivals: Array[String] = []
	scene.visit_reached_service.connect(func(id: String): arrivals.append(id))
	scene.visit_departed.connect(func(id: String):
		if scene.watch.active_ride.get("visit_id") == id:
			boarded.append(id))
	scene.watch.ride_resolved.connect(func(result: Dictionary):
		var id: String = result.visit_id
		check(confirmed.has(id) and not resolved.has(id), "Each ride resolves one confirmed occurrence")
		var identity := [result.character_id, result.passenger, result.requested_floor,
			result.dispatched_floor]
		check(confirmed.get(id) == identity, "The ride carries that visit's identity and floors")
		check(result.cabin == &"Elevator01" and result.effective_floor == result.dispatched_floor,
			"A normal arrival reaches the selected floor in cabin 1")
		resolved[id] = true
		var outcome: String = result.outcome
		if outcome in ["arrived", "saved", "saved_basement"]:
			safe_rides += 1)
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene) or campaign.snapshots.has(1):
			break
		var stage: int = scene.stage
		for ground: Node3D in scene.waiting_line._actors:
			var id: String = ground.get_meta("visit_id")
			if ground.visible and not entrances.has(id):
				entrances[id] = ground.global_position.x
		if stage == scene.Stage.EXITING:
			exit_x.append(scene.actor.global_position.x)
		var returner_visible: bool = scene.returns.actor.ground.visible
		if returner_visible and not returner_was_visible:
			returns_seen += 1
			var id: String = scene.returns.active_return.visit_id
			var boarding_index := boarded.find(id)
			check(boarding_index >= 0 and id not in returned, "The returning occurrence boarded once")
			check(boarding_index < boarded.size() - 1 or stage == scene.Stage.CONCLUDING,
				"The previous visit waits for another actual boarding or the closing sequence")
			returned.append(id)
			var at: Vector3 = scene.returns.actor.ground.global_position
			check(at.x > 4.0, "Returning visitor appears at the cabin wall (x %.1f)" % at.x)
		returner_was_visible = returner_visible
		if scene.devices.ringing and frame % 30 == 0:
			scene.story._on_phone_clicked()
		if frame % 8 == 0:
			key(KEY_SPACE)
		var desk = scene.desk
		var session = scene.session
		if stage == scene.Stage.AT_SERVICE and desk._can_choose():
			var entry: Dictionary = scene.visit_entry
			var code: int = 999 if entry.get("escolha_livre", false) \
				else Validator.andar_esperado(entry.visitor, entry.dialogue, session.day_number, session.active_rules, entry)
			if code != Validator.DENY_ACTION:
				confirmed[session.current_visit_id] = [
					entry.visitor.id, entry.nome, entry.dialogue.andar_desejado, code,
				]
			desk.select_floor(code)
			desk.confirm_selection()
	check(campaign.snapshots.has(1), "Day finished")
	check(arrivals == waiting_ids, "E1 and E2 visits retain their preallocated IDs in service order")
	check(confirmed.size() == resolved.size(), "Each boarding resolves once. Refusals create no ride.")
	check(entrances.size() == 6 and entrances.values().all(func(x: float): return x < 0.0),
		"All 6 visitors came in by the left door")
	check(not exit_x.is_empty(), "A refused visitor walked out")
	if not exit_x.is_empty():
		check(exit_x.back() > 3.0, "Refused visitor left by the right door (x %.1f)" % exit_x.back())
	check(safe_rides >= 1, "At least one safe ride (%d)" % safe_rides)
	check(returns_seen == safe_rides, "One return through cabin 2 per safe ride (%d/%d)" % [returns_seen, safe_rides])
	if is_instance_valid(scene):
		check(scene.returns.is_idle() and scene.returns.pending.is_empty(), "Nobody left upstairs at the end of the day")
		scene.queue_free()
	Presenter.dia_em_andamento = null
	await process_frame
	return true


## godot-gdscript-headless-testing: a runtime error aborts only the scenario function, which then hands back
## its default (false/null). Counting that as a failure prevents a "failures=0" from a scenario cut halfway.
func _finished(result: Variant, label: String) -> void:
	if result != true:
		failures += 1
		push_error("Scenario did not finish (runtime error?): " + label)
