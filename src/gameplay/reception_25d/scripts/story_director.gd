extends Node
## Story of the 3D game. The text lives in story_lines.gd; this node runs it.
## Godofredo authorizes individual guests to go to the sixth floor.
## Missing his call adds a warning.
## Every boarding is watched on the desk monitor. The alarm can stop a sabotaged ride.
## - WARNINGS: 3 = fired (the day restarts, Marta "fixed it").

## Every call ends here: answered (lines shown) or missed (timed out).
signal call_finished(answered: bool)

const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const PhoneRule = preload("res://src/gameplay/scripts/phone_rule.gd")
const MartaActorScript = preload("res://src/gameplay/reception_25d/scripts/marta_actor.gd")
const Director = preload("res://src/gameplay/reception_25d/scripts/horror_director.gd")
const PaperSprite = preload("res://src/gameplay/reception_25d/scripts/test_sprite.gd")
const BORIS_PAPER = preload("res://src/npcs/assets/boris/paper_animation.tres")
const GODOFREDO_SPRITE = preload("res://src/npcs/assets/manfredo/manfredo_diretor.png")
const LUCAS_SPRITE = preload("res://src/npcs/assets/lucas/lucas_entregrador.png")
const RING_TIMEOUT: float = 22.0
const MAX_WARNINGS: int = 3
## Elevator rides taken over per day; the day-2 visit of Godofredo happens after this many services.
## Roteiro v4.1: none on day 1 (nobody but Lucas goes down that day).
const TAKEOVERS := {1: 0, 2: 2, 3: 3, 4: 3}
# D5-FINAL: limite de dias estendido de 3 para 5 (antes: clampi(day_number, 1, 3)).
const LAST_DAY := 5
## Day 2 (roteiro v4.1): Godofredo's confrontation comes after this many services AND after the first sabotage.
const DAY2_VISIT_AT: int = 4
const LUCAS := "res://src/npcs/resources/birdTest.tres"
const TIAO := "res://src/npcs/resources/Day3/tiao.tres"
const TIAO_WALK = preload("res://src/npcs/assets/tiao/paper_animation.tres")
const TIAO_SWEEP = preload("res://src/npcs/assets/tiao/states/sweeping/paper_animation.tres")
const GERALDO_PAPER = preload("res://src/npcs/assets/geraldo/civilian/paper_animation.tres")
const NPC_ART := "res://src/npcs/assets/"

var presentation: Node2D
var day: int = 1
var guard: Resource
var godofredo: MartaActorScript
var boris: MartaActorScript
var tiao: MartaActorScript
var _boris_post: Marker3D
var warnings: int = 0
var saved: int = 0
var taken: int = 0
var basement: int = 0
var missed: int = 0
## Call ringing or in progress: {caller, lines, kind}.
var call: Dictionary = {}
var call_active: bool = false
var _calls: Array = []
var _ring_time: float = 0.0
var _beat_done: bool = false
var _takeovers_left: int = 0
var _refusals := 0
var _outcomes: Dictionary = {}
var _choices: Dictionary = {}
var _basement_visitors: Array[Dictionary] = []
var _marta_comments: Array[String] = []
var _pending_reaction: Dictionary = {}
var _reactions: int = 0
var _taken_comments: int = 0
var _fired: bool = false
## Day 1: Lucas went down; the day ends with Marta bringing him back (run_custom_ending).
var _lucas_down: bool = false
## Day 2: Lucas was sent away (X); the day ends with Marta's complaint instead of the bloody scene.
var _lucas_refused: bool = false
var _lucas_down_d2: bool = false
## Day 2: a ride was taken over (sabotage) / the alarm stopped it. The confrontation waits for the first one.
var _sabotaged: bool = false
var _sabotage_alarmed: bool = false
var _rng := RandomNumberGenerator.new()
## Lore calls and the day-2 visit already heard on this day ({"day": n, keys...}): a retry does not repeat them.
## Guest calls always come back (they give the names the rules need).
static var heard: Dictionary = {}


func setup(owner_scene: Node2D) -> void:
	presentation = owner_scene
	day = clampi(presentation.session.day_number, 1, LAST_DAY)
	_rng.randomize()
	_apply_texts()
	_takeovers_left = TAKEOVERS.get(day, 0)
	_calls = (Lines.CALLS.get(day, []) as Array).duplicate(true)
	if heard.get("day", 0) != day:
		heard = {"day": day}
	godofredo = MartaActorScript.new()
	godofredo.name = "Godofredo"
	godofredo.cabin_name = presentation.story_cabin
	godofredo.default_sprite = GODOFREDO_SPRITE
	presentation.add_child(godofredo)
	godofredo.setup(presentation)
	if day in [3, 4]:
		var positions := presentation.get_node("RoomViewport/Room/VisitorPositions") as Node3D
		# Leave the rear crossing in front of the post and the door approaches to either side.
		_boris_post = _marker(positions, "BorisPost", Vector3(-1.65, 0.0, -10.75))
		boris = MartaActorScript.new()
		boris.name = "Boris"
		boris.character_id = "boris"
		boris.cabin_name = "Elevator03"
		boris.default_sprite = BORIS_PAPER.base_texture
		presentation.add_child(boris)
		boris.setup(presentation)
		boris.ground.name = "BorisGround"
		var sprite := boris.sprite as PaperSprite
		sprite.paper_animations = [BORIS_PAPER]
		sprite.apply_visit_texture(boris.default_sprite)
	if day == 4:
		var visitor_sprite := presentation.visual as PaperSprite
		visitor_sprite.paper_animations = visitor_sprite.paper_animations.duplicate()
		visitor_sprite.paper_animations.append(GERALDO_PAPER)
		_start_cleaner(presentation.session.generation)
	var devices = presentation.devices
	devices.phone_clicked.connect(_on_phone_clicked)
	devices.alarm_clicked.connect(_on_alarm_clicked)
	presentation.watch.ride_resolved.connect(_on_ride_resolved)
	# Days 2 and 3: the 6th-floor rule is already in the book when the shift starts.
	if day >= 2:
		_add_guard()


