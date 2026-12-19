extends "res://src/gameplay/reception_25d/scripts/reception_presentation.gd"
## The game's reception, in 3D (main flow: menu → tutorial_3d → reception_3d, days 1 → 2 → 3 → end screen).
## Built on the tested 2.5D presentation (session, rules, Marta, departures); this layer adds:
## - full-resolution 3D, fixed world-space speech, a 2D HUD and gameplay camera controls;
## - the desk dressed with the HUD art (desk_dressing.gd) and the horror layer (horror_director.gd);
## - the failure jump scare, the end of day with the indicator rising from the basement, the final scene;
## - tutorial_mode: the tutorial script played in the same room; F9 skips the day (test hack, like the 2D).

const PARTING_READ_SECONDS := 3.0
const PaperScript = preload("res://src/gameplay/reception_25d/scripts/paper_dialogue.gd")
const DressingScript = preload("res://src/gameplay/reception_25d/scripts/desk_dressing.gd")
const DirectorScript = preload("res://src/gameplay/reception_25d/scripts/horror_director.gd")
const HudScript = preload("res://src/gameplay/reception_25d/scripts/screen_hud.gd")
const CameraControls = preload("res://src/gameplay/reception_25d/scripts/desk_camera_controls.gd")
const DevicesScript = preload("res://src/gameplay/reception_25d/scripts/desk_devices.gd")
const WatchScript = preload("res://src/gameplay/reception_25d/scripts/elevator_watch.gd")
const StoryScript = preload("res://src/gameplay/reception_25d/scripts/story_director.gd")
const Preferences = preload("res://src/ui/menus/scripts/menu_urban_preferences.gd")
const GAME_SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
var _parting_pending := false
## Roteiro v4.1 (G06), by distance from the desk: E1 = Elevator01 (boarding), E2 = Elevator02 (visitors coming
## back down), E3 = Elevator03 (Marta, Godofredo and the other story characters).
const STORY_CABIN := "Elevator03"
const RETURN_CABIN := "Elevator02"
const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const ReturnsScript = preload("res://src/gameplay/reception_25d/scripts/visitor_returns.gd")
const QueueScript = preload("res://src/gameplay/reception_25d/scripts/visitor_queue.gd")
const AmbientScript = preload("res://src/gameplay/reception_25d/scripts/ambient_circulation.gd")
const SKIP_DAY_KEY := KEY_F9
## Camera framing of the game (the experimental scenes keep theirs).
const CAMERA_PITCH_DEG: float = -14.0
const CAMERA_POSITION := Vector3(0.0, 1.62, 2.4)

## Plays the tutorial in this room before starting Day 1.
@export var tutorial_mode: bool = false
## Time the alarm remains down, excluding its press and return animations.
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var alarm_hold_seconds: float = 5.0

@export_group("Speech Balloons", "balloon_")
@export_range(0.0, 0.2, 0.005) var balloon_safe_margin := 0.05
@export_range(0.0, 0.1, 0.005) var balloon_switch_hysteresis := 0.02

@export_group("Ambient Population", "ambient_")
@export_range(0, 7) var ambient_opening_min_population := 4
@export_range(0, 7) var ambient_population: int = 7
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_entry_min_seconds := 0.6
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_entry_max_seconds := 1.4
## Share of completed visits at which the pace changes, across all schedules.
@export_range(0, 100, 1, "suffix:%") var ambient_middle_start_percent := 33
@export_range(0, 7) var ambient_middle_population := 4
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_middle_entry_min_seconds := 8.0
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_middle_entry_max_seconds := 14.0
@export_range(0, 100, 1, "suffix:%") var ambient_wind_down_start_percent := 66
@export_range(0, 7) var ambient_wind_down_population := 1
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s")
var ambient_wind_down_entry_min_seconds := 18.0
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s")
var ambient_wind_down_entry_max_seconds := 26.0

@export_group("Ambient Clearance", "ambient_")
## Extra floor clearance outside the visible PAPER footprint, in meters.
@export_range(0.0, 0.30, 0.01, "suffix:m") var ambient_wall_margin := 0.05
@export_range(0.0, 0.30, 0.01, "suffix:m") var ambient_actor_margin := 0.06

@export_group("Ambient Activities", "ambient_")
@export_range(2, 4) var ambient_group_min_size := 2
@export_range(2, 4) var ambient_group_max_size := 4
@export_range(0.0, 1.0, 0.01) var ambient_seat_chance := 0.4
@export_range(0.0, 1.0, 0.01) var ambient_walk_chance := 0.12
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_dwell_min_seconds := 12.0
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_dwell_max_seconds := 20.0
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var ambient_group_wait_seconds := 12.0
@export_range(0.1, 2.0, 0.05, "suffix:s") var ambient_seat_transition_seconds := 0.4
@export_group("")

var dressing: DressingScript
var director: DirectorScript
var hud: HudScript
var devices: DevicesScript
var watch: WatchScript
var story: StoryScript
## Roteiro v4.1 (G06): safe visitors coming back down in cabin 2 (null in the tutorial).
var returns: ReturnsScript
var waiting_line: QueueScript
var ambient: AmbientScript
var _rear_passenger: Node3D
var _last_floor: int = 0
var _boarding_operation: int = 0
var _escort_operation: int = 0
var _refused_visit := false
var _day_total: int = 0
var _tutorial_done: bool = false
var _showing_intro_narration := false
var _scare_point: Marker3D
var _names: Dictionary = {}
## Day that failed (wrong floor or fired): its reload skips the intro and goes straight to the visitors.
static var _retry_day: int = 0
static var _service_help_done := false
static var _speech_hints_seen: Dictionary[String, bool] = {}
var retrying: bool = false


func _ready() -> void:
	session.allow_wrong_dispatches = not tutorial_mode
	PaperScript.screen_space = false
	_setup_view()
	visual.shaded = true
	# Human size (the 256 px art at 0.01 m/px made everyone ~2.3 m tall) and no odd sprite shadows.
	visual.pixel_size = 0.0084
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orientation.allow_mode_key = false
	# Roteiro v4.1: in by the left door, out by the right one; Marta uses the farthest cabin (E3).
	initial_entrance = 0
	exit_right = true
	story_cabin = STORY_CABIN
	var debug := get_node_or_null("DebugFreeCamera")
	if debug:
		debug.enable_debug_exploration = false
	if CampaignRun.is_replay():
		CampaignRun.restore_replay_attempt()
	if tutorial_mode:
		_ready_tutorial()
		return
	if CampaignRun.is_active():
		dia_em_andamento = CampaignRun.schedule_for_day(CampaignRun.get_checkpoint_day())
		if CampaignRun.get_checkpoint_day() not in [1, 3, 4]:
			_retry_day = 0
		StoryScript.restore_continuity(CampaignRun.history())
	super()
	if stage != Stage.UNSUPPORTED:
		_finish_setup()


