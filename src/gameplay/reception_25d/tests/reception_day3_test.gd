extends SceneTree
## Dia 3 na recepção 3D (roteiro v4.1), jogado de ponta a ponta com Seu Tião enviado a S:
##  1. D3-11: depois da fala de Tião, com a decisão pendente, a câmera da mesa gira e o teclado (S, X, OK) é
##     alcançável pelo mouse; só S e X ficam habilitados.
##  2. D3-E: a Marta (nó, textura no balcão ou figura avulsa) só aparece nas janelas previstas: entrada,
##     conversa, caminhada e saída. Nada de flash/vulto fora delas.
##  3. D3-06/07: na conversa presencial, a Marta para no ponto central diante do balcão, sem sobrepor o
##     visitante nem o Boris.
## Rodar com --fixed-fps 60:
## Godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_day3_test.gd
## -- --probe-day=N (1–4) apenas registra a visibilidade e as paradas da Marta no Dia N, sem verificações.

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const Validator = preload("res://src/shared/scripts/rule_validator.gd")
const MAX_FRAMES: int = 60 * 520
const SCHEDULES := {
	1: "res://src/gameplay/schedules/campaign/campaign_day1.tres",
	2: "res://src/gameplay/schedules/campaign/campaign_day2.tres",
	3: "res://src/gameplay/schedules/day3.tres",
	4: "res://src/gameplay/schedules/day4.tres",
}
## Distância horizontal mínima entre a Marta e outro personagem em pé (sprites de ~0,7 m de largura).
const MIN_GAP: float = 0.75