## The day's messages and Marta's rule lines come from story_lines.gd (in memory only: nothing is saved).
func _apply_texts() -> void:
	var schedule: DayScheduleConfig = presentation.session.schedule_config
	var messages: Dictionary = Lines.DAY_MESSAGES.get(day, {})
	if not messages.is_empty():
		schedule.mensagem_inicio = messages["inicio"]
		schedule.mensagem_fim = messages["fim"]
		schedule.mensagem_falha = messages["falha"]
	var rules: Array = []
	rules.append_array(schedule.regras_marta)
	rules.append_array(schedule.regras_obrigatorias)
	for rule in rules:
		if rule == null:
			continue
		var original: String = rule.get_meta("texto_original", rule.texto_prancheta)
		if not Lines.RULES.has(original):
			continue
		rule.set_meta("texto_original", original)
		var text: Array = Lines.RULES[original]
		rule.fala = text[0]
		if not str(text[1]).is_empty():
			rule.texto_prancheta = text[1]


func _start_cleaner(generation: int) -> void:
	var positions := presentation.get_node("RoomViewport/Room/VisitorPositions") as Node3D
	# Between the left circulation lane and the seating, away from the queue and elevator approaches.
	var points: Array[Marker3D] = [
		_marker(positions, "TiaoSweepFront", Vector3(-3.55, 0.0, -2.9)),
		_marker(positions, "TiaoSweepRear", Vector3(-3.55, 0.0, -7.1)),
	]
	tiao = MartaActorScript.new()
	tiao.name = "TiaoCleaner"
	tiao.character_id = "tiao"
	tiao.default_sprite = TIAO_WALK.base_texture
	presentation.add_child(tiao)
	tiao.setup(presentation)
	tiao.ground.name = "TiaoCleanerGround"
	tiao.movement.movement_speed *= 0.55
	tiao.movement.reset_at(points[0])
	tiao.ground.show()
	var sprite := tiao.sprite as PaperSprite
	sprite.paper_animations = [TIAO_WALK]
	sprite.apply_visit_texture(tiao.default_sprite)
	var index := 0
	while _cleaner_active(generation):
		tiao.orientation.face_when_idle(tiao.orientation.camera)
		for frame in 16:
			var back := sprite.facing_camera(tiao.orientation.camera) < 0.0
			sprite.set_special_texture(TIAO_SWEEP.frame(back, frame % 4).texture)
			if not await _pause(0.2, generation) or not _cleaner_active(generation):
				return
		sprite.clear_special_texture()
		index = 1 - index
		if not await tiao.walk_to(points[index]):
			return


func _cleaner_active(generation: int) -> bool:
	return presentation._still(generation) and presentation.stage not in [
		presentation.Stage.FAILING, presentation.Stage.CONCLUDING, presentation.Stage.LEAVING_SCENE,
	]


func _add_guard() -> void:
	if guard:
		return
	var restriction := (
		tr("6º andar: negar acesso sem autorização.") if day == 4
		else tr("6º andar: só sobe quem o Godofredo ligar avisando. Os outros: negar.")
	)
	guard = PhoneRule.guarda(restriction)
	presentation.session.add_extra_rule(guard)


# --- intro --------------------------------------------------------------------------------------

## Before Marta's opening speech (nothing since roteiro v4.1: on day 1 Godofredo comes after her).
func intro_before_marta(generation: int) -> bool:
	if day != 4:
		return true
	if not await boris.arrive_from_cabin(null, null, _boris_post) or not presentation._still(generation):
		return false
	boris.orientation.face_when_idle(boris.orientation.camera)
	return true


## Roteiro v4.1 (D1-00A): after Marta leaves, Godofredo comes down from the 6th floor and sets his rules.
func intro_after_marta(generation: int) -> bool:
	if day == 3:
		return await _introduce_boris(generation)
	if day == 2 and not _calls.is_empty() and _calls.front()["at"] == 0:
		_ring(_calls.pop_front())
		while presentation._still(generation) and not call.is_empty():
			await get_tree().process_frame
		return presentation._still(generation)
	if day != 1:
		return true
	if not await godofredo.arrive_from_cabin(null, null, null, true, 0, 6):
		return false
	for i in Lines.GODOFREDO_INTRO_DAY1.size():
		if i == Lines.GODOFREDO_ALARM_LINE:
			godofredo.orientation.face_when_idle(presentation.devices.alarm)
		if not await godofredo.speak("Godofredo", Lines.GODOFREDO_INTRO_DAY1[i]):
			return false
		if i == Lines.GODOFREDO_ALARM_LINE:
			godofredo.orientation.face_when_idle(godofredo.orientation.camera)
		if i == Lines.GODOFREDO_RULE_LINE:
			_add_guard()
			presentation.desk.cue_book()
	if not presentation._still(generation):
		return false
	return await godofredo.leave_into_cabin(0, 6)


func _introduce_boris(generation: int) -> bool:
	if not await boris.arrive_from_cabin() or not presentation._still(generation):
		return false
	if not await boris.speak("Boris", Lines.BORIS_INTRO) or not presentation._still(generation):
		return false
	if not presentation.begin_rear_passage(boris.ground):
		return false
	var arrived := await boris.walk_to(_boris_post)
	presentation.end_rear_passage(boris.ground)
	if not arrived or not presentation._still(generation):
		return false
	boris.orientation.face_when_idle(boris.orientation.camera)
	return true


func restore_boris_post() -> void:
	boris.movement.reset_at(_boris_post)
	boris.ground.show()
	boris.orientation.face_when_idle(boris.orientation.camera)


func descend_with_rodolfo(visit_id: String, texture: Texture2D, operation: int, generation: int) -> bool:
	await presentation.watch.start_ride(-1, texture, "Rodolfo", false, false, true, {
		"visit_id": visit_id,
		"story_character": "rodolfo",
		"generation": generation,
		"event": "rodolfo_d3",
	}, operation, boris.cabin, boris.default_sprite)
	return presentation._still(generation) and _outcomes.has("rodolfo")