func _setup_view() -> void:
	var view: SubViewport = $RoomViewport
	Preferences.new().attach_campaign_view(view)
	view.audio_listener_enable_3d = true
	($RoomView as Sprite2D).texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_apply_resolution()
	get_tree().root.size_changed.connect(_apply_resolution)
	var camera: Camera3D = $RoomViewport/Room/ReceptionCamera
	camera.position = CAMERA_POSITION
	camera.rotation.x = deg_to_rad(CAMERA_PITCH_DEG)
	camera._base_pitch = camera.rotation.x
	camera.directional_controls = true
	camera.far = 80.0  # The street remains visible until traffic passes behind the corner.


## The 3D renders at the window's real size (not 640x360): sharp geometry and 3D text.
func _apply_resolution() -> void:
	var window := Vector2(get_tree().root.size)
	var factor := clampf(minf(window.x / 640.0, window.y / 360.0), 1.0, 4.0)
	var size := Vector2i(roundi(640.0 * factor), roundi(360.0 * factor))
	($RoomViewport as SubViewport).size = size
	($RoomView as Sprite2D).scale = Vector2(640.0 / size.x, 360.0 / size.y)


func _create_desk() -> void:
	super()
	dressing = DressingScript.new()
	dressing.name = "DeskDressing"
	add_child(dressing)
	dressing.dress(self, desk)
	devices = DevicesScript.new()
	devices.name = "DeskDevices"
	add_child(devices)
	devices.alarm_hold_seconds = alarm_hold_seconds
	devices.cabin_occupied = _has_elevator_occupant
	devices.dialogue_active = _alarm_dialogue_active
	devices.build($RoomViewport/Room)
	_names = {desk.book: "Livro de Regras", desk.clipboard: "Prancheta de Andares",
		desk.confirm: "Confirmar", devices.phone: "Telefone", devices.alarm: "ALARME do elevador"}
	for code in desk.buttons:
		_names[desk.buttons[code]] = "Negar acesso" if code == 999 else ("Subsolo" if code == -1 else tr("%dº andar") % code)


func _finish_setup() -> void:
	var room: Node3D = $RoomViewport/Room
	_scare_point = Marker3D.new()
	_scare_point.name = "ScarePoint"
	room.get_node("VisitorPositions").add_child(_scare_point)
	_scare_point.position = Vector3(0.0, 0.0, -0.3)
	director = DirectorScript.new()
	director.name = "HorrorDirector"
	add_child(director)
	director.setup(self)
	hud = HudScript.new()
	hud.name = "ScreenHUD"
	add_child(hud)
	var controls := CameraControls.new()
	controls.name = "DeskCameraControls"
	controls.camera = $RoomViewport/Room/ReceptionCamera
	controls.can_turn = _can_turn_desk_camera.bind(controls.camera)
	controls.camera.directional_recenter_when = _should_recenter_desk_camera
	hud.add_child(controls)
	desk.picker.pointer_reserved = controls.reserves_pointer
	watch = WatchScript.new()
	watch.name = "ElevatorWatch"
	add_child(watch)
	watch.setup(self, director, dressing.monitor_screen.get_parent())
	if not tutorial_mode:
		_setup_story()
	_day_total = session.queue_data.size()
	if not rule_announced.is_connected(_on_rule_announced):
		rule_announced.connect(_on_rule_announced)
	var indicator := get_node_or_null("ElevatorUI/ExplorationIndicator") as CanvasItem
	if indicator:
		indicator.hide()


func _can_turn_desk_camera(camera: Camera3D) -> bool:
	return (
		camera.can_process() and camera.is_current() and not camera.debug_exploration_active
		and not SceneTransition.is_busy() and not desk.picker.blocked
		and stage not in [Stage.CANCELLED, Stage.UNSUPPORTED, Stage.LEAVING_SCENE]
		and not _is_desk_camera_narrative_locked() and not hud._report.visible
		and not _is_tiao_framing_locked()
	)


func _is_desk_camera_narrative_locked() -> bool:
	return stage in [Stage.FAILING, Stage.CONCLUDING] or hud.narration.visible


func _should_recenter_desk_camera() -> bool:
	return (
		not SceneTransition.is_busy()
		and stage not in [Stage.CANCELLED, Stage.UNSUPPORTED, Stage.LEAVING_SCENE]
		and (_is_desk_camera_narrative_locked() or _is_tiao_framing_locked())
	)


func _setup_story() -> void:
	story = StoryScript.new()
	story.name = "Story"
	add_child(story)
	story.setup(self)
	watch.anomaly_started.connect(story.on_anomaly)
	returns = ReturnsScript.new()
	returns.name = "VisitorReturns"
	add_child(returns)
	returns.setup(self, RETURN_CABIN)
	desk.closing_line_finished.connect(_on_visit_closing_line)
	waiting_line = QueueScript.new()
	waiting_line.name = "VisitorQueue"
	add_child(waiting_line)
	waiting_line.setup(self)
	ambient = AmbientScript.new()
	ambient.name = "AmbientCirculation"
	add_child(ambient)
	ambient.setup(self)


## Days 1–3 use the final authored visit. The currently playable Day 3 has its legacy visit count.
func is_closing_visit() -> bool:
	if not story or not session.queue_data.is_empty():
		return false
	var character := story._character_id(visit_entry.get("visitor"))
	return (session.day_number in [1, 2] and character == "lucas") \
		or (session.day_number == 3 and character == "tiao")


func _on_visit_closing_line(id: String) -> void:
	if stage == Stage.AT_SERVICE and id == session.current_visit_id:
		returns.start_final_returns()


func _on_conclusion_closing_line(generation: int) -> void:
	if _still(generation) and stage == Stage.CONCLUDING:
		returns.start_final_returns()


func _first_day() -> DayScheduleConfig:
	return CampaignRun.schedule_for_day(clampi(test_day, 1, CampaignRun.CAMPAIGN_DAYS.size()))


func _alarm_dialogue_active() -> bool:
	if marta and marta.paper and marta.paper.visible:
		return true
	return story != null and story.godofredo.paper.visible


func _is_tiao_interference_locked() -> bool:
	return session.day_number == 3 and visit_entry.get("evento") == "tiao_d3" \
		and not (watch and watch.active_ride.get("event") == "boris_d3")


## Roteiro v4.1 (D3-11): alarm/monitor interference stays locked for the whole visit, but
## the desk view only holds Tião's framing during his arrival, his speech and the scene
## after the decision. While S/X is pending, the view turns so the keypad stays reachable.
func _is_tiao_framing_locked() -> bool:
	return _is_tiao_interference_locked() and (stage != Stage.AT_SERVICE or desk._waiting_closing_line)


func _has_elevator_occupant() -> bool:
	if not is_inside_tree() or stage in [Stage.CANCELLED, Stage.UNSUPPORTED, Stage.LEAVING_SCENE]:
		return false
	if _is_tiao_interference_locked():
		return false
	if story and story.is_lucas_day_two_alarm_locked():
		return false
	if watch and watch.has_passenger():
		return not watch.alarm_locked or watch.active_ride.get("event") not in ["lucas_d1", "rodolfo_d3", "tiao_d3", "boris_d3"]
	# Only the session's visitor boards through I4; named actors use separate MartaActor instances.
	return stage == Stage.ENTERING_CABIN and visit_entry.get("evento") != "lucas_d1" \
		and _route_finished(cabin.cabin_stop_point)


