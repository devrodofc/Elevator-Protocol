extends SceneTree
## Câmera parada na gameplay: sem respiração (effect_rotation) em nenhum caminho de entrada.
## Os choques pontuais continuam e o Prólogo mantém o passo. Jogadora parada, 600 quadros cada.
## godot --headless --fixed-fps 60 --path . \
##   -s res://src/gameplay/reception_25d/tests/reception_still_camera_test.gd
## Em ambiente isolado: ELEVATOR_QA_DIR, ELEVATOR_REPLAY_QA_DIR e XDG_* absolutos.

const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const PROLOGUE := "res://src/gameplay/prologue/prologue.tscn"
const TUTORIAL := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const GAME := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SCHEDULE := "res://src/gameplay/schedules/day%d.tres"
const FRAMES := 600
const EPSILON := 0.000001

var checks := 0
var failures := 0
var _run: Node
var _transition: Node
var _cheat: Node


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	_run = root.get_node("CampaignRun")
	_transition = root.get_node("SceneTransition")
	_cheat = root.get_node("CheatMenu")
	await _frames(10)
	_check(await _direct_scenes(), "cenário: cenas diretas (tutorial e Dias 1–4)")
	_check(await _from_saves(), "cenário: save e Continuar (tutorial e Dias 1–4)")
	_check(await _from_jump(), "cenário: /jump e CheatMenu")
	_check(await _pause_and_book(), "cenário: retomada da pausa e livro de regras")
	_check(await _shift_retry(), "cenário: retry de turno")
	_check(await _continuous_run(), "cenário: Novo jogo e run contínua")
	_check(await _shocks_still_move(), "cenário: choques pontuais")
	_check(await _prologue_walk(), "cenário: passo do Prólogo")
	print("STILL_CAMERA_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _wait_scene(path: String, previous_id: int = 0) -> bool:
	for i in 3600:
		await process_frame
		var scene := current_scene
		if (
			scene
			and scene.scene_file_path == path
			and scene.get_instance_id() != previous_id
			and scene.is_node_ready()
			and not _transition.is_busy()
		):
			await _frames(5)
			return true
	return false


func _camera(scene: Node) -> Camera3D:
	return scene.get_node("RoomViewport/Room/ReceptionCamera")


## 600 quadros com a jogadora parada: effect_rotation e a rotação efetiva ficam no repouso.
func _still(label: String, camera: Camera3D = null) -> bool:
	if camera == null:
		camera = _camera(current_scene)
	var first := camera.rotation
	var spread := 0.0
	var effect := 0.0
	for i in FRAMES:
		await process_frame
		spread = maxf(spread, (camera.rotation - first).length())
		effect = maxf(effect, camera.effect_rotation.length())
	_check(effect == 0.0, "%s: effect_rotation = 0 (máx %.6f)" % [label, effect])
	_check(spread < EPSILON, "%s: rotação efetiva parada (variação %.6f)" % [label, spread])
	return effect == 0.0 and spread < EPSILON


func _to_menu() -> bool:
	paused = false
	var previous := current_scene.get_instance_id() if current_scene else 0
	root.get_node("Dialogue").clear_dialogue()
	change_scene_to_file(URBAN)
	return await _wait_scene(URBAN, previous)


func _store_at(day: int) -> CampaignSaveStore:
	## day 0 = checkpoint do tutorial; day N = checkpoint do Dia N.
	var directory := DirAccess.create_temp("elevator-still-camera", true)
	var store := CampaignSaveStore.new(directory.get_current_dir())
	var result := store.create_campaign(1, true)
	for previous in day:
		var history := {} if previous == 0 else {"day": previous}
		result = store.register_checkpoint(1, CampaignSaveStore.CHECKPOINTS[previous + 2], history)
	_check(result.error == OK, "fixture: save no checkpoint %d" % day)
	return store


func _direct_scenes() -> bool:
	for entry in ["tutorial", 1, 2, 3, 4]:
		var scene: Node = load(TUTORIAL if entry is String else GAME).instantiate()
		if entry is int:
			scene.dia_em_andamento = load(SCHEDULE % entry)
		root.add_child(scene)
		current_scene = scene
		await _frames(5)
		_check(not scene.director.breathing, "cena direta %s: director sem respiração" % [entry])
		await _still("cena direta %s" % [entry])
		scene.dia_em_andamento = null
		scene.queue_free()
		await _frames(3)
	return true


func _from_saves() -> bool:
	for day in 5:
		if not await _to_menu():
			return false
		var path := TUTORIAL if day == 0 else GAME
		var label := "save no tutorial" if day == 0 else "save no Dia %d" % day
		if _run.continue_slot(1, _store_at(day)).error != OK or not await _wait_scene(path):
			return false
		await _still(label)
	return true


func _from_jump() -> bool:
	for entry in ["Tutorial", "Dia 1", "Dia 2", "Dia 3", "Dia 4"]:
		if not await _to_menu():
			return false
		root.get_node("DevConsole").execute("/jump")
		if not _cheat.is_open():
			return false
		var previous := current_scene.get_instance_id()
		var pressed := false
		for button: Button in _cheat.find_children("*", "Button", true, false):
			if button.text == entry and not button.disabled:
				button.pressed.emit()
				pressed = true
				break
		if (
			not pressed
			or not await _wait_scene(TUTORIAL if entry == "Tutorial" else GAME, previous)
		):
			return false
		await _still("/jump %s" % entry)
	return true


func _pause_and_book() -> bool:
	for day in [1, 3, 4]:
		var scene: Node = load(GAME).instantiate()
		scene.dia_em_andamento = load(SCHEDULE % day)
		root.add_child(scene)
		current_scene = scene
		await _frames(10)
		var camera := _camera(scene)
		var pause := scene.get_node("Pause")
		pause.pause_game()
		await _frames(30)
		pause.resume_game()
		_check(not paused, "Dia %d: pausa retomada" % day)
		await _still("Dia %d após retomar a pausa" % day)
		# Livro de regras: a câmera para enquanto aberto e não pula ao fechar.
		var before := camera.rotation
		_check(scene.desk.modal.open("book"), "Dia %d: livro abre" % day)
		await _frames(235)
		scene.desk.modal.close(true)
		var jump := 0.0
		for i in 5:
			await process_frame
			jump = maxf(jump, (camera.rotation - before).length())
		_check(
			jump < EPSILON and camera.effect_rotation == Vector3.ZERO,
			"Dia %d: sem pulo ao fechar o livro (%.6f)" % [day, jump]
		)
		await _still("Dia %d depois do livro" % day)
		scene.dia_em_andamento = null
		scene.queue_free()
		await _frames(3)
	return true


func _shift_retry() -> bool:
	if (
		not await _to_menu()
		or _run.continue_slot(1, _store_at(2)).error != OK
		or not await _wait_scene(GAME)
	):
		return false
	var previous := current_scene.get_instance_id()
	current_scene._restart_shift()
	if not await _wait_scene(GAME, previous):
		return false
	await _still("Dia 2 após retry de turno")
	return true


func _continuous_run() -> bool:
	if not await _to_menu():
		return false
	var directory := DirAccess.create_temp("elevator-still-camera-new", true)
	var store := CampaignSaveStore.new(directory.get_current_dir())
	if _run.start_new_campaign(1, store).error != OK or not await _wait_scene(PROLOGUE):
		return false
	var previous := current_scene.get_instance_id()
	current_scene.skip()
	if not await _wait_scene(TUTORIAL, previous):
		return false
	await _still("tutorial pós-corte do Prólogo")
	current_scene._finish_tutorial()
	await _frames(5)
	await _still("Dia 1 após o tutorial pós-corte")
	var scene := current_scene
	previous = scene.get_instance_id()
	scene.session._state = scene.session.State.CONCLUDING
	scene._commit_shift(
		scene.session.generation,
		scene.session.schedule_config.proximo_dia,
		scene.story.day_result()
	)
	if not await _wait_scene(GAME, previous):
		return false
	await _still("Dia 2 na run contínua")
	return true


func _shocks_still_move() -> bool:
	var scene: Node = load(GAME).instantiate()
	scene.dia_em_andamento = load(SCHEDULE % 2)
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	var camera := _camera(scene)
	scene.director.shake(0.12, 0.8)  # o mesmo choque do "knock" (_random_event)
	var knock := 0.0
	for i in 45:
		await process_frame
		knock = maxf(knock, maxf(absf(camera.h_offset), absf(camera.v_offset)))
	_check(knock > 0.0005, "knock ainda sacode a câmera (%.5f m)" % knock)
	await _frames(60)
	_check(camera.h_offset == 0.0 and camera.v_offset == 0.0, "o choque termina e a câmera volta")
	scene.director.basement_reached()
	var basement := 0.0
	for i in 60:
		await process_frame
		basement = maxf(basement, maxf(absf(camera.h_offset), absf(camera.v_offset)))
	_check(basement > knock, "basement_reached ainda sacode a câmera (%.5f m)" % basement)
	_check(camera.effect_rotation == Vector3.ZERO, "os choques não ligam a respiração")
	scene.dia_em_andamento = null
	scene.queue_free()
	await _frames(3)
	return true


func _prologue_walk() -> bool:
	if not await _to_menu():
		return false
	var previous := current_scene.get_instance_id()
	change_scene_to_file(PROLOGUE)
	if not await _wait_scene(PROLOGUE, previous):
		return false
	var camera: Camera3D = current_scene.camera
	var low := Vector3.INF
	var high := -Vector3.INF
	for i in FRAMES:
		await process_frame
		low = low.min(camera.rotation)
		high = high.max(camera.rotation)
	var spread := (high - low).length()
	_check(spread > 0.005, "o Prólogo continua com o passo da caminhada (%.4f rad)" % spread)
	return true