func finish_tiao_trip(visit_id: String, texture: Texture2D, operation: int, generation: int) -> bool:
	await presentation.watch.start_ride(-1, texture, "Seu Tião", false, true, true, {
		"visit_id": visit_id, "generation": generation, "event": "tiao_d3",
	}, operation, boris.cabin, boris.default_sprite)
	if not presentation._still(generation) or not _outcomes.has("tiao"):
		return false
	var line: String = Lines.DAY3_TIAO_CALL[_choices["tiao_d3"]]
	if not await deliver_essential_call("Marta", [line], generation, "tiao_reaction"):
		return false
	_outcomes["tiao"]["marta_reaction"] = "obedience" if _choices["tiao_d3"] == -1 else "disobedience"
	Audio.fade_out_music()
	await presentation.watch.start_ride(6, boris.default_sprite, "Boris", false, false, true, {
		"visit_id": boris.passenger_id, "generation": generation, "event": "boris_d3",
	}, operation, boris.cabin)
	return presentation._still(generation) and _outcomes.has("boris")


func run_rodolfo_confrontation(generation: int) -> bool:
	if not await _return_boris_to_post(generation):
		return false
	if not await godofredo.arrive_from_cabin(null, null, null, true, 0, 6) \
			or not presentation._still(generation):
		return false
	for line in Lines.DAY3_GODOFREDO_INTRO:
		if not await godofredo.speak("Godofredo", line) or not presentation._still(generation):
			return false

	var positions := presentation.get_node("RoomViewport/Room/VisitorPositions") as Node3D
	var left := _marker(positions, "BorisSide", Vector3(-1.35, 0.0, -1.9))
	var right := _marker(positions, "GodofredoSide", Vector3(1.35, 0.0, -1.9))
	var diagonal := _marker(positions, "ArgumentFacing", Vector3(0.0, 0.0, -0.55))
	boris.walk_to(left)
	if not await _sidestep_godofredo(right, diagonal, generation):
		return false
	while boris.busy and presentation._still(generation):
		await get_tree().process_frame
	if not presentation._still(generation):
		return false
	boris.orientation.face_when_idle(diagonal)
	if not await _pause(0.3, generation):
		return false
	if not await boris.speak("Boris", Lines.DAY3_BORIS_ORDER) or not presentation._still(generation):
		return false
	if not await godofredo.speak("Godofredo", Lines.DAY3_GODOFREDO_REPLY) \
			or not presentation._still(generation):
		return false
	if not await godofredo.leave_into_cabin(0, 6) or not presentation._still(generation):
		return false
	boris.orientation.face_when_idle(boris.orientation.camera)
	if not await _pause(0.5, generation):
		return false
	return await _return_boris_to_post(generation)


func _return_boris_to_post(generation: int) -> bool:
	while presentation._still(generation) and not presentation.begin_rear_passage(boris.ground):
		await get_tree().process_frame
	if not presentation._still(generation):
		return false
	var arrived := await boris.walk_to(_boris_post)
	presentation.end_rear_passage(boris.ground)
	if not arrived or not presentation._still(generation):
		return false
	boris.orientation.face_when_idle(boris.orientation.camera)
	return await _pause(1.0, generation)


## Roteiro v4.1: what Marta says before and after the rule of this announcement (0-based, in order).
func rule_talk(index: int) -> Dictionary:
	var talks: Array = Lines.RULE_TALK.get(day, [])
	return talks[index] if index >= 0 and index < talks.size() else {}


## Marta's lines before her day message.
func marta_intro_lines() -> Array:
	if day == 4:
		return Lines.DAY4_INTRO.duplicate()
	return (Lines.MARTA_INTRO.get(day, []) as Array).duplicate()


func marta_intro_after() -> Array:
	if day == 4:
		var choice: int = int(CampaignState.get_choice("tiao_d3", -1))
		return [Lines.DAY4_TIAO.get(choice, Lines.DAY4_TIAO[-1])]
	return []


## Retry after a failure: the 6th-floor rule is back in the book; what was already heard is skipped.
func on_retry() -> void:
	_add_guard()
	var left: Array = []
	for planned in _calls:
		if planned.get("kind") == "guest" or not heard.has(_call_key(planned)):
			left.append(planned)
	_calls = left
	_beat_done = heard.has("beat")
	if _beat_done and day == 2:
		_add_lucas_note()


func fired_lines() -> Array:
	return (Lines.FIRED.get(3 if day == 4 else day, []) as Array).duplicate()


# --- day 2 visit ----------------------------------------------------------------------------------

## D2-06: a real sabotage is required and the counter pauses after visit four.
func has_pending_beat() -> bool:
	if day != 2 or _beat_done or _fired:
		return false
	var session = presentation.session
	return session.served_count == DAY2_VISIT_AT and _sabotaged