func _process(delta: float) -> void:
	super(delta)
	if stage == Stage.WAITING_FOR_QUEUE and session.state == Session.State.READY \
			and not _queue_is_paused() and waiting_line.front_is_ready():
		super._begin_visit()
	if hud == null or desk == null:
		return
	# A consultation (book, rules) hides the speech balloon instead of fighting it for space.
	var papers: Array = [desk.paper]
	if marta:
		papers.append(marta.paper)
	if story:
		papers.append(story.godofredo.paper)
		if story.boris:
			papers.append(story.boris.paper)
	for balloon in papers:
		var board: CanvasItem = balloon.dialogue.get_node("Board")
		var target_alpha := 0.0 if not desk.modal.kind.is_empty() else 1.0
		board.modulate.a = move_toward(board.modulate.a, target_alpha, delta * 8.0)
	var hovered: Node = desk.picker.hovered if is_instance_valid(desk.picker.hovered) else null
	hud.set_tooltip(_names.get(hovered, "") if hovered else "")
	if tutorial_mode:
		return
	var status: String = desk.status.text
	var phone_prompt := false
	if stage == Stage.LEAVING_SCENE or (desk._marta_present and not marta.ground.visible and not story.godofredo.ground.visible):
		status = ""
	if desk._marta_present and story.godofredo.ground.visible and not marta.ground.visible:
		status = "O Godofredo está falando"
	if watch.alarm_open:
		var alone: bool = watch.title.text.begins_with("!!")
		if session.day_number >= 3:
			# Marta forbade the alarm: the bar no longer tells the player to press it.
			status = "O elevador está descendo sozinho." if alone else "Elevador descendo ao subsolo."
		else:
			status = "O elevador está descendo sozinho!  Aperte o ALARME." if alone \
				else "Elevador descendo ao subsolo  ·  ALARME para impedir"
	elif devices.ringing:
		status = "O telefone está tocando  ·  clique nele para atender"
		phone_prompt = session.day_number == 1 and story.call.get("at") == 1 \
			and story.call.get("kind") == "guest"
	_service_help_done = _service_help_done or session.served_count > 0 or session.day_number > 1
	hud.set_status(status, not _service_help_done, phone_prompt)
	hud.set_warnings(story.warnings, story.MAX_WARNINGS)
	hud.set_wrong_dispatches(session.wrong_dispatches)
	hud.set_day(tr("DIA %d   ·   Atendidos %d/%d") % [session.day_number, session.served_count, _day_total])


# --- day flow (horror versions of the presentation's beats) ------------------------------------

## Each day starts in the dark: the lamps stutter on before Marta comes in.
func _run_intro() -> void:
	stage = Stage.MARTA
	var generation: int = session.generation
	await get_tree().process_frame
	if not _still(generation) or director == null:
		return
	retrying = _retry_day == session.day_number
	_retry_day = 0
	if retrying:
		_skip_intro(generation)
		return
	desk.set_marta_present(true)
	await director.lights_on()
	if not _still(generation):
		return
	# The Day 1 checkpoint starts after Marta's tutorial and farewell.
	if session.day_number == 1:
		_finish_day_intro(generation)
		return
	if not await story.intro_before_marta(generation) or not _still(generation):
		return
	# Roteiro v4.1 (G06): on Day 3 Marta walks in through the left door with her suitcase.
	if session.day_number == 3:
		if not await marta.arrive_from_entrance(_door, _entrance):
			return
	else:
		await director.marta_incoming()
		if not _still(generation) or not await marta.arrive_from_cabin():
			return
	var lines: Array = story.marta_intro_lines()
	if session.day_number != 4:
		lines.append(session.schedule_config.mensagem_inicio)
	lines.append_array(story.marta_intro_after())
	for line in lines:
		if not await marta.speak("Marta", line):
			return
	# Roteiro v4.1: rules due before the first visitor (day 2: two of them) come in this same talk.
	while _still(generation):
		var opening: MartaRule = session.take_waiting_rule(generation)
		if opening == null:
			break
		if not await _say_rule(opening, generation):
			return
	if not await marta.leave_into_cabin():
		return
	director.marta_gone()
	_finish_day_intro(generation)


func _finish_day_intro(generation: int) -> void:
	if not _still(generation):
		return
	if session.day_number == 1:
		# Let the hall fill during Godofredo's briefing. Service still waits for finish_intro().
		ambient.start()
		waiting_line.start()
	if not await story.intro_after_marta(generation):
		return
	if not _still(generation) or not session.finish_intro(generation):
		return
	desk.set_marta_present(false)
	_begin_visit()


## Retry skips the narrative opening. Newly drawn opening rules still need to be announced.
func _skip_intro(generation: int) -> void:
	director.lights_now()
	story.on_retry()
	if story.boris:
		story.restore_boris_post()
	var opening: MartaRule = session.take_waiting_rule(generation)
	if opening != null:
		desk.set_marta_present(true)
		if not await marta.arrive_from_cabin():
			return
		while opening != null:
			if not await _say_rule(opening, generation):
				return
			opening = session.take_waiting_rule(generation)
		if not await marta.leave_into_cabin():
			return
	if not session.finish_intro(generation):
		return
	director.marta_gone()
	desk.set_marta_present(false)
	hud.toast(tr("Dia %d · de novo") % session.day_number, 2.0)
	_begin_visit()


func _announce_rule(rule: MartaRule) -> void:
	var generation: int = session.generation
	stage = Stage.MARTA
	if session.is_phone_rule(rule):
		await _announce_rules_by_phone(rule, generation)
		return
	desk.set_marta_present(true)
	if session.day_number in [1, 3]:
		while (story.call_active or (session.day_number == 3 and devices.ringing)) and _still(generation):
			await get_tree().process_frame
		if not _still(generation):
			return
	await director.marta_incoming()
	if not _still(generation):
		return
	# Roteiro v4.1 (D3-06/07): like Days 1–2, Marta stops centred in front of the counter.
	if not await marta.arrive_from_cabin():
		return
	for line in story.take_marta_comments():
		if not await marta.speak("Marta", line):
			return
	# Roteiro v4.1: more than one rule can be due at the same milestone; she says them all.
	var current: MartaRule = rule
	while current != null:
		if not await _say_rule(current, generation):
			return
		current = session.take_waiting_rule(generation)
		if current != null and session.is_phone_rule(current):
			break
	if not await marta.leave_into_cabin():
		return
	director.marta_gone()
	desk.set_marta_present(false)
	if current != null:
		await _announce_rules_by_phone(current, generation)
		return
	_begin_visit()


## Marta speaks one rule (and its lore complement, if any); the rule counts once the last line is heard.
func _say_rule(rule: MartaRule, generation: int) -> bool:
	for line in _rule_lines(rule):
		if not await marta.speak("Marta", line):
			return false
	if not _still(generation) or not session.activate_pending_rule(generation, rule):
		return false
	rule_announced.emit(rule)
	desk.flash_rules(1.8)
	return _still(generation) and session.finish_rule(generation, rule)