var checks: int = 0
var failures: int = 0
var probe: bool = false


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var day := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--probe-day="):
			probe = true
			day = int(arg.get_slice("=", 1))
	await _play(day)
	print("DAY3_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _play(day: int) -> void:
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	var state := root.get_node("CampaignState")
	state.reset()
	if day == 4:
		state.set_choice("tiao_d3", -1)
	seed(4203)
	presenter.dia_em_andamento = load(SCHEDULES[day])
	change_scene_to_file(SCENE)
	await scene_changed
	var scene := current_scene
	scene.story._rng.seed = 4203
	var marta = scene.marta
	var story = scene.story
	var controls = scene.hud.get_node("DeskCameraControls")
	var camera: Camera3D = controls.camera
	var director = scene.director
	var visits: Array[String] = []
	var was_visible := false
	var was_unexpected := false
	var unexpected_frames := 0
	var flash_frames := 0
	var figure_frames := 0
	var conversations := 0
	var tiao_checked := false
	var tiao_speech_seen := false
	var tiao_scene_checked := false
	var phone_checked := false
	var marta_textures: Array = [director.MARTA_SPRITE, director.MARTA_BLOODY]
	for frame in MAX_FRAMES:
		await process_frame
		if not is_instance_valid(scene):
			check(false, "Day %d was interrupted" % day)
			break
		var session = scene.session
		var served: int = session.served_count
		if scene.hud._report.visible:
			break
		# --- 2: visibility of Marta ---------------------------------------------------------------
		var visible: bool = marta.ground.is_visible_in_tree() and marta.sprite.is_visible_in_tree()
		var present: bool = marta.busy or marta.paper.visible or (scene.desk._marta_present
			and scene.stage in [scene.Stage.MARTA, scene.Stage.CONCLUDING, scene.Stage.FAILING])
		var unexpected := visible and not present
		if visible != was_visible or unexpected != was_unexpected:
			print("MARTA f=%d served=%d stage=%s visible=%s busy=%s talking=%s present=%s pos=%s" % [
				frame, served, scene.Stage.keys()[scene.stage], visible, marta.busy, marta.paper.visible,
				scene.desk._marta_present, _flat(marta.ground.position)])
		was_visible = visible
		was_unexpected = unexpected
		if unexpected:
			unexpected_frames += 1
		for key in director._runtime_textures:
			if director._runtime_textures[key] not in marta_textures:
				marta_textures.append(director._runtime_textures[key])
		if scene.visual.is_visible_in_tree() and scene.visual.texture in marta_textures:
			flash_frames += 1
			print("MARTA_FLASH f=%d served=%d stage=%s at visitor sprite %s" % [
				frame, served, scene.Stage.keys()[scene.stage], _flat(scene.actor.position)])
		for figure in [director._peripheral, director._ghost]:
			if figure != null and is_instance_valid(figure) and figure.is_visible_in_tree():
				figure_frames += 1
				print("MARTA_FIGURE f=%d served=%d node=%s" % [frame, served, figure.name])
		# --- 3: where she stops to talk -----------------------------------------------------------
		if marta.paper.visible and not marta.movement.is_processing() and marta.ground.is_visible_in_tree() \
				and scene.stage in [scene.Stage.MARTA, scene.Stage.CONCLUDING]:
			if not marta.has_meta("probe_logged"):
				conversations += 1
				marta.set_meta("probe_logged", true)
				_report_stop(scene, day, served)
		elif not marta.ground.is_visible_in_tree() and marta.has_meta("probe_logged"):
			marta.remove_meta("probe_logged")
		# --- driver -------------------------------------------------------------------------------
		if tiao_checked and not tiao_scene_checked and scene.stage == scene.Stage.MARTA \
				and not scene.devices.ringing and story.boris.busy:
			tiao_scene_checked = true
			check(not scene._can_turn_desk_camera(camera) and scene._should_recenter_desk_camera(),
				"After the decision, Boris' scene keeps the dramatic framing")
		if scene.devices.ringing:
			if day == 3 and not probe and story.call.get("kind") == "tiao_reaction" and not phone_checked:
				phone_checked = true
				await physics_frame
				var phone: Node3D = scene.devices.phone
				var main: Vector2 = scene.desk.picker.main_position(camera.unproject_position(phone.global_position))
				check(scene.desk.picker.pick(main) == phone,
					"Marta's reaction call can be answered with the mouse (yaw %.1f°)" % rad_to_deg(camera.look_yaw()))
				print("TIAO_CALL yaw=%.1f framing_locked=%s" % [rad_to_deg(camera.look_yaw()), scene._is_tiao_framing_locked()])
			scene.devices.phone_clicked.emit()
		if frame % 8 == 0:
			_key(KEY_SPACE)
		if scene.stage != scene.Stage.AT_SERVICE or visits.size() != served:
			continue
		var entry: Dictionary = scene.visit_entry
		var tiao: bool = day == 3 and entry.get("evento") == "tiao_d3"
		# --- 1: Tião ------------------------------------------------------------------------------
		if tiao and not probe and scene.desk._waiting_closing_line and scene.desk.paper.visible:
			if not tiao_speech_seen:
				tiao_speech_seen = true
				check(not scene._can_turn_desk_camera(camera), "Tião's speech keeps the dramatic framing")
		if not scene.desk._can_choose() or scene.desk._waiting_closing_line:
			continue
		if tiao and not probe and not tiao_checked:
			tiao_checked = true
			await _check_tiao_desk(scene, controls, camera, tiao_speech_seen)
		visits.append(entry.nome)
		var code := Validator.andar_esperado(entry.visitor, entry.dialogue, day, session.active_rules, entry)
		if entry.get("escolha_livre", false):
			code = -1
		scene.desk.select_floor(code)
		scene.desk.confirm_selection()
	print("MARTA_SUMMARY day=%d visits=%d unexpected_frames=%d flash_frames=%d figure_frames=%d conversations=%d" % [
		day, visits.size(), unexpected_frames, flash_frames, figure_frames, conversations])
	if not probe:
		check(scene.hud._report.visible and visits.size() == 12 and visits[11] == "Seu Tião",
			"Day 3 reaches the report after twelve visits (got %d)" % visits.size())
		check(tiao_checked and tiao_scene_checked and phone_checked, "Tião's decision, scene and call were reached")
		check(unexpected_frames == 0, "Marta node is visible only while arriving, talking or leaving")
		check(flash_frames == 0 and figure_frames == 0, "No Marta flash or figure outside the conversations")
		check(conversations >= 1, "The in-person instruction about Tião happened")
	presenter.dia_em_andamento = null


func _check_tiao_desk(scene: Node, controls: Node, camera: Camera3D, speech_seen: bool) -> void:
	var desk = scene.desk
	var session = scene.session
	check(speech_seen, "Tião's speech was shown before the decision")
	await _frames(2)
	check(scene._is_tiao_interference_locked() and not scene._has_elevator_occupant(),
		"Elevator interference stays locked during Tião's visit")
	check(scene._can_turn_desk_camera(camera) and not scene._should_recenter_desk_camera(),
		"With the decision pending, the desk camera can turn")
	check(controls.visible, "The turn arrows are visible while the decision is pending")
	# Buttons exactly as confirmed by the roteiro (D3-11): only S and X.
	for code in desk.buttons:
		var allowed: bool = code in [-1, Validator.DENY_ACTION]
		check(desk.buttons[code].available == allowed and session.is_choice_allowed(code) == allowed,
			"Button %d is %s for Tião" % [code, "enabled" if allowed else "disabled"])
	print("TIAO_BUTTONS %s" % ", ".join(desk.buttons.keys().map(
		func(code): return "%d=%s" % [code, desk.buttons[code].available])))
	# Turn right (negative yaw) like holding the › arrow.
	controls.set_process(false)
	var yaw_before: float = camera.look_yaw()
	camera.request_turn(-1.0, true)
	await _frames(90)
	camera.request_turn(0.0, false)
	await _frames(20)
	check(camera.look_yaw() < yaw_before - deg_to_rad(10.0),
		"Holding › turns the camera to the keypad (%.1f° → %.1f°)" % [rad_to_deg(yaw_before), rad_to_deg(camera.look_yaw())])
	desk.select_floor(-1)
	await physics_frame
	await physics_frame
	for target in [desk.buttons[-1], desk.buttons[Validator.DENY_ACTION], desk.confirm]:
		var point: Vector2 = camera.unproject_position(target.global_position)
		var main: Vector2 = desk.picker.main_position(point)
		check(not camera.is_position_behind(target.global_position) and desk.picker.pick(main) == target,
			"%s can be reached with the mouse after turning" % target.name)
	desk.select_floor(-1)
	controls.set_process(true)


func _report_stop(scene: Node, day: int, served: int) -> void:
	var marta = scene.marta
	var service: Vector3 = scene.service_point.global_position
	var at: Vector3 = marta.ground.global_position
	var others := _standing_others(scene)
	var nearest := INF
	var nearest_name := "-"
	var listing: Array[String] = []
	for name in others:
		var where: Vector3 = others[name]
		var gap := Vector2(at.x - where.x, at.z - where.z).length()
		listing.append("%s%s(%.2f)" % [name, _flat(where), gap])
		if gap < nearest:
			nearest = gap
			nearest_name = name
	print("MARTA_STOP day=%d served=%d marta=%s service=%s nearest=%s %.2f others=[%s]" % [
		day, served, _flat(at), _flat(service), nearest_name, nearest, ", ".join(listing)])
	if probe or day != 3:
		return
	check(absf(at.x - service.x) < 0.3 and absf(at.z - service.z) < 0.6,
		"Marta stops centred in front of the counter (at %s, service %s)" % [_flat(at), _flat(service)])
	check(nearest >= MIN_GAP, "Marta does not overlap %s (%.2f m)" % [nearest_name, nearest])


func _standing_others(scene: Node) -> Dictionary:
	var found := {}
	var story = scene.story
	if scene.actor.is_visible_in_tree():
		found["visitor"] = scene.actor.global_position
	for actor_name in ["boris", "godofredo", "tiao"]:
		var actor = story.get(actor_name)
		if actor and is_instance_valid(actor) and actor.ground.is_visible_in_tree():
			found[actor_name] = actor.ground.global_position
	var index := 0
	for queued in scene.waiting_line._actors:
		if is_instance_valid(queued) and queued.is_visible_in_tree():
			found["queue%d" % index] = queued.global_position
		index += 1
	if scene.returns.actor and scene.returns.actor.ground.is_visible_in_tree():
		found["return"] = scene.returns.actor.ground.global_position
	index = 0
	for extra in scene.ambient._extras:
		if is_instance_valid(extra.ground) and extra.ground.is_visible_in_tree():
			found["extra%d" % index] = extra.ground.global_position
		index += 1
	return found


func _flat(at: Vector3) -> String:
	return "(%.2f,%.2f)" % [at.x, at.z]


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)


func _frames(count: int) -> void:
	for i in count:
		await process_frame