## Godofredo comes down to complain; Marta comes up, they argue across the counter, he leaves, and she gives
## the instruction about the delivery (Lucas) before going back down.
func run_beat(generation: int) -> bool:
	var p = presentation
	var desk = p.desk
	var director = p.director
	var marta = p.marta
	desk.set_marta_present(true)
	# Any ride still running (the sabotage itself) ends before the scene.
	while (p.watch.riding or call_active) and p._still(generation):
		await get_tree().process_frame
	if not p._still(generation) or not await godofredo.arrive_from_cabin():
		return false
	_beat_done = true
	heard["beat"] = true
	for line in (Lines.DAY2_GODOFREDO_ALARM if _sabotage_alarmed else Lines.DAY2_GODOFREDO_NO_ALARM):
		if not await godofredo.speak("Godofredo", line):
			return false
	var positions: Node3D = p.get_node("RoomViewport/Room/VisitorPositions")
	for step in Lines.DAY2_VISIT:
		match step[0]:
			"G":
				if not await godofredo.speak("Godofredo", step[1]):
					return false
			"M":
				if not await marta.speak("Marta", step[1]):
					return false
			"marta_chega":
				# Godofredo to the left of the counter, Marta to the right, both diagonal (seen from the desk).
				var left := _marker(positions, "GodofredoSide", Vector3(-1.35, 0.0, -1.9))
				var right := _marker(positions, "MartaSide", Vector3(1.35, 0.0, -1.9))
				await director.marta_incoming()
				if not p._still(generation) or not await marta.arrive_from_cabin(null, null, right):
					return false
				var diagonal := _marker(positions, "ArgumentFacing", Vector3(0.0, 0.0, -0.55))
				marta.orientation.face_when_idle(diagonal)
				if not await _sidestep_godofredo(left, diagonal, generation):
					return false
			"godofredo_sai":
				marta.orientation.face_when_idle(godofredo.ground)
				if not await godofredo.leave_into_cabin():
					return false
			"marta_balcao":
				if not await marta.walk_to(p.service_point):
					return false
				marta.orientation.face_when_idle(marta.orientation.camera)
				# D2-E: her first appearance after someone disappeared in the elevator.
				for line in take_marta_comments():
					if not await marta.speak("Marta", line):
						return false
			"instrucao":
				_add_lucas_note()
				desk.flash_rules(1.8)
			"marta_sai":
				if not await marta.leave_into_cabin():
					return false
				director.marta_gone()
		if not p._still(generation):
			return false
	desk.set_marta_present(false)
	return p._still(generation)


func _marker(parent: Node3D, marker_name: String, at: Vector3) -> Marker3D:
	var marker := parent.get_node_or_null(marker_name) as Marker3D
	if marker == null:
		marker = Marker3D.new()
		marker.name = marker_name
		parent.add_child(marker)
		marker.position = at
	return marker


## Keep the front walk cycle during this sidestep, then hand the turn back to PAPER.
func _sidestep_godofredo(left: Marker3D, diagonal: Marker3D, generation: int) -> bool:
	var orientation := godofredo.orientation
	var movement := godofredo.movement
	var paper := godofredo.sprite as PaperSprite
	var previous_position := godofredo.ground.global_position
	orientation.set_process(false)
	movement.follow_route([left] as Array[Marker3D])
	while movement.is_processing() and presentation._still(generation):
		await get_tree().process_frame
		var position := godofredo.ground.global_position
		var delta := get_process_delta_time()
		if paper and delta > 0.0:
			paper.update_paper_animation(delta, 1.0, position.distance_to(previous_position) / delta)
		previous_position = position
	orientation.face_when_idle(diagonal)
	orientation.set_process(true)
	return await _pause(0.3, generation)


## Day 2: Marta's instruction about the delivery goes in the book. No effect on validation: Lucas is a free
## choice (S or X), both valid.
func _add_lucas_note() -> void:
	var note := MartaRule.new()
	note.texto_prancheta = Lines.LUCAS_D2_NOTE
	presentation.session.add_extra_rule(note)


## Lines Marta says when she comes for a rule (what happened since her last visit).
func take_marta_comments() -> Array:
	var lines := _marta_comments.duplicate()
	_marta_comments.clear()
	return lines


# --- phone ---------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if presentation == null or _fired:
		return
	# Hold the same ring and timeout through an in-person conversation.
	if day in [1, 2] and not call_active and not call.is_empty() and call.get("kind") != "essential":
		if _hold_phone_for_dialogue():
			if presentation.devices.ringing:
				_stop_ringing()
			return
		if not presentation.devices.ringing and _can_ring():
			_start_ringing()
	if presentation.devices.ringing:
		_ring_time += delta
		if _ring_time >= RING_TIMEOUT:
			_missed_call()
		return
	if call_active or not _can_ring():
		return
	if day != 1 and not _pending_reaction.is_empty():
		_ring(_pending_reaction)
		_pending_reaction = {}
		return
	# Day 3 guest calls start in the service interval, before the next visit begins.
	if day != 3:
		var served: int = presentation.session.served_count
		for i in _calls.size():
			if served >= _calls[i]["at"]:
				_ring(_calls.pop_at(i))
				return
	if not _pending_reaction.is_empty():
		_ring(_pending_reaction)
		_pending_reaction = {}


func has_remaining_day_one_calls() -> bool:
	return call_active or not call.is_empty() \
		or not _calls.is_empty() or not _pending_reaction.is_empty()


func _hold_phone_for_dialogue() -> bool:
	var confrontation: bool = day == 2 and presentation.session.served_count == DAY2_VISIT_AT
	return presentation.desk._marta_present and (day == 1 or confrontation)


func _can_ring() -> bool:
	var stage: int = presentation.stage
	var s = presentation.Stage
	if day == 1 and stage == s.CONCLUDING:
		return not presentation.desk._marta_present
	return stage in [s.AT_SERVICE, s.WALKING, s.WAITING_FOR_DOOR, s.TO_CABIN, s.WAITING_FOR_CABIN,
		s.ENTERING_CABIN, s.TO_EXIT, s.EXITING, s.CLOSING_EXIT] and not presentation.desk._marta_present


func _ring(next_call: Dictionary) -> void:
	call = next_call
	_ring_time = 0.0
	_start_ringing()


func _start_ringing() -> void:
	presentation.devices.set_ringing(true)
	presentation.director.ambience.ringing = true


func _stop_ringing() -> void:
	presentation.devices.set_ringing(false)
	presentation.director.ambience.ringing = false


func _missed_call() -> void:
	_stop_ringing()
	missed += 1
	var from_boss: bool = call.get("caller") == "Godofredo"
	var kind: String = call.get("kind", "lore")
	var caller: String = call.get("caller", "")
	call = {}
	if kind == "essential":
		var warning := tr("Chamada do Godofredo perdida · advertência") if from_boss \
			else tr("Chamada da %s perdida · advertência") % tr(caller)
		_warn(warning)
	elif from_boss and kind == "guest":
		_warn("Chamada do Godofredo perdida · advertência")
	else:
		presentation.hud.toast("Chamada perdida")
	call_finished.emit(false)