## Everything Marta says for the rule just reserved: the day's talk around it (story_lines.RULE_TALK), the rule
## and its lore complement, if any.
func _rule_lines(rule: MartaRule) -> Array:
	var talk: Dictionary = story.rule_talk(session.next_rule_index - 1) if story else {}
	var lines: Array = (talk.get("antes", []) as Array).duplicate()
	lines.append(rule.fala)
	var extra: MartaRule = session.complement_for(rule)
	if extra:
		lines.append(extra.fala)
	lines.append_array(talk.get("depois", []))
	return lines


## Roteiro v4.1 (G08): the rule comes by phone. Essential call: the next visitor waits until it is heard;
## a missed call is a warning and rings again.
func _announce_rules_by_phone(rule: MartaRule, generation: int) -> void:
	var current: MartaRule = rule
	while current != null:
		if session.day_number == 4:
			if not await story.deliver_day_four_call(generation, current):
				return
		elif not await story.deliver_essential_call("Marta", _rule_lines(current), generation):
			return
		if not _still(generation) or not session.activate_pending_rule(generation, current):
			return
		rule_announced.emit(current)
		desk.flash_rules(1.8)
		if not session.finish_rule(generation, current):
			return
		current = session.take_waiting_rule(generation)
	_begin_visit()


## Story beats (Godofredo's visit on day 2) happen between visits, like Marta's rules.
func _begin_visit() -> bool:
	if story and stage not in [Stage.CANCELLED, Stage.LEAVING_SCENE]:
		var guest_call_due: bool = session.day_number == 3 and not story._calls.is_empty() \
			and story._calls.front()["at"] == session.served_count
		var first_marta_call: bool = session.day_number == 4 and session.served_count == 1 \
			and story.guard.convidados.is_empty() and stage != Stage.MARTA
		if story.has_pending_beat() or guest_call_due or first_marta_call:
			_run_beat_then_visit()
			return true
	return _begin_queued_visit()


func _begin_queued_visit() -> bool:
	if session.state != Session.State.READY:
		return false
	if ambient and not session.queue_data.is_empty():
		ambient.start()
	if not waiting_line or session.queue_data.is_empty():
		return super._begin_visit()
	waiting_line.start()
	stage = Stage.WAITING_FOR_QUEUE
	if not _queue_is_paused() and waiting_line.front_is_ready():
		return super._begin_visit()
	return true


func _queue_is_paused() -> bool:
	var opening_day_one := session.day_number == 1 and session.state == Session.State.INTRO
	if (stage == Stage.MARTA and not opening_day_one) \
			or stage in [Stage.CANCELLED, Stage.UNSUPPORTED, Stage.LEAVING_SCENE] \
			or session.state in [Session.State.RULE, Session.State.FAILED, Session.State.CONCLUDING]:
		return true
	return story.call.get("kind") == "essential" and (devices.ringing or story.call_active)


func _ambient_is_paused(draining: bool) -> bool:
	if stage == Stage.FAILING or story.call_active:
		return true
	return _queue_is_paused() and not (draining and stage == Stage.CONCLUDING)


func _service_needs_exit() -> bool:
	return not _pending_result.is_empty() or stage in [Stage.TO_EXIT, Stage.EXITING] or (returns and not returns.is_idle()) \
		or is_instance_valid(_corridor_passenger)


## The rear crossing intersects the path from the left door to QueueJoinPoint.
func begin_rear_passage(passenger: Node3D) -> bool:
	if is_instance_valid(_rear_passenger) and _rear_passenger != passenger:
		return false
	_rear_passenger = passenger
	return true


func end_rear_passage(passenger: Node3D) -> void:
	if _rear_passenger == passenger:
		_rear_passenger = null


func _take_waiting_actor(id: String) -> Node3D:
	return waiting_line.take_front(id) if waiting_line else null


func _exit_route() -> Array[Marker3D]:
	return [$RoomViewport/Room/VisitorPositions/ExitFromDeskTurn, _exit_approach]


func desk_retreat_point() -> Marker3D:
	if waiting_line and waiting_line.is_processing():
		return $RoomViewport/Room/VisitorPositions/ExitFromDeskTurn
	return super()


func _run_beat_then_visit() -> void:
	var generation: int = session.generation
	stage = Stage.MARTA
	if session.day_number == 4:
		if not await story.deliver_day_four_call(generation):
			return
	elif session.day_number == 3:
		var planned: Dictionary = story._calls.pop_front()
		while (story.call_active or devices.ringing) and _still(generation):
			await get_tree().process_frame
		if not _still(generation) or story._fired:
			return
		story._ring(planned)
		while not story.call.is_empty() and _still(generation):
			await get_tree().process_frame
		if not _still(generation) or story._fired:
			return
	elif not await story.run_beat(generation) or not _still(generation):
		return
	_begin_queued_visit()


func _on_rule_announced(rule: MartaRule) -> void:
	director.flicker(0.35, 0.6, true)
	director.glitch(0.35)
	if "câmera" in rule.texto_prancheta.to_lower():
		director._set_monitor("SORRIA.", "", Color(1.0, 0.25, 0.2), 4.0)


func _on_decision_processed(result: Dictionary) -> void:
	if stage != Stage.AT_SERVICE or result.get("visit_id") != visit_id:
		return
	if visit_entry.get("evento") == "tiao_d3":
		_resolve_tiao(result)
		return
	if session.day_number == 3 and session.served_count == 3 \
			and story._character_id(visit_entry.get("visitor")) == "rodolfo":
		_resolve_rodolfo(result)
		return
	_refused_visit = (
		result.get("correct", false) and result.floor_code == RuleValidator.DENY_ACTION
	)
	if result.has("escolha") and story:
		story.on_choice(visit_entry, result["escolha"])
	# A scripted visitor's line on the way to the elevator (cleared when the next visit is prepared).
	var parting: String = str(visit_entry.get("fala_saida", ""))
	if not parting.is_empty() and result.get("correct", false) and result.get("floor_code") != RuleValidator.DENY_ACTION:
		desk.paper.present(visit_entry, actor, visual, desk.picker.camera)
		desk.paper.dialogue.display_dialogue(str(visit_entry.get("nome", "")), parting)
		_close_parting_line(visit_id, session.generation)
	if not result.correct:
		hud.set_wrong_dispatches(session.wrong_dispatches)
		if session.wrong_dispatches >= 3:
			_run_dispatch_failure()
		elif session.complete_visit(visit_id):
			_last_floor = result.floor_code
			_pending_result = result
			# Keep the Day 1 boarding path safe even when a schedule allows a wrong S.
			if session.day_number == 1 and result.floor_code == -1:
				_pending_result = result.duplicate()
				_pending_result["floor_code"] = RuleValidator.DENY_ACTION
			Audio.play_sfx(Audio.ERRO)
		return
	if result.get("visit_id") == visit_id and result.get("correct", false):
		_last_floor = result.get("floor_code", 0)
	super(result)


