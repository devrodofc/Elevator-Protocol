extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_alert_test.gd
## D5-CENA item 5: perto demais de Boris, de Tião ou da frente de Marta (alert_range), Boris grita
## "EI VOCÊ!" (balão preso a ele), corre até a jogadora e a alcança: Game Over com "Tentar
## novamente". Fora do raio, por trás de Marta (golpe), na rota furtiva, antes da chegada, no golpe
## e depois que a perseguição começou: nada.

const Lines := preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const DOORSIDE := Vector2(15, 9.3)
const AT_GODOFREDO := Vector2(19, 16.5)
const AT_SHOVEL := Vector2(15.4, 15.4)
const BEHIND_MARTA := Vector2(17.8, 13.9)
## Rota furtiva pretendida, na ordem: entra, solta Godofredo, pega a pá, chega por trás de Marta.
const STEALTH_ROUTE: Array[Vector2] = [
	Vector2(13, 12.75), DOORSIDE, AT_GODOFREDO, AT_SHOVEL, BEHIND_MARTA
]

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D
var chaser: Node
var finale: Node
var alerts: int = 0
var captures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _until(condition: Callable, frames: int = 600) -> bool:
	for frame in frames:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _before_arrival()
	await _caught_near("Boris", func() -> Vector2: return _flat(room.boris) + Vector2(-1.2, 0.0))
	await _caught_near("Tião", func() -> Vector2: return _flat(room.tiao) + Vector2(-1.0, 0.0))
	await _caught_near(
		"frente de Marta", func() -> Vector2: return _flat(room.marta) + Vector2(1.2, 0)
	)
	await _outside_radius()
	await _stealth_route()
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_ALERT_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _open(arrive: bool = true) -> void:
	if is_instance_valid(scene):
		scene.free()
	alerts = 0
	captures = 0
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	chaser = scene.chaser
	finale = scene.get_node("Finale")
	finale.navigate = false
	finale.turn_time = 0.1
	finale.hold_time = 0.1
	finale.fade_time = 0.1
	room.line_base_time = 1000.0
	chaser.alerted.connect(func() -> void: alerts += 1)
	chaser.captured.connect(func() -> void: captures += 1)
	await _frames(5)
	if arrive:
		scene.stage = scene.Stage.SUBSOLO
		scene._arrive()
		await _frames(5)


func _flat(actor: Node3D) -> Vector2:
	var at: Vector3 = scene.subsolo.to_local(actor.global_position)
	return Vector2(at.x, at.z)


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	await _frames(4)


## Entra na sala (a discussão começa) e vai a `point`, calculado com a cena já aberta.
func _enter_and_go(point: Vector2) -> void:
	await _place(DOORSIDE)
	await _until(func() -> bool: return room.step == room.Step.DISCUSSION, 60)
	await _place(point)


func _before_arrival() -> void:
	await _open(false)
	await _place(_flat(room.boris) + Vector2(-1.0, 0.0))
	await _frames(30)
	_check(alerts == 0 and chaser.state == chaser.State.IDLE, "Antes da chegada (descida): nada")
	_check(chaser.alert_range == 1.6, "Raio do alerta 1,6 m")


func _caught_near(label: String, where: Callable) -> void:
	await _open()
	await _enter_and_go(where.call())
	_check(alerts == 1, "Dentro do raio dispara: " + label)
	_check(chaser.state == chaser.State.ALERTED, "Estado de alerta: " + label)
	_check(player.locked, "Jogadora travada no grito: " + label)
	_check(room.boris_alerted and not room.is_static(room.boris), "Boris sai da pose: " + label)
	var speech: Node = scene.hud.speech
	_check(speech.text == Lines.ALERT, "Grito EI VOCÊ!: " + label)
	_check(speech.actor == room.boris, "Balão preso a Boris: " + label)
	_check(speech.speaker == tr("Boris"), "Falante Boris: " + label)
	var start: float = _flat(room.boris).distance_to(_flat(player))
	await _frames(int(chaser.alert_delay * 60.0) + 12)
	var moved: float = start - _flat(room.boris).distance_to(_flat(player))
	_check(moved > 0.3 or captures == 1, "Boris corre até a jogadora: " + label)
	_check(await _until(func() -> bool: return captures == 1, 300), "Boris a alcança: " + label)
	_check(chaser.state == chaser.State.CAPTURED, "Captura: " + label)
	_check(finale.ending == Selector.Ending.BAD, "Final ruim: " + label)
	_check(await _until(func() -> bool: return finale.screen != null, 400), "Game Over: " + label)
	_check(finale.screen._retry.visible, "Tentar novamente: " + label)
	var retries: Array[int] = [0]
	finale.retry_requested.connect(func() -> void: retries[0] += 1)
	await _until(func() -> bool: return not finale.screen.is_fading(), 200)
	finale.screen._retry.pressed.emit()
	_check(retries[0] == 1, "Tentar novamente reabre o Dia 5: " + label)
	_check(alerts == 1, "Um só grito: " + label)


func _outside_radius() -> void:
	await _open()
	# Perto, mas fora do raio de Boris e de Tião, e por trás/ao lado de Marta.
	var boris := _flat(room.boris)
	for point: Vector2 in [
		boris + Vector2(-1.8, 0.0),
		_flat(room.tiao) + Vector2(-1.75, 0.0),
		_flat(room.marta) + Vector2(-1.2, 0.0),
		_flat(room.marta) + Vector2(0.0, 1.25)
	]:
		await _enter_and_go(point)
		await _frames(10)
		_check(alerts == 0, "Fora do raio não dispara em %s" % point)
	_check(chaser.state == chaser.State.IDLE, "Sem alerta fora do raio")


## A fase pela rota pretendida, com o alerta ligado: nenhum grito até a perseguição; perto de
## Boris no golpe e na perseguição, nada de alerta.
func _stealth_route() -> void:
	await _open()
	room.line_base_time = 0.3
	room.reading_speed = 500.0
	room.pause_scale = 0.05
	room.tiao_speed = 5.0
	var closest := INF
	for i in STEALTH_ROUTE.size() - 1:
		for t in 21:
			var point: Vector2 = STEALTH_ROUTE[i].lerp(STEALTH_ROUTE[i + 1], t / 20.0)
			# Tião já saiu quando a jogadora vai a Godofredo (o resgate espera a saída dele).
			if i >= 1:
				room.tiao.visible = false
			var global: Vector3 = scene.subsolo.to_global(Vector3(point.x, 0.0, point.y))
			closest = minf(closest, chaser.alert_distance(global))
	room.tiao.visible = true
	_check(closest >= chaser.alert_range, "Rota furtiva fora do raio (mín. %.2f m)" % closest)
	await _place(DOORSIDE)
	_check(await _until(func() -> bool: return room.step == room.Step.RESCUE, 1200), "Tião sai")
	await _place(AT_GODOFREDO)
	_check(room.interact(), "Solta Godofredo")
	await _place(AT_SHOVEL)
	_check(room.interact(), "Pega a pá")
	await _place(BEHIND_MARTA)
	_check(room.interact(), "Golpe por trás")
	# No golpe: mesmo diante de Boris, nada.
	await _place(_flat(room.boris) + Vector2(-1.0, 0.0))
	await _frames(5)
	_check(alerts == 0, "No golpe não dispara")
	_check(
		await _until(func() -> bool: return chaser.state == chaser.State.HEAD_START, 200),
		"Perseguição normal começa"
	)
	await _frames(10)
	_check(alerts == 0 and chaser.state != chaser.State.ALERTED, "Depois da perseguição: nada")
	_check(alerts == 0, "A rota normal não dispara o alerta")