func _on_phone_clicked() -> void:
	if _fired or not presentation.devices.ringing or call_active:
		return
	if _hold_phone_for_dialogue():
		return
	_stop_ringing()
	_answer()


func _call_key(planned: Dictionary) -> String:
	var lines: Array = planned.get("lines", [""])
	return "call:%s:%s" % [planned.get("caller", ""), lines[0] if not lines.is_empty() else ""]


func _answer() -> void:
	call_active = true
	if call.get("kind") not in ["guest", "essential"]:
		heard[_call_key(call)] = true
	# O som de atender (A06) é do próprio telefone (desk_devices.set_off_hook).
	presentation.devices.set_off_hook(true)
	var lines: Array = call.get("lines", [])
	var caller: String = call.get("caller", "")
	var session = presentation.session
	var generation: int = session.generation
	var is_guest: bool = call.get("kind") == "guest"
	var guest: Dictionary = _plan_guest() if is_guest else {}
	var nome: String = guest.get("name", "") if is_guest else call.get("guest_name", "")
	var completed := true
	if is_guest and nome.is_empty():
		lines = []
		presentation.hud.toast("Sem candidato disponível para o 6º andar.")
	for line in lines:
		if not await presentation.hud.show_call(caller, tr(str(line)).replace("{nome}", nome)):
			completed = false
			break
	if completed and is_guest and not nome.is_empty() and not _fired and presentation._still(generation):
		_publish_guest(guest)
	presentation.hud.hide_call()
	presentation.devices.set_off_hook(false)
	call_active = false
	call = {}
	call_finished.emit(completed)


func _publish_guest(guest: Dictionary) -> void:
	var nome: String = guest["name"]
	if guard_has(nome):
		return
	var session = presentation.session
	var queue: Array = session.queue_data
	var requests: Array = guest["requests"]
	for i in requests.size():
		var request: Dictionary = requests[i]
		var index: int = queue.find(request["entry"])
		var staged: bool = session.override_upcoming(index, {"dialogue": request["dialogue"]})
		# The first request is the announced guest. A copycat alone cannot complete the plan.
		if i == 0 and not staged:
			return
	_add_guard()
	session.add_extra_rule(PhoneRule.convidado(guard, nome, ""))
	presentation.desk.cue_book()
	presentation.hud.toast(tr("Autorização anotada no Livro de Regras: %s") % tr(nome))


## Essential call (G08, roteiro v4.1): the caller must be heard before the next decision. The session stays
## in its RULE state meanwhile, so no visitor is served. Unanswered: warning, and it rings again; the third
## warning fires the player (_warn). Returns true once the lines were heard.
func deliver_essential_call(
	caller: String, lines: Array, generation: int, kind := "essential", guest_name := ""
) -> bool:
	while presentation._still(generation) and not _fired:
		if call_active or presentation.devices.ringing:
			await get_tree().process_frame
			continue
		_ring({"caller": caller, "kind": kind, "lines": lines, "guest_name": guest_name})
		var answered: bool = await call_finished
		if answered:
			return not _fired and presentation._still(generation)
	return false


func deliver_day_four_call(generation: int, rule: MartaRule = null) -> bool:
	var session = presentation.session
	var served: int = session.served_count
	var offsets := {1: 1, 4: 1, 8: 2}
	var guest: Dictionary = session.queue_data[offsets[served]]
	var guest_name: String = guest["nome"]
	var lines: Array
	match served:
		1:
			lines = Lines.DAY4_FIRST_CALL.duplicate()
			lines.append("Quando {nome} chegar, encaminhe essa pessoa diretamente para o subsolo.")
		4:
			lines = [
				"Oi, querida! Quando {nome} chegar, encaminhe essa pessoa diretamente para o subsolo.",
				rule.fala,
				"Ah, se alguém perguntar pelo seu Godofredo, diga que ele está resolvendo assuntos pessoais. Não quero que fiquem espalhando fofocas pela empresa.",
			]
		8:
			while presentation.watch.riding and presentation._still(generation):
				await get_tree().process_frame
			if not await deliver_essential_call("Godofredo", Array(Lines.DAY4_GODOFREDO_CALL), generation):
				return false
			if not await _pause(2.0, generation):
				return false
			lines = Lines.DAY4_LAST_CALL.duplicate()
			lines.append_array([
				rule.fala,
				"Quando {nome} chegar, encaminhe essa pessoa diretamente para o subsolo.",
				"Continue fazendo um bom trabalho, meu amor!",
			])
	if not await deliver_essential_call("Marta", lines, generation, "essential", guest_name):
		return false
	guard.texto_prancheta = "6º andar: autorização nominal de Marta → Subsolo. Sem autorização: negar."
	session.add_extra_rule(PhoneRule.convidado(guard, guest_name, "", -1))
	presentation.desk.cue_book()
	presentation.hud.toast(tr("Autorização anotada no Livro de Regras: %s") % tr(guest_name))
	return true