func _resolve_tiao(result: Dictionary) -> void:
	if not result.correct or not session.complete_visit(visit_id):
		return
	story.on_choice(visit_entry, result.floor_code)
	stage = Stage.MARTA
	desk.set_marta_present(true)
	returns.start_final_returns()
	var generation: int = session.generation
	if not await _run_tiao_sequence(result.floor_code, generation):
		if _still(generation) and stage == Stage.MARTA:
			_cancel_boarding()
			_cancel_story_walks()
			push_error("Não foi possível concluir a viagem acompanhada de Seu Tião.")
			_restart_shift()
		return
	if _still(generation):
		desk.set_marta_present(false)
		_release()


func _run_tiao_sequence(choice: int, generation: int) -> bool:
	var escort: MartaActor = story.boris
	var e3 := escort.cabin
	while _still(generation) and (not watch.is_cabin_ready() or not e3.is_available(false) \
			or not returns.is_idle() or _exit_door.has_passage() or story.call_active or devices.ringing):
		await get_tree().process_frame
	if not _still(generation):
		return false
	if e3.floor != 0 and not await director.travel(e3.name, 0, false, 0, true):
		return false
	if not _still(generation):
		return false
	if choice == RuleValidator.DENY_ACTION and not await _intercept_tiao(generation):
		return false
	if not await _board_escorted_visit(generation):
		return false
	if not await story.finish_tiao_trip(visit_id, visual.source_texture, _escort_operation, generation):
		return false
	_escort_operation = 0
	return true


func _intercept_tiao(generation: int) -> bool:
	desk.paper.present(visit_entry, actor, visual, desk.picker.camera)
	desk.paper.dialogue.display_dialogue(visit_entry["nome"], StoryScript.Lines.DAY3_TIAO_REFUSED, true)
	await desk.paper.dialogue.wait_for_advance()
	if not _still(generation):
		return false
	desk.paper.clear()
	var positions := $RoomViewport/Room/VisitorPositions
	var stop := positions.get_node("ExitFromDesk") as Marker3D
	var guard_stop := story._marker(positions, "TiaoExitBlock", Vector3(2.45, 0.0, -9.0))
	var escort: MartaActor = story.boris
	while _still(generation) and not begin_rear_passage(escort.ground):
		await get_tree().process_frame
	if not _still(generation):
		return false
	_follow([positions.get_node("ExitFromDeskTurn"), stop])
	escort.walk_to(guard_stop)
	while _still(generation) and (not _route_finished(stop) or escort.busy):
		await get_tree().process_frame
	end_rear_passage(escort.ground)
	if not _still(generation):
		return false
	orientation.face_when_idle(escort.ground)
	escort.orientation.face_when_idle(actor)
	await get_tree().create_timer(1.6, false).timeout
	return _still(generation)


func _resolve_rodolfo(result: Dictionary) -> void:
	# The session already judged the answer. X keeps its existing failure path.
	if result.floor_code == RuleValidator.DENY_ACTION:
		super._on_decision_processed(result)
		return
	if not result.correct:
		hud.set_wrong_dispatches(session.wrong_dispatches)
		if session.wrong_dispatches >= 3:
			_run_dispatch_failure()
			return
	if not session.complete_visit(visit_id):
		return
	Audio.play_sfx(Audio.SUCESSO if result.correct else Audio.ERRO)
	stage = Stage.MARTA
	desk.set_marta_present(true)
	var generation: int = session.generation
	if not await _run_rodolfo_sequence(generation):
		if _still(generation) and stage == Stage.MARTA:
			_cancel_boarding()
			_cancel_story_walks()
			push_error("Não foi possível concluir a viagem acompanhada de Rodolfo.")
			_restart_shift()
		return
	if not _still(generation):
		return
	desk.set_marta_present(false)
	_release()


func _run_rodolfo_sequence(generation: int) -> bool:
	var escort: MartaActor = story.boris
	var e3 := escort.cabin
	# After a retry E3 may be marked at the basement (marta_gone): call it back, as for Tião.
	while _still(generation) and (not watch.is_cabin_ready() or not e3.is_available(false) \
			or story.call_active or devices.ringing):
		await get_tree().process_frame
	if not _still(generation):
		return false
	if e3.floor != 0 and not await director.travel(e3.name, 0, false, 0, true):
		return false
	if not _still(generation):
		return false
	if not await _board_escorted_visit(generation):
		return false
	if not await story.descend_with_rodolfo(visit_id, visual.source_texture, _escort_operation, generation):
		return false
	if not await director.travel(e3.name, 0, false, _escort_operation) or not _still(generation):
		return false
	if not await escort.arrive_from_cabin(null, null, desk_retreat_point(), true, _escort_operation) or not _still(generation):
		return false
	_escort_operation = 0
	return await story.run_rodolfo_confrontation(generation)


func _board_escorted_visit(generation: int) -> bool:
	var escort: MartaActor = story.boris
	var e3 := escort.cabin
	_escort_operation = e3.reserve([visit_id, escort.passenger_id])
	if _escort_operation == 0:
		return false
	while _still(generation) and not begin_rear_passage(escort.ground):
		await get_tree().process_frame
	if not _still(generation):
		return false
	var positions := $RoomViewport/Room/VisitorPositions
	var escort_approach := story._marker(positions, "BorisEscortApproach", Vector3(-1.25, 0.0, -3.0))
	escort.walk_to(escort_approach)
	var boarded := await _board_escorted_passenger(e3, generation)
	while boarded and _still(generation) and escort.busy:
		await get_tree().process_frame
	end_rear_passage(escort.ground)
	if not boarded or not _still(generation):
		return false
	if not await escort.leave_into_cabin(_escort_operation) or not _still(generation):
		return false
	return true


func _board_escorted_passenger(e3: Cabin, generation: int) -> bool:
	while _still(generation) and not begin_corridor_passage(actor):
		await get_tree().process_frame
	if not _still(generation):
		return false
	var routes := $RoomViewport/Room/ElevatorRoutes
	var approach := e3.get_node("ApproachPoint") as Marker3D
	orientation.face_when_idle(null)
	var route: Array[Marker3D] = []
	if not (visit_entry.get("evento") == "tiao_d3" and actor.position.z < -6.0):
		route.append(desk_retreat_point())
	route.append_array([routes.get_node("CorridorEntry"), routes.get_node("Elevator03TurnPoint"), approach])
	_follow(route)
	while _still(generation) and not _route_finished(approach):
		await get_tree().process_frame
	if not _still(generation) or not e3.begin_passage(_escort_operation, visit_id):
		return false
	e3.open()
	while _still(generation) and e3.state != Cabin.State.OPEN:
		await get_tree().process_frame
	if not _still(generation):
		return false
	_follow([e3.entry_point, e3.cabin_stop_point])
	while _still(generation) and not _route_finished(e3.cabin_stop_point):
		await get_tree().process_frame
	if not _still(generation) or not e3.board(_escort_operation, visit_id):
		return false
	actor.hide()
	end_corridor_passage(actor)
	return true


## The parting line is read at the desk: departure waits until it ends, so the balloon never follows the
## walking visitor (it is anchored to the actor every frame). Also cleared at boarding as a backstop.
func _close_parting_line(id: String, generation: int) -> void:
	_parting_pending = true
	await desk.paper.dialogue.wait_for_advance(PARTING_READ_SECONDS)
	_parting_pending = false
	if _still(generation) and visit_id == id and desk.paper.dialogue.is_open():
		desk.paper.clear()


