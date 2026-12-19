extends SceneTree
## Run with --headless --fixed-fps 60 --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_chase_test.gd
## A perseguição pela cena real, por teclas e com física: vantagem, desfechos exclusivos, stamina,
## paredes e vários ticks de física. As linhas CHASE_METRIC trazem as margens medidas.

const SCRIPT_DOC := "res://docs/game-design/Elevator_Protocol_Roteiro_v4_1.md"
const TICKS: Array[int] = [30, 60, 144]

# Coordenadas locais ao Subsolo, no plano XZ.
const DOORSIDE := Vector2(15, 9.3)
const AT_GODOFREDO := Vector2(19, 17.6)
const AT_SHOVEL := Vector2(15.4, 15.4)
const BEHIND_MARTA := Vector2(17.8, 13.9)
const ROOM_CORNER := Vector2(15, 8.6)
## Rota "razoável": pelo meio do corredor, sem cortar a curva.
const CENTER_ROUTE: Array[Vector2] = [Vector2(13, 12.75), Vector2(0, 12.75), Vector2(0, 0.5)]
## Rota quase mínima: corta a curva a 0,6 m da quina interna. Miras mais próximas da quina são
## cobertas por day5_corner_test.gd.
const TIGHT_ROUTE: Array[Vector2] = [Vector2(0.85, 11.95), Vector2(0, 0.5)]
const WAYPOINT_REACHED := 0.2
const E3_DOOR := Vector2(0, -0.1)
## D5-AJUSTES: velocidade de Boris na perseguição (equilíbrio com a barra de 3 s).
const BORIS_SPEED := 4.3

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D
var chaser: Node
var escaped_count: int = 0
var captured_count: int = 0
var scene_escaped: int = 0
var scene_captured: int = 0
var max_step: float = 0.0
var wall_hits: int = 0
var _wall_query := PhysicsShapeQueryParameters3D.new()
var _finished: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _key(code: Key, pressed: bool = true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event)


func _press_e() -> void:
	_key(KEY_E)
	_key(KEY_E, false)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _local(point: Vector3) -> Vector2:
	var local: Vector3 = scene.subsolo.to_local(point)
	return Vector2(local.x, local.z)


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	await _frames(4)


func _face(point: Vector2) -> void:
	var offset: Vector2 = point - _local(player.global_position)
	player.rotation.y = atan2(-offset.x, -offset.y)