func _plan_guest() -> Dictionary:
	var session = presentation.session
	var queue: Array = session.queue_data
	# Names already seen today or repeated in the queue would make the named authorizations ambiguous.
	var counts: Dictionary = {}
	for entry in queue:
		var key := str(entry.get("nome", ""))
		counts[key] = counts.get(key, 0) + 1
	var candidates: Array[int] = []
	for i in range(0 if day == 3 else 1, queue.size()):
		var entry: Dictionary = queue[i]
		var display_name: String = entry.get("nome", "")
		if (
			not entry.get("fixo", false) and not entry.get("caso_regra", false)
			and not entry.get("viagem_inicial_reservada", false)
			and not display_name.is_empty() and counts[display_name] == 1
			and not session.has_started_visit_named(display_name) and not guard_has(display_name)
		):
			candidates.append(i)
	if day == 3:
		if candidates.is_empty():
			return {}
		var guest: Dictionary = queue[candidates[_rng.randi_range(0, candidates.size() - 1)]]
		return {"name": guest["nome"], "requests": [{"entry": guest, "dialogue": _sixth_floor_line()}]}
	if candidates.is_empty():
		var fallbacks: Array[String] = []
		for fallback in ["Sr. Albuquerque", "Dona Cecília", "Dr. Fontes"]:
			if not counts.has(fallback) and not session.has_started_visit_named(fallback):
				fallbacks.append(fallback)
		if fallbacks.is_empty():
			return {}
		return {"name": fallbacks[_rng.randi() % fallbacks.size()], "requests": []}
	var index: int = candidates[mini(_rng.randi() % 2, candidates.size() - 1)]
	var guest: Dictionary = queue[index]
	var requests: Array[Dictionary] = [{"entry": guest, "dialogue": _sixth_floor_line()}]
	# Uninvited copycat later in the queue.
	for j in candidates:
		if j > index + 1 and _rng.randf() < 0.75:
			requests.append({"entry": queue[j], "dialogue": _sixth_floor_line()})
			break
	return {"name": guest["nome"], "requests": requests}


func guard_has(name: String) -> bool:
	return guard != null and guard.convidados.has(name)


func _sixth_floor_line() -> NPCDialogue:
	var line := NPCDialogue.new()
	line.texto = Lines.GUEST_LINES[_rng.randi() % Lines.GUEST_LINES.size()]
	line.andar_desejado = 6
	return line


# --- elevator ------------------------------------------------------------------------------------

## The visitor just boarded cabin 1 to floor_code. Decides whether this ride is taken over.
func begin_ride(visit_id: String, floor_code: int, texture: Texture2D, operation: int) -> bool:
	var session = presentation.session
	if visit_id.is_empty() or visit_id != session.current_visit_id \
			or presentation.watch.has_started_visit(visit_id) \
			or not presentation.cabin.has_passenger(operation, visit_id) \
			or visit_id not in presentation.cabin.occupants:
		return false
	var entry: Dictionary = presentation.visit_entry
	var visitor: VisitorData = entry.get("visitor")
	var dialogue: NPCDialogue = entry.get("dialogue")
	var cleaner: bool = visitor != null and visitor.has_tag("send_to_basement")
	var locked: bool = entry.get("alarme_bloqueado", false)
	var event: String = entry.get("evento", "")
	var takeover := false
	if day in [3, 4]:
		takeover = not entry.get("fixo", false) and not cleaner and not locked \
			and floor_code >= 2 and _takeovers_left > 0 and _rng.randf() < 0.45
	elif not cleaner and not locked and floor_code >= 2 and _takeovers_left > 0 and (day >= 2 or presentation.session.served_count >= 2):
		var remaining: int = presentation.session.queue_data.size() + 1
		takeover = remaining <= _takeovers_left * 2 or _rng.randf() < 0.45
	# Day 2 (roteiro v4.1): the first eligible ride before the confrontation is always taken over.
	if day == 2 and not _sabotaged and not _beat_done and not cleaner and not locked and floor_code >= 1 \
			and _takeovers_left > 0:
		takeover = true
	presentation.watch.start_ride(floor_code, texture, entry.get("nome", ""), takeover, cleaner, locked, {
		"visit_id": visit_id,
		"character_id": visitor.id if visitor else "",
		"story_character": "lucas" if event in ["lucas_d1", "lucas_d2"] else _character_id(visitor),
		"requested_floor": dialogue.andar_desejado if dialogue else 1,
		"generation": session.generation,
		"event": event,
	}, operation)
	if presentation.watch.active_ride.get("visit_id") != visit_id:
		return false
	if event == "lucas_d1":
		_lucas_down = true
	if takeover:
		_takeovers_left -= 1
		_sabotaged = true
	return true


func _on_alarm_clicked() -> void:
	if _fired or is_lucas_day_two_alarm_locked():
		return
	if presentation.watch.riding and presentation.watch.alarm_locked:
		# Scripted ride (Lucas): the button does nothing and costs nothing.
		return
	presentation.director.ambience.alarm(1.4)
	var stopped: bool = presentation.watch.press_alarm()
	if stopped:
		presentation.devices.stop_alarm_flash()
	if stopped:
		return
	presentation.hud.toast("Alarme falso!")
	if day != 4:
		_pending_reaction = (Lines.FALSE_ALARM as Dictionary).duplicate(true)
		_pending_reaction["kind"] = "lore"
	_warn("Alarme falso · advertência")