func _advance_departure() -> void:
	if stage == Stage.AT_SERVICE and _parting_pending:
		return
	if stage == Stage.TO_CABIN and watch:
		if not watch.is_cabin_ready():
			return
		if _route_finished(cabin.get_node("ApproachPoint") as Marker3D):
			_boarding_operation = cabin.reserve([visit_id])
			if not cabin.begin_passage(_boarding_operation, visit_id):
				_cancel_boarding()
				return
	elif stage == Stage.ENTERING_CABIN and cabin.has_cleared_passage(actor.global_position):
		if visit_id not in cabin.occupants:
			cabin.board(_boarding_operation, visit_id)
	super()


func _release() -> void:
	if stage == Stage.ENTERING_CABIN and story:
		desk.paper.clear()
		# The ride is watched on the desk monitor while the next visitor comes in.
		if story.begin_ride(visit_id, _last_floor, visual.source_texture, _boarding_operation):
			_boarding_operation = 0
			if returns:
				returns.on_boarding(visit_id)
		else:
			_cancel_boarding()
	elif stage == Stage.CLOSING_EXIT and story and _refused_visit:
		story.record_refusal()
	super()


func _cancel_boarding() -> void:
	if is_instance_valid(cabin):
		cabin.release(_boarding_operation)
	_boarding_operation = 0
	if _escort_operation != 0 and is_instance_valid(story) and is_instance_valid(story.boris):
		story.boris.cabin.release(_escort_operation)
		end_corridor_passage(actor)
	_escort_operation = 0


## Third confirmed wrong destination: a dedicated, player-completed complaint.
func _run_dispatch_failure() -> void:
	if stage in [Stage.FAILING, Stage.LEAVING_SCENE, Stage.CANCELLED, Stage.CONCLUDING]:
		return
	var generation: int = session.generation
	stage = Stage.FAILING
	waiting_line.cancel()
	desk.cancel()
	watch.cancel()
	_cancel_boarding()
	returns.cancel()
	story.set_process(false)
	story.cancel()
	_cancel_story_walks()
	_cancel_visitor_movement()
	marta.cancel()
	if not await marta.arrive_from_cabin(MartaActor.ANGER_SPRITE):
		return
	if not await marta.speak(
		"Marta",
		"Três visitantes no lugar errado! Preste atenção aos andares. Vamos recomeçar este dia."
	):
		return
	if not _still(generation):
		return
	_restart_shift()


## Three warnings retain their existing, independent failure flow.
func _run_fired() -> void:
	if stage in [Stage.LEAVING_SCENE, Stage.CANCELLED, Stage.FAILING]:
		return
	# Invalidate the pending report, save retry and other continuations before the complaint.
	session.begin_transition()
	var generation: int = session.generation
	_session_generation = generation
	stage = Stage.FAILING
	waiting_line.cancel()
	hud.dismiss_report()
	var save_error := get_node_or_null("CampaignSaveError") as ConfirmationDialog
	if save_error:
		save_error.hide()
		save_error.queue_free()
	desk.set_marta_present(true)
	desk.cancel()
	watch.cancel()
	_cancel_boarding()
	returns.cancel()
	_cancel_visitor_movement()
	marta.cancel()
	_cancel_story_walks()
	await director.flicker(0.6, 0.9)
	while story.call_active and _still(generation):
		await get_tree().process_frame
	if not _still(generation):
		return
	story.cancel()
	if session.day_number >= 3:
		# Roteiro v4.1 (G08): from day 3 she complains by phone. Guaranteed: no ringing, no timeout.
		devices.set_off_hook(true)
		for line in story.fired_lines():
			if not await hud.show_call("Marta", line):
				return
		hud.hide_call()
		devices.set_off_hook(false)
	else:
		await director.marta_incoming()
		var expression: Texture2D = null if session.day_number == 1 else MartaActor.ANGER_SPRITE
		if not _still(generation) or not await marta.arrive_from_cabin(expression):
			return
		for line in story.fired_lines():
			if not await marta.speak("Marta", line):
				return
	if not _still(generation):
		return
	_restart_shift()


## Wrong floor: the lights die, the visitor is gone, and Marta is right at the counter when they return.
## Day 1 is gentle (everything still looks normal): the visitor leaves and Marta comes to talk.
func _run_failure() -> void:
	if session.day_number == 1:
		_run_gentle_failure()
		return
	var generation: int = session.generation
	stage = Stage.FAILING
	Audio.play_sfx(Audio.ERRO)
	desk.set_marta_present(true)
	director.flicker(0.7, 0.6, true)
	await get_tree().create_timer(0.9, false).timeout
	if not _still(generation):
		return
	Audio.fade_out_music()
	director.light_level = 0.0
	Audio.play_id(&"C02") # apagão
	director.ambience.hum_level = 0.0
	director.ambience.crackle(1.3)
	director.event_heart = 0.9
	director.ambience.heartbeat_bpm = 110.0
	actor.hide()
	await get_tree().create_timer(1.5, false).timeout
	if not _still(generation):
		return
	marta.movement.reset_at(_scare_point)
	marta.sprite.apply_visit_texture(MartaActor.ANGER_SPRITE)
	marta.orientation.face_when_idle(marta.orientation.camera)
	marta.ground.show()
	director.light_level = 1.0
	director.scare_impact()
	var red: ColorRect = effects._overlay(Color(0.7, 0.0, 0.0, 0.0))
	var tint := create_tween()
	tint.tween_property(red, "color:a", 0.22, 0.25)
	await get_tree().create_timer(0.9, false).timeout
	if not _still(generation):
		return
	director.event_heart = 0.6
	if not await marta.speak("Marta", session.schedule_config.mensagem_falha, 6.0):
		return
	if not _still(generation):
		return
	_restart_shift()


func _run_gentle_failure() -> void:
	var generation: int = session.generation
	stage = Stage.FAILING
	Audio.play_sfx(Audio.ERRO)
	desk.set_marta_present(true)
	await get_tree().create_timer(0.8, false).timeout
	if not _still(generation):
		return
	_start_exit()
	var retreat_z: float = ($RoomViewport/Room/ElevatorRoutes/RetreatPoint as Marker3D).global_position.z
	while actor.visible and actor.global_position.z > retreat_z - 0.5:
		await get_tree().process_frame
		if not _still(generation):
			return
	await director.marta_incoming()
	if not _still(generation) or not await marta.arrive_from_cabin():
		return
	if not await marta.speak("Marta", session.schedule_config.mensagem_falha, 6.0):
		return
	if not _still(generation):
		return
	_restart_shift()


func _restart_shift() -> void:
	if returns:
		returns.cancel()
	if ambient:
		ambient.cancel()
	dia_em_andamento = session.schedule_config
	_retry_day = 0 if CampaignRun.is_active() and session.day_number == 2 else session.day_number
	stage = Stage.LEAVING_SCENE
	session.begin_transition()
	get_tree().change_scene_to_file(_shift_scene_path())