func _run() -> void:
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	Engine.physics_ticks_per_second = 60
	for frame in 5:
		await process_frame
	print("DAY5_CHASE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	_check(_thought_in_script(), "PRECISO CORRER! igual ao roteiro, D5-07")
	await _full_flow()
	for ticks in TICKS:
		await _head_start(ticks)
		var runner: Dictionary = await _flee(
			ticks, "corre, reação 0,5 s", CENTER_ROUTE, 0.5, true, 1.0
		)
		_check(runner["outcome"] == "escaped", "Correndo, foge @%d" % ticks)
		# D5-AJUSTES: com a barra de 3 s, um só uso tem pouca folga; 1 s de reação a mais custa a
		# fuga (os 2 usos estão em day5_escape_test.gd).
		var late: Dictionary = await _flee(
			ticks, "corre, reação 1,0 s", CENTER_ROUTE, 1.0, true, 1.0
		)
		_check(
			late["outcome"] == "captured",
			"Um só uso com 1 s de reação é pega (pouca folga) @%d" % ticks
		)
		var walker: Dictionary = await _flee(
			ticks, "só anda, sem reação", TIGHT_ROUTE, 0.0, false, 1.0
		)
		_check(
			walker["outcome"] == "captured", "Só andando, mesmo na rota ideal, é pega @%d" % ticks
		)
		var spent: Dictionary = await _flee(ticks, "stamina esgotada", CENTER_ROUTE, 0.5, true, 0.0)
		_check(
			spent["outcome"] == "captured", "Stamina esgotada com Shift preso é pega @%d" % ticks
		)
		var idle: Dictionary = await _flee(ticks, "parada", [], 0.0, false, 1.0)
		_check(idle["outcome"] == "captured", "Parada é pega @%d" % ticks)
		if ticks == 60:
			for amount: float in [0.1, 0.2, 0.3, 0.5]:
				await _flee(
					ticks, "stamina %d%%" % roundi(amount * 100), CENTER_ROUTE, 0.5, true, amount
				)
		await _exclusive(ticks)
	_check(
		max_step <= BORIS_SPEED / 30.0 + 0.0001,
		"Boris nunca anda mais que %.1f m/s × tick: %.4f" % [BORIS_SPEED, max_step]
	)
	_check(wall_hits == 0, "Boris nunca entra em parede ou obstáculo (%d)" % wall_hits)
	_finished = true


func _thought_in_script() -> bool:
	var text := FileAccess.get_file_as_string(SCRIPT_DOC)
	var start := text.find("### D5-07")
	var section := text.substr(start, text.find("### D5-FR") - start)
	return (
		section.contains('> "%s"' % chaser_thought())
		and chaser_thought() == chaser_thought().to_upper()
	)


func chaser_thought() -> String:
	return load("res://src/gameplay/day5/scripts/day5_lines.gd").CHASE_THOUGHT


func _open(ticks: int) -> void:
	Engine.physics_ticks_per_second = ticks
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	chaser = scene.chaser
	# D5-CENA: na fuga a encenação do final leva a jogadora até a cabine do E3 (day5_finale_test e
	# day5_epilogue_test). Aqui vale só o contrato da perseguição: depois do desfecho, W e E não a
	# movem. Sem a encenação, a posição medida é só a dos controles.
	var finale: Node = scene.get_node("Finale")
	scene.escaped.disconnect(finale._on_escaped)
	escaped_count = 0
	captured_count = 0
	scene_escaped = 0
	scene_captured = 0
	chaser.escaped.connect(func() -> void: escaped_count += 1)
	chaser.captured.connect(func() -> void: captured_count += 1)
	scene.escaped.connect(func() -> void: scene_escaped += 1)
	scene.captured.connect(func() -> void: scene_captured += 1)
	var sphere := SphereShape3D.new()
	sphere.radius = 0.2
	_wall_query.shape = sphere
	_wall_query.exclude = [player.get_rid(), room.boris.get_node("Body").get_rid()]
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	await _place(DOORSIDE)
	scene._arrive()
	await _frames(5)


func _close() -> void:
	for code: Key in [KEY_W, KEY_SHIFT]:
		_key(code, false)
	scene.queue_free()
	for frame in 5:
		await process_frame


## Atalho até o golpe: estado da sala depois da saída de Tião, jogadora atrás de Marta.
func _strike() -> void:
	room.tiao.hide()
	room.tiao.get_node("Body/CollisionShape3D").disabled = true
	room.step = room.Step.APPROACH
	await _place(BEHIND_MARTA)
	_face(BEHIND_MARTA + Vector2(1, 0))
	room._finish_strike()


func _watch_boris(before: Vector3) -> void:
	var after: Vector3 = room.boris.global_position
	max_step = maxf(max_step, Vector2(after.x - before.x, after.z - before.z).length())
	_wall_query.transform = Transform3D(Basis.IDENTITY, after + Vector3.UP * 0.9)
	var space: PhysicsDirectSpaceState3D = room.boris.get_world_3d().direct_space_state
	if not space.intersect_shape(_wall_query, 1).is_empty():
		wall_hits += 1


## Caminho que falta da jogadora até a janela do E: rota restante até a porta, menos o alcance.
func _left_to_window(route: Array[Vector2], waypoint: int) -> float:
	var here: Vector2 = _local(player.global_position)
	var total: float = 0.0
	for index in range(waypoint, route.size()):
		total += here.distance_to(route[index])
		here = route[index]
	total += here.distance_to(E3_DOOR)
	return maxf(total - chaser.escape_range, 0.0)


func _flee(
	ticks: int, label: String, route: Array, reaction: float, sprint: bool, stamina: float
) -> Dictionary:
	await _open(ticks)
	player.stamina.value = stamina
	player.stamina.exhausted = stamina <= 0.0
	await _strike()
	var path: Array[Vector2] = []
	path.assign(route)
	var waypoint: int = 0
	var moving := false
	var report := {"outcome": "none"}
	var slowest_exhausted: float = 99.0
	var in_window := false
	while chaser.is_active() and chaser.elapsed < 40.0:
		var before: Vector3 = room.boris.global_position
		await physics_frame
		_watch_boris(before)
		if not chaser.is_active():
			break
		if path.is_empty() or chaser.elapsed < reaction:
			continue
		if not moving:
			moving = true
			_key(KEY_W)
			if sprint:
				_key(KEY_SHIFT)
		if (
			waypoint < path.size() - 1
			and _local(player.global_position).distance_to(path[waypoint]) < WAYPOINT_REACHED
		):
			waypoint += 1
		_face(path[waypoint])
		if player.stamina.exhausted:
			var flat := Vector2(player.velocity.x, player.velocity.z).length()
			if flat > 0.1:
				slowest_exhausted = minf(slowest_exhausted, flat)
		# O prompt acompanha a janela um tick depois (Day5 processa antes da Player): E no tick
		# seguinte à chegada, como um jogador que vê o aviso.
		if in_window and chaser.can_escape():
			_check(scene.hud.prompt.visible, "Prompt na janela do E3 (%s @%d)" % [label, ticks])
			report["pursuit"] = chaser.pursuit_distance()
			report["straight"] = (
				Vector2(
					room.boris.global_position.x - player.global_position.x,
					room.boris.global_position.z - player.global_position.z
				)
				. length()
			)
			_press_e()
		in_window = chaser.can_escape()
	report["time"] = chaser.elapsed
	if chaser.state == chaser.State.ESCAPED:
		report["outcome"] = "escaped"
		report["margin"] = (report["pursuit"] - chaser.capture_range) / chaser.speed
		print(
			(
				(
					"CHASE_METRIC ticks=%d %s: FOGE em %.3f s; Boris a %.2f m em linha reta, %.2f m"
					+ " pelo caminho; margem %.3f s"
				)
				% [
					ticks,
					label,
					report["time"],
					report["straight"],
					report["pursuit"],
					report["margin"]
				]
			)
		)
	elif chaser.state == chaser.State.CAPTURED:
		report["outcome"] = "captured"
		report["left"] = _left_to_window(path, waypoint) if not path.is_empty() else -1.0
		print(
			(
				"CHASE_METRIC ticks=%d %s: PEGA em %.3f s; faltavam %.2f m até a janela do E"
				% [ticks, label, report["time"], report["left"]]
			)
		)
	if stamina <= 0.0 and sprint:
		_check(
			absf(slowest_exhausted - 3.0) < 0.05,
			"Esgotada anda a 3 m/s com Shift preso @%d (%.3f)" % [ticks, slowest_exhausted]
		)
	_check(escaped_count + captured_count == 1, "Um só desfecho (%s @%d)" % [label, ticks])
	_check(
		scene_escaped == escaped_count and scene_captured == captured_count,
		"Day5 repassa o desfecho (%s @%d)" % [label, ticks]
	)
	await _check_locked(label, ticks)
	await _close()
	return report


## Depois do desfecho: controles travados, Boris parado, nenhum sinal novo.
func _check_locked(label: String, ticks: int) -> void:
	var tag := " (%s @%d)" % [label, ticks]
	var at: Vector3 = player.global_position
	var boris_at: Vector3 = room.boris.global_position
	_key(KEY_W)
	await _frames(ticks / 2)
	_press_e()
	await _frames(ticks / 2)
	_key(KEY_W, false)
	_check(player.locked, "Jogadora travada" + tag)
	_check(
		Vector2(player.global_position.x - at.x, player.global_position.z - at.z).length() < 0.001,
		"W não move depois do desfecho" + tag
	)
	_check(room.boris.global_position == boris_at, "Boris parado depois do desfecho" + tag)
	_check(not scene.hud.prompt.visible, "Sem prompt depois do desfecho" + tag)
	_check(escaped_count + captured_count == 1, "Nenhum desfecho a mais depois de 1 s" + tag)


func _head_start(ticks: int) -> void:
	await _open(ticks)
	await _strike()
	var origin: Vector3 = room.boris.global_position
	await _place(ROOM_CORNER)
	_check(chaser.state == chaser.State.HEAD_START, "Vantagem começa no chase_ready @%d" % ticks)
	_check(scene.hud.thought.visible, "Pensamento visível na largada @%d" % ticks)
	_check(scene.hud.thought.text == chaser_thought(), "Texto do pensamento @%d" % ticks)
	var dt: float = 1.0 / ticks
	var still_at: float = 0.0
	var first_move: float = -1.0
	var thought_wrong: int = 0
	while chaser.is_active() and chaser.elapsed < 3.0:
		await physics_frame
		var expected_visible: bool = chaser.elapsed < chaser.thought_time
		if (
			absf(chaser.elapsed - chaser.thought_time) > dt
			and (scene.hud.thought.visible != expected_visible)
		):
			thought_wrong += 1
		if room.boris.global_position == origin:
			still_at = chaser.elapsed
		elif first_move < 0.0:
			first_move = chaser.elapsed
			var moved: float = room.boris.global_position.distance_to(origin)
			_check(
				absf(moved - BORIS_SPEED * (chaser.elapsed - 2.0)) < 0.0001,
				"No tick da largada só anda o que passou dos 2 s @%d" % ticks
			)
	_check(still_at <= 2.000001 and still_at > 2.0 - dt - 0.0001, "Parado até 2 s @%d" % ticks)
	_check(first_move > 1.999999 and first_move < 2.0 + dt + 0.0001, "Começa aos 2 s @%d" % ticks)
	_check(thought_wrong == 0, "Pensamento até 2,5 s e depois some @%d" % ticks)
	_check(chaser.state == chaser.State.CHASING, "Persegue depois da vantagem @%d" % ticks)
	var moved_by_3: float = room.boris.global_position.distance_to(origin)
	_check(
		absf(moved_by_3 - BORIS_SPEED * (chaser.elapsed - 2.0)) < 0.0001,
		"%.1f m/s em linha reta @%d" % [BORIS_SPEED, ticks]
	)
	_check(
		absf(room.boris_speed - BORIS_SPEED) < 0.001,
		"Animação recebe %.1f m/s @%d" % [BORIS_SPEED, ticks]
	)
	print(
		(
			"CHASE_METRIC ticks=%d vantagem: parado até %.4f s, anda a partir de %.4f s"
			% [ticks, still_at, first_move]
		)
	)
	# Uma segunda emissão de chase_ready não reinicia.
	var elapsed: float = chaser.elapsed
	room.chase_ready.emit()
	_check(chaser.elapsed == elapsed, "chase_ready repetido não reinicia @%d" % ticks)
	await _close()


## Fuga e captura válidas ao mesmo tempo, nas duas ordens: só uma vence, uma vez.
func _exclusive(ticks: int) -> void:
	for escape_first: bool in [true, false]:
		var tag := " (%s primeiro @%d)" % ["E" if escape_first else "Boris", ticks]
		await _open(ticks)
		await _strike()
		await _frames(ceili(2.1 * ticks))
		await _place(Vector2(0, 0.6))
		room.boris.global_position = scene.subsolo.to_global(Vector3(0, 0, 1.3))
		_check(chaser.can_escape(), "Na janela" + tag)
		if escape_first:
			_press_e()
		await _frames(2)
		_press_e()
		await _frames(ticks)
		_check(escaped_count + captured_count == 1, "Exatamente um desfecho" + tag)
		var expected: int = chaser.State.ESCAPED if escape_first else chaser.State.CAPTURED
		_check(chaser.state == expected, "Vence quem veio antes" + tag)
		_check(
			escaped_count == (1 if escape_first else 0),
			"escaped %d vez(es)%s" % [escaped_count, tag]
		)
		chaser.start()
		chaser.escape()
		await _frames(5)
		_check(chaser.state == expected, "start/escape depois do fim não mudam nada" + tag)
		_check(escaped_count + captured_count == 1, "Sinal continua único" + tag)
		await _close()


## O caminho normal: E nas três etapas da sala, golpe, chase_ready e fuga correndo.
func _full_flow() -> void:
	await _open(60)
	_check(
		(
			chaser.footsteps_sound == null
			and chaser.capture_sound == null
			and chaser.tension_music == null
		),
		"Slots de som vazios"
	)
	_check(
		chaser.speed == BORIS_SPEED and chaser.head_start == 2.0,
		"Boris a 4,3 m/s (D5-AJUSTES) e vantagem de 2 s do roteiro"
	)
	_check(player.walk_speed == 3.0 and player.run_speed == 5.0, "Jogadora a 3 e 5 m/s")
	_check(
		player.stamina.drain_time == 3.0 and player.stamina.recover_time == 15.0,
		"Sprint contínuo de 3 s e recarga de 15 s (D5-AJUSTES)"
	)
	room.line_base_time = 0.1
	room.reading_speed = 500.0
	room.pause_scale = 0.05
	room.tiao_speed = 5.0
	await _place(DOORSIDE)
	for frame in 1200:
		if room.step == room.Step.RESCUE:
			break
		await physics_frame
	_check(room.step == room.Step.RESCUE, "Sala chega ao resgate")
	_check(chaser.state == chaser.State.IDLE, "Sem perseguição antes do golpe")
	await _place(BEHIND_MARTA)
	_press_e()
	await _frames(3)
	_check(chaser.state == chaser.State.IDLE, "E atrás de Marta antes do resgate não inicia nada")
	await _place(AT_GODOFREDO)
	_press_e()
	await _place(AT_SHOVEL)
	_press_e()
	await _place(BEHIND_MARTA)
	_face(BEHIND_MARTA + Vector2(1, 0))
	_press_e()
	await _frames(3)
	_check(room.step == room.Step.STRIKING, "Golpe em curso")
	_check(chaser.state == chaser.State.IDLE, "Sem perseguição durante o golpe")
	for frame in 120:
		if chaser.state != chaser.State.IDLE:
			break
		await physics_frame
	_check(room.step == room.Step.DONE, "Golpe terminou")
	_check(chaser.state == chaser.State.HEAD_START, "chase_ready do golpe inicia a vantagem")
	_check(scene.hud.thought.text == chaser_thought(), "PRECISO CORRER! na tela")
	_key(KEY_W)
	_key(KEY_SHIFT)
	var waypoint: int = 0
	while chaser.is_active() and chaser.elapsed < 30.0:
		await physics_frame
		if (
			waypoint < CENTER_ROUTE.size() - 1
			and (
				_local(player.global_position).distance_to(CENTER_ROUTE[waypoint])
				< WAYPOINT_REACHED
			)
		):
			waypoint += 1
		_face(CENTER_ROUTE[waypoint])
		if chaser.can_escape():
			_press_e()
	_check(chaser.state == chaser.State.ESCAPED, "Fluxo completo: foge correndo")
	_check(scene_escaped == 1 and scene_captured == 0, "Day5 emite escaped uma vez")
	await _close()