func _on_ride_resolved(result: Dictionary) -> void:
	if is_instance_valid(presentation.devices):
		presentation.devices.stop_alarm_flash()
	var outcome: String = result["ride_outcome"]
	var generation: int = presentation.session.generation
	if outcome == "cancelled" or _fired or result.get("generation", generation) != generation:
		return
	var passenger: String = result["passenger"]
	var character: String = result.get("story_character", "")
	var event: String = result.get("event", "")
	if event == "geraldo_d4":
		if outcome == "basement" and not _outcomes.has("geraldo"):
			_outcomes["geraldo"] = {"destination": -1, "outcome": "taken"}
			basement += 1
			taken += 1
		return
	if event == "rodolfo_d3":
		if outcome != "taken" or result.get("effective_floor") != -1 \
				or result.get("cabin") != "Elevator03" or _outcomes.has("rodolfo"):
			return
		_outcomes["rodolfo"] = {"destination": -1, "ride_outcome": "taken", "outcome": "taken"}
		taken += 1
		return
	if event == "tiao_d3":
		if outcome == "cleaner" and result.get("effective_floor") == -1 and not _outcomes.has("tiao"):
			_outcomes["tiao"] = {"destination": -1, "outcome": "arrived"}
			basement += 1
		return
	if event == "boris_d3":
		if outcome == "arrived" and result.get("effective_floor") == 6:
			_outcomes["boris"] = {"destination": 6, "outcome": "left_cabin"}
		return
	if not character.is_empty():
		_outcomes[character] = {"destination": result["dispatched_floor"], "ride_outcome": outcome}
	if not event.is_empty():
		# Scripted ride (Lucas): counted as sent to the basement, never as a victim.
		if outcome == "basement":
			basement += 1
			if result["outcome"] == "uncertain":
				_lucas_down_d2 = true
				_outcomes["lucas"]["outcome"] = "uncertain"
		return
	if outcome == "saved" and not _beat_done:
		_sabotage_alarmed = true
	match outcome:
		"saved":
			saved += 1
			presentation.hud.toast(tr("Você salvou %s") % tr(passenger))
			_queue_reaction(Lines.ALARM_SAVED)
		"saved_basement":
			saved += 1
			presentation.hud.toast(tr("Você impediu %s de descer") % tr(passenger))
			_queue_reaction(Lines.ALARM_SAVED_BASEMENT)
		"taken", "basement":
			if outcome == "taken":
				taken += 1
				presentation.hud.toast(tr("%s sumiu no elevador") % tr(passenger))
			else:
				basement += 1
			var texture: Texture2D = result["texture"]
			Director.victims.append(texture)
			Director.victim_names.append(passenger)
			if texture and _is_npc_art(texture.resource_path):
				_basement_visitors.append({
					"name": passenger, "texture": texture.resource_path, "outcome": outcome,
				})
			while Director.victims.size() > 4:
				Director.victims.pop_front()
				Director.victim_names.pop_front()
			if outcome == "taken" and _marta_comments.is_empty() and Lines.MARTA_AFTER_TAKEN.has(day):
				var options: Array = Lines.MARTA_AFTER_TAKEN[day]
				_marta_comments.append(options[mini(_taken_comments, options.size() - 1)])
				_taken_comments += 1


## Reaction call when the story supplies one for the current day.
func _queue_reaction(by_day: Dictionary) -> void:
	if not by_day.has(day):
		return
	_reactions += 1
	var source: Dictionary = by_day if _reactions == 1 or not Lines.ALARM_REPEAT.has(day) else Lines.ALARM_REPEAT
	_pending_reaction = (source[day] as Dictionary).duplicate(true)
	_pending_reaction["kind"] = "lore"


## The cabin turned back: the dome blinks.
func on_anomaly() -> void:
	presentation.devices.flash_alarm(6.0)
	presentation.director.glitch(0.4)


# --- day 1 ending (roteiro v4.1, D1-09 to D1-11) -------------------------------------------------

## Lucas went down: the day ends with Marta's search instead of the usual end-of-day speech.
func has_custom_ending() -> bool:
	return (day == 1 and _lucas_down) or (day == 2 and _lucas_refused)


## A scripted visit's free choice (DayInteraction.evento + the panel code chosen).
func on_choice(entry: Dictionary, code: int) -> void:
	var key: String = entry.get("chave_escolha", "")
	if not key.is_empty():
		_choices[key] = code
	if entry.get("evento") == "lucas_d2":
		_lucas_refused = code == RuleValidator.DENY_ACTION


func is_lucas_day_two_alarm_locked() -> bool:
	return day == 2 and _choices.get("lucas_d2") == -1


## Closing lines of a normal end of day (several for day 2), or the schedule's single message.
func end_lines() -> Array:
	if day == 4:
		return Array(Lines.DAY4_END)
	var lines: Array = Lines.END_LINES.get(day, [])
	return lines.duplicate() if not lines.is_empty() else [presentation.session.schedule_config.mensagem_fim]


## Marta fetches Lucas in E3, sends him home and explains the basement rule before leaving.
func run_custom_ending(generation: int) -> bool:
	if day == 2:
		return await _run_lucas_refused(generation)
	var p = presentation
	var marta: MartaActorScript = p.marta
	var director = p.director
	var lucas: MartaActorScript = null
	var story_cabin := marta.cabin
	var operation := 0
	# Lucas reaches the basement first.
	while (p.watch.riding or call_active) and p._still(generation):
		await get_tree().process_frame
	if not await _pause(1.0, generation):
		return false
	director.marta_arrival_heartbeat()
	if not p._still(generation) or not await marta.arrive_from_cabin():
		return false
	var noticed_indicator := false
	for step in Lines.LUCAS_D1:
		match step[0]:
			"M":
				if not await marta.speak("Marta", step[1]):
					return false
			"L":
				if lucas == null or not await lucas.speak("Lucas", step[1]):
					return false
			"olha_indicador":
				marta.orientation.face_when_idle(p.cabin)
				if not noticed_indicator:
					noticed_indicator = true
					director.flicker(0.25, 0.5, true)
				if not await _pause(1.2, generation):
					return false
				marta.orientation.face_when_idle(marta.orientation.camera)
			"desce":
				Audio.fade_out_music()
				operation = story_cabin.reserve([marta.passenger_id])
				if operation == 0 or not await marta.leave_into_cabin(operation):
					return false
				director.marta_gone()
				var descent: Dictionary = await director.travel_story(-1, operation)
				if descent.get(marta.passenger_id, {}).get("outcome") != "arrived" \
						or not await _pause(2.0, generation):
					return false
				story_cabin.release(operation)
				director.ambience.knock(3)
				if not await _pause(3.0, generation):
					return false
				lucas = _lucas_actor(p.visit_id)
				operation = story_cabin.reserve([lucas.passenger_id, marta.passenger_id], false, true)
				if operation == 0:
					return false
				var ascent: Dictionary = await director.travel_story(0, operation)
				if ascent.get(marta.passenger_id, {}).get("outcome") != "arrived" \
						or ascent.get(lucas.passenger_id, {}).get("outcome") != "arrived" \
						or not await _pause(0.5, generation):
					return false
			"volta_com_lucas":
				# Leave the counter empty until Marta speaks to the receptionist again.
				var side := Marker3D.new()
				side.name = "LucasSide"
				p.get_node("RoomViewport/Room/VisitorPositions").add_child(side)
				side.position = Vector3(2.2, 0.0, -3.8)
				lucas.arrive_from_cabin(null, null, side, false, operation)
				if not await _pause(0.6, generation):
					return false
				var marta_side: Marker3D = p.desk_retreat_point()
				if not await marta.arrive_from_cabin(
					null, MartaActorScript.ANGER_SPRITE, marta_side, true, operation
				):
					return false
				while lucas.busy and p._still(generation):
					await get_tree().process_frame
				if not p._still(generation):
					return false
				lucas.orientation.face_when_idle(marta.ground)
				marta.orientation.face_when_idle(lucas.ground)
			"lucas_sai":
				if lucas == null or not await lucas.leave_through(p._exit_door, p._exit_entrance, false):
					return false
				_outcomes["lucas"]["outcome"] = "left_alive"
			"sorri":
				if not await _pause(1.0, generation):
					return false
				marta.sprite.apply_visit_texture(marta.default_sprite)
				Audio.play_track(Audio.track_for_day(p.session.day_number))
				if not await marta.walk_to(p.service_point):
					return false
		if not p._still(generation):
			return false
	return p._still(generation) and await marta.leave_into_cabin()