func _shift_scene_path() -> String:
	return GAME_SCENE if scene_file_path == CampaignRun.TUTORIAL_SCENE else scene_file_path


## End of day: as the presentation (suspense, Marta's end sprite, red stare), plus the basement indicator
## and, after the last day, the people who went down waiting in the dark.
func _run_conclusion() -> void:
	if story._fired:
		return
	var generation: int = session.generation
	var schedule: DayScheduleConfig = session.schedule_config
	stage = Stage.CONCLUDING
	ambient.finish_shift()
	actor.hide()
	desk.set_marta_present(true)
	if session.day_number == 3 and story._outcomes.has("boris"):
		await _close_day(generation, schedule)
		return
	if story and story.has_custom_ending():
		# Day 1: Lucas went down; Marta fetches him and the day ends with her warning about the basement.
		if not await story.run_custom_ending(generation):
			return
		if session.day_number == 1:
			desk.set_marta_present(false)
			while story.has_remaining_day_one_calls() and _still(generation):
				await get_tree().process_frame
		await _close_day(generation, schedule)
		return
	# The ending only starts once the last ride really arrived (day 2: Lucas in the basement).
	while watch.riding and _still(generation):
		await get_tree().process_frame
	if not _still(generation):
		return
	var escuro: ColorRect = null
	if schedule.suspense_antes_do_fim > 0.0:
		director.flicker(1.2, 0.9)
		escuro = await effects.apagar_luzes(schedule.suspense_antes_do_fim, schedule.som_no_escuro)
		if not _still(generation):
			return
		director.light_level = 0.35
	# Batimento só na cena da Marta ensanguentada do Dia 2 (a recusa do Lucas sai antes, no final próprio).
	director.heartbeat_enabled = session.day_number == 2
	await director.marta_incoming()
	if not _still(generation):
		return
	if session.day_number == 4:
		var side := story._marker(service_point.get_parent(), "BorisClosingSide", Vector3(-1.35, 0.0, -1.9))
		story.boris.walk_to(side)
		if not await marta.arrive_from_cabin(null, schedule.sprite_marta_fim):
			return
		while story.boris.busy and _still(generation):
			await get_tree().process_frame
		if not _still(generation):
			return
		story.boris.orientation.face_when_idle(story.boris.orientation.camera)
	elif not await marta.arrive_from_cabin(null, schedule.sprite_marta_fim):
		return
	if escuro and schedule.som_no_escuro:
		effects.stare_red(escuro)
		director.pulse_red(0.9)
		await get_tree().create_timer(1.8, false).timeout
		if not _still(generation):
			return
	elif escuro:
		effects.dim_partial(escuro)
	var closing: Array = story.end_lines() if story else [schedule.mensagem_fim]
	var first_line := _on_conclusion_closing_line.bind(generation)
	if not session.has_next_day() and session.day_number != 4:
		marta.speak("Marta", closing.back(), 0.0, first_line)
		return
	for i in closing.size():
		var on_finished := first_line if i == 0 else Callable()
		if ends_with_laugh(session.day_number, closing, i):
			on_finished = _marta_laugh
		if not await marta.speak("Marta", closing[i], 0.0, on_finished):
			return
	director.heartbeat_enabled = false
	director.marta_heart = 0.0
	if session.day_number == 4:
		if not await marta.leave_into_cabin():
			return
		Audio.fade_out_music()
	await _close_day(generation, schedule)


## D2-13 (roteiro v4.1): a fala do ketchup termina com a risada da Marta (C07),
## só na última fala dela.
static func ends_with_laugh(day: int, lines: Array, index: int) -> bool:
	var ketchup: Array = Lines.END_LINES.get(2, [])
	return day == 2 and not ketchup.is_empty() and index == lines.size() - 1 and lines == ketchup


func _marta_laugh() -> void:
	Audio.play_id(&"C07")


## After the closing speech: the remaining returns leave, the day report, then the next day (or the ending).
func _close_day(generation: int, schedule: DayScheduleConfig) -> void:
	if not _still(generation):
		return
	ambient.finish_shift()
	while _still(generation) and (
		ambient.has_people()
		or (returns and (watch.riding or not returns.pending.is_empty() or not returns.is_idle()))
	):
		await get_tree().process_frame
	if not _still(generation):
		return
	var proximo: DayScheduleConfig = schedule.proximo_dia
	var result := story.day_result()
	marta.ground.hide()
	Audio.fade_out_music() # o relatório do dia entra em silêncio; o dia seguinte faz o fade-in
	await hud.show_report(story.report_text())
	if not _still(generation):
		return
	if proximo == null and session.day_number != 4 \
			and not (session.day_number == 3 and story._outcomes.has("boris")):
		await _finale(generation)
		if not _still(generation):
			return
	_commit_shift(generation, proximo, result)


func _commit_shift(generation: int, proximo: DayScheduleConfig, result: Dictionary) -> void:
	if not _still(generation) or session.state != Session.State.CONCLUDING or story._fired:
		return
	var saved := CampaignRun.finish_shift(result)
	if saved.error != OK:
		_offer_save_retry(saved.message, _commit_shift.bind(generation, proximo, result))
		return
	if CampaignRun.is_replay():
		stage = Stage.LEAVING_SCENE
		session.begin_transition()
		CampaignRun.return_from_replay()
		return
	var schedule: DayScheduleConfig = session.schedule_config
	dia_em_andamento = proximo
	stage = Stage.LEAVING_SCENE
	session.begin_transition()
	SceneTransition.transition_to(_shift_scene_path() if proximo else schedule.cena_final,
		tr("Dia %d") % proximo.dia_numero if proximo else "")


## Last day: the lights go out and Marta's cabin descends with you watching; the ones you sent down wait.
func _finale(generation: int) -> void:
	await director.flicker(0.8, 1.0)
	if not _still(generation):
		return
	director.light_level = 0.12
	director.event_heart = 1.0
	director.ambience.heartbeat_bpm = 120.0
	marta.ground.hide()
	director.travel(STORY_CABIN, -1, false)
	await get_tree().create_timer(2.6, false).timeout
	if not _still(generation):
		return
	marta.movement.reset_at(_scare_point)
	marta.sprite.apply_visit_texture(DirectorScript.MARTA_BLOODY)
	marta.ground.show()
	director.light_level = 0.7
	director.scare_impact()
	await get_tree().create_timer(0.35, false).timeout
	director.light_level = 0.0
	Audio.play_id(&"C02") # apagão
	marta.ground.hide()
	await get_tree().create_timer(1.2, false).timeout


# --- tutorial --------------------------------------------------------------------------------------