## Day 2 (D2-12): Lucas left alive through the right door; Marta comes up angry (no blood).
func _run_lucas_refused(generation: int) -> bool:
	var p = presentation
	await p.director.marta_incoming()
	if not p._still(generation) or not await p.marta.arrive_from_cabin(null, MartaActorScript.ANGER_SPRITE):
		return false
	for line in take_marta_comments() + Lines.LUCAS_D2_REFUSED:
		if not await p.marta.speak("Marta", line):
			return false
	return p._still(generation)


func _lucas_actor(visit_id: String = "") -> MartaActorScript:
	var actor := MartaActorScript.new()
	actor.name = "Lucas"
	actor.character_id = "lucas"
	actor.cabin_name = presentation.marta.cabin_name
	actor.default_sprite = LUCAS_SPRITE
	actor.visit_id = visit_id
	presentation.add_child(actor)
	actor.setup(presentation)
	return actor


func _pause(seconds: float, generation: int) -> bool:
	await get_tree().create_timer(seconds, false).timeout
	return presentation._still(generation)


# --- warnings ------------------------------------------------------------------------------------

func _warn(text: String) -> void:
	if _fired:
		return
	warnings += 1
	presentation.hud.toast(text)
	presentation.director.pulse_red(0.4)
	if warnings >= MAX_WARNINGS:
		_fired = true
		_stop_ringing()
		presentation.call_deferred("_run_fired")


func record_refusal() -> void:
	_refusals += 1
	var visitor: VisitorData = presentation.visit_entry.get("visitor")
	var character := _character_id(visitor)
	if not character.is_empty():
		var outcome := "left_alive" if character in ["lucas", "geraldo"] else "left_reception"
		_outcomes[character] = {"destination": RuleValidator.DENY_ACTION, "outcome": outcome}


func _character_id(visitor: VisitorData) -> String:
	if visitor == null:
		return ""
	if visitor.id in ["rodolfo", "geraldo"]:
		return visitor.id
	match visitor.resource_path:
		LUCAS:
			return "lucas"
		TIAO:
			return "tiao"
	return ""


func day_result() -> Dictionary:
	var session = presentation.session
	var continuity := _outcomes.duplicate(true)
	if not _choices.is_empty():
		continuity["choices"] = _choices.duplicate()
	if day == 4:
		continuity["geraldo_d4"] = "X" if _choices.get("geraldo_d4") == RuleValidator.DENY_ACTION else "S"
		continuity["marta_authorizations"] = Array(guard.convidados)
	if day == 2 and _outcomes.has("lucas"):
		continuity["uncertain_fate"] = _uncertain()
	if not _basement_visitors.is_empty():
		continuity["basement_visitors"] = _basement_visitors.duplicate(true)
	return {
		"day": session.day_number,
		"report": {
			"served": session.served_count, "errors": session.wrong_dispatches,
			"warnings": warnings, "rescues": saved, "disappearances": taken,
			"basement_dispatches": basement, "missed_calls": missed, "refusals": _refusals,
		},
		"story": continuity,
	}


static func restore_continuity(history: Array) -> void:
	heard.clear()
	Director.victims.clear()
	Director.victim_names.clear()
	for result: Dictionary in history:
		var story: Dictionary = result.get("story", {})
		var visitors: Variant = story.get("basement_visitors", [])
		if not visitors is Array:
			continue
		for visit in visitors:
			if not visit is Dictionary:
				continue
			var path: Variant = visit.get("texture")
			if not path is String or not _is_npc_art(path):
				continue
			if not ResourceLoader.exists(path, "Texture2D"):
				continue
			var texture := load(path) as Texture2D
			if texture:
				Director.victims.append(texture)
				Director.victim_names.append(str(visit.get("name", "")))
				if Director.victims.size() > 4:
					Director.victims.pop_front()
					Director.victim_names.pop_front()


static func _is_npc_art(path: String) -> bool:
	return path.begins_with(NPC_ART) and path.simplify_path() == path and path.get_extension() == "png"


## Day 2: Lucas was sent down and never came back up: his fate is unknown to the player ("?" in the report).
func _uncertain() -> bool:
	return day == 2 and _lucas_down_d2


func report_text() -> String:
	var session = presentation.session
	var lines := [
		tr("RELATÓRIO DO TURNO · DIA %d") % day,
		"",
		tr("Atendidos: %d") % session.served_count,
		tr("Salvos pelo alarme: %d") % saved,
		tr("Mandados ao subsolo: %d") % basement,
		tr("Desaparecidos no elevador: %d%s") % [taken, " ?" if _uncertain() else ""],
		tr("Erros de encaminhamento: %d") % session.wrong_dispatches,
		tr("Advertências: %d/%d") % [warnings, MAX_WARNINGS],
		"",
		Lines.REPORT_NOTE.get(day, ""),
	]
	return "\n".join(lines)


func cancel() -> void:
	if presentation and is_instance_valid(presentation.devices):
		_stop_ringing()
	call_active = false