func _ready_tutorial() -> void:
	# Vindo do prólogo, a faixa dos dias 1 e 2 já toca e continua; aberto direto, entra com fade.
	Audio.play_track(Audio.TRACK_DIA1E2)
	clear_campaign_context()
	if not CampaignRun.is_active():
		CampaignState.reset()
	_incoming_transition = SceneTransition.is_busy()
	actor.hide()
	session.start_day(null)
	_session_generation = session.generation
	_door = $RoomViewport/Room/Entrances/EntranceLeft
	_entrance = $RoomViewport/Room/VisitorPositions/EntranceLeft
	_set_exit()
	_create_desk()
	Dialogue.clear_dialogue()
	marta = MartaActor.new()
	marta.name = "Marta"
	marta.cabin_name = story_cabin
	add_child(marta)
	marta.setup(self)
	effects = Effects.new()
	effects.name = "Effects"
	add_child(effects)
	effects.setup(self)
	_finish_setup()
	var pause := get_node_or_null("Pause")
	if pause and not CampaignRun.is_replay():
		pause.set_process_unhandled_key_input(false)
	if CampaignRun.is_replay():
		hud.skip_label.text = "Pular [F] · Pausa [Esc]"
	hud.skip_label.show()
	hud.set_day("")
	_run_tutorial()


func _run_tutorial() -> void:
	var generation: int = session.generation
	desk.set_marta_present(true)
	_showing_intro_narration = true
	for text in Lines.INTRO_NARRATION:
		await hud.show_narration(text)
		if _tutorial_done or not _still(generation):
			return
		if not _showing_intro_narration:
			break
	_showing_intro_narration = false
	hud.clear_narration_text()
	if not CampaignRun.is_replay():
		hud.skip_label.hide()
		$Pause.set_process_unhandled_key_input(true)
	await director.lights_on()
	if _tutorial_done or not _still(generation):
		return
	await hud.hide_narration(0.9)
	if _tutorial_done or not _still(generation):
		return
	hud.set_status("Clique no livro ou na prancheta para consultar")
	hud._hint_time = 14.0
	marta.ground.show()
	marta.orientation.face_when_idle(marta.orientation.camera)
	for step in Lines.TUTORIAL:
		if not _still(generation):
			return
		_tutorial_highlight(step[2])
		if not await marta.speak(step[0], step[1]):
			return
	dressing.highlight("")
	for line in Lines.DAY1_FAREWELL:
		if not _still(generation) or not await marta.speak("Marta", line):
			return
	if not _still(generation) or not await marta.leave_into_cabin():
		return
	director.marta_gone()
	_finish_tutorial()


func _tutorial_highlight(destaque: int) -> void:
	var kinds := ["", "", "book", "clipboard", "panel"]
	var kind: String = kinds[clampi(destaque, 0, kinds.size() - 1)]
	dressing.highlight(kind)


func _finish_tutorial() -> void:
	if _tutorial_done or SceneTransition.is_busy():
		return
	_tutorial_done = true
	_enter_first_day()


func _enter_first_day() -> void:
	var saved := CampaignRun.enter_first_day()
	if saved.error != OK:
		_offer_save_retry(saved.message, _enter_first_day)
		return
	if CampaignRun.is_replay():
		CampaignRun.return_from_replay()
		return
	session.start_day(CampaignRun.schedule_for_day(1))
	if not session.agenda_error.is_empty():
		hud.skip_label.hide()
		_reject_day_plan()
		return
	hud.skip_label.hide()
	tutorial_mode = false
	stage = Stage.MARTA
	session.allow_wrong_dispatches = true
	_session_generation = session.generation
	_day_total = session.queue_data.size()
	movement.movement_reset.connect(_on_movement_reset)
	movement.route_started.connect(_on_route_started)
	Audio.play_track(Audio.TRACK_DIA1E2)
	_setup_story()
	_finish_day_intro(session.generation)


func _offer_save_retry(message: String, retry: Callable) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "CampaignSaveError"
	dialog.title = "Falha ao salvar"
	dialog.dialog_text = tr(message) + tr("\nA próxima etapa ainda não foi iniciada.")
	dialog.ok_button_text = "Tentar novamente"
	dialog.cancel_button_text = "Voltar ao menu"
	add_child(dialog)
	var confirm_retry := func() -> void:
		dialog.hide()
		# A persistent write error can open the next dialog in this same frame.
		remove_child(dialog)
		dialog.queue_free()
		retry.call()
	dialog.confirmed.connect(confirm_retry, CONNECT_ONE_SHOT)
	dialog.canceled.connect(func() -> void:
		get_tree().change_scene_to_file(CampaignRun.URBAN_MENU_SCENE)
	)
	dialog.popup_centered()


# --- keys ------------------------------------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if tutorial_mode:
		if CampaignRun.is_replay() and key.keycode == KEY_F:
			get_viewport().set_input_as_handled()
			_finish_tutorial()
		elif _showing_intro_narration and key.keycode == KEY_ESCAPE and not CampaignRun.is_replay():
			get_viewport().set_input_as_handled()
			_showing_intro_narration = false
			hud.clear_narration_text()
	elif key.keycode == SKIP_DAY_KEY and DevGate.enabled():
		get_viewport().set_input_as_handled()
		_skip_day()


## Test hack (same as the 2D F9): ends the day now and opens the next one (or the end screen).
func _skip_day() -> void:
	if CampaignRun.is_active() or SceneTransition.is_busy() or get_tree().paused:
		return
	if stage == Stage.LEAVING_SCENE:
		return
	var schedule: DayScheduleConfig = session.schedule_config
	var proximo: DayScheduleConfig = schedule.proximo_dia
	dia_em_andamento = proximo
	stage = Stage.LEAVING_SCENE
	session.begin_transition()
	Dialogue.clear_dialogue()
	SceneTransition.transition_to(_shift_scene_path() if proximo else schedule.cena_final,
		tr("Dia %d") % proximo.dia_numero if proximo else "")


func claim_speech_hint(character: String) -> bool:
	const FIRST_DAY := {"marta": 1, "godofredo": 1, "tiao": 3}
	if not FIRST_DAY.has(character) or _speech_hints_seen.has(character):
		return false
	if not tutorial_mode and session.day_number > int(FIRST_DAY[character]):
		return false
	_speech_hints_seen[character] = true
	return true


static func clear_campaign_context() -> void:
	_service_help_done = false
	_speech_hints_seen.clear()
	dia_em_andamento = null
	_retry_day = 0
	StoryScript.restore_continuity([])


func cancel_preview() -> void:
	_cancel_boarding()
	if is_instance_valid(waiting_line):
		waiting_line.cancel()
	if is_instance_valid(ambient):
		ambient.cancel()
	if is_instance_valid(watch):
		watch.cancel()
	if is_instance_valid(returns):
		returns.cancel()
	if is_instance_valid(director):
		director.cancel()
		director.cancel_cabins()
	_cancel_story_walks()
	super()


func _cancel_story_walks() -> void:
	if is_instance_valid(story):
		if is_instance_valid(story.godofredo):
			story.godofredo.cancel()
		if is_instance_valid(story.boris):
			end_rear_passage(story.boris.ground)
			story.boris.cancel()
		if is_instance_valid(story.tiao):
			story.tiao.cancel()
	var lucas := get_node_or_null("Lucas") as MartaActor
	if lucas:
		lucas.cancel()


func _exit_tree() -> void:
	super()
	PaperScript.screen_space = false
	var board := Dialogue.get_node_or_null("Board") as CanvasItem
	if board:
		board.modulate.a = 1.0
