extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_escape_test.gd
## D5-AJUSTES: a fuga pela cena real do Dia 5, com a encenação do final (sem trocar de cena).
##   - Porta do E3 no Subsolo: fecha quando a jogadora sai da cabine na chegada; na janela o aviso
##     "[E] Entrar no elevador"; o E abre a porta, a jogadora entra sozinha e a porta fecha.
##   - Boris continua andando e grita "NÃO!" (balão oficial, ~1 s) até a porta fechar e para diante
##     do E3; o balão dele fica atrás da porta (recorte pela fresta) e some com ela fechada.
##   - Equilíbrio (stamina 3 s): sem a barra é pega; 1 uso foge com pouca folga; 2 usos com folga.
## As linhas ESCAPE_METRIC trazem as medidas (rota, tempos, distâncias).

const Lines = preload("res://src/gameplay/day5/scripts/day5_lines.gd")
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const BEHIND_MARTA := Vector2(17.8, 13.9)
## Rota pelo meio do corredor (a de day5_chase_test) e a quase mínima, cortando a curva.
const CENTER_ROUTE: Array[Vector2] = [Vector2(13, 12.75), Vector2(0, 12.75), Vector2(0, 0.5)]
const TIGHT_ROUTE: Array[Vector2] = [Vector2(0.85, 11.95), Vector2(0, 0.5)]
const WAYPOINT_REACHED := 0.2
const E3_DOOR := Vector2(0, -0.1)
## Folga de Boris (pelo caminho, além do alcance de captura) quando o E é aceito. "1 uso bem
## feito" com reação de 0,5 s: pouca folga; 2 usos: folga confortável, bem maior que a de 1 uso.
const ONE_USE_MIN_MARGIN := 0.15
const ONE_USE_MAX_MARGIN := 1.0
const TWO_USES_MIN_MARGIN := 2.0
const TWO_USES_EXTRA_MARGIN := 1.5

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D
var chaser: Node
var finale: Node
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
	Engine.physics_ticks_per_second = 60
	TranslationServer.set_locale("pt_BR")
	root.get_node("CampaignState").reset()
	await _arrival_door()
	await _balance()
	await _staging()
	_check(_finished, "O cenário chegou ao fim")
	for frame in 5:
		await process_frame
	print("DAY5_ESCAPE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _open() -> void:
	if is_instance_valid(scene):
		scene.free()
	scene = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	chaser = scene.chaser
	finale = scene.get_node("Finale")
	finale.navigate = false
	await _frames(10)


func _close() -> void:
	for code: Key in [KEY_W, KEY_SHIFT]:
		_key(code, false)
	await _frames(2)
	scene.queue_free()
	scene = null
	for frame in 5:
		await process_frame


## Atalho até o golpe (como day5_chase_test): jogadora atrás de Marta, Tião fora.
func _strike() -> void:
	room.tiao.hide()
	room.tiao.get_node("Body/CollisionShape3D").disabled = true
	room.step = room.Step.APPROACH
	await _place(BEHIND_MARTA)
	_face(BEHIND_MARTA + Vector2(1, 0))
	room._finish_strike()


## Chegada: a porta abre, fica aberta enquanto ela está na cabine e fecha quando ela sai.
func _arrival_door() -> void:
	await _open()
	scene.start_in_subsolo()
	var door: AnimatableBody3D = scene.subsolo_door
	await _frames(70)
	_check(door.is_open(), "Porta do E3 abre na chegada")
	_check(not scene.hud.prompt.visible, "Sem aviso na cabine antes da perseguição")
	_key(KEY_W)
	var left_at: int = -1
	for frame in 240:
		await physics_frame
		if left_at < 0 and _local(player.global_position).y > scene.CABIN_EXIT_Z:
			left_at = frame
		if left_at >= 0 and door.is_closed():
			break
	_key(KEY_W, false)
	_check(left_at >= 0, "Jogadora sai da cabine andando")
	_check(door.is_closed(), "Porta do E3 fecha depois que ela sai da cabine")
	var gap: float = _local(player.global_position).y - (door.position.z + 0.05)
	_check(gap > 0.3, "A porta fecha atrás dela, sem empurrá-la (%.2f m)" % gap)
	# Voltar até a porta (fora da perseguição) não a reabre.
	_face(Vector2(0, -1.5))
	_key(KEY_W)
	await _frames(60)
	_key(KEY_W, false)
	_check(door.is_closed(), "Fechada fora da perseguição, mesmo com a jogadora junto dela")
	_check(not scene.hud.prompt.visible, "Sem aviso na porta fora da perseguição")
	await _close()


## Corre a fuga com `uses` usos da barra a partir de BEHIND_MARTA. 0: só anda; 1: corre até a
## barra esvaziar e anda; 2: depois anda até a recarga bastar para correr o resto (2º uso).
func _flee(route: Array[Vector2], uses: int, reaction: float, label: String) -> Dictionary:
	await _open()
	scene.stage = scene.Stage.SUBSOLO
	await _place(Vector2(15, 9.3))
	scene._arrive()
	await _frames(5)
	await _strike()
	var report := {"outcome": "none", "uses": 0, "second_use": 0.0}
	var waypoint: int = 0
	var moving := false
	var shift := false
	var walked: float = 0.0
	var last: Vector2 = _local(player.global_position)
	var in_window := false
	var exhausted_once := false
	var second_start: float = -1.0
	while chaser.is_active() and chaser.elapsed < 40.0:
		await physics_frame
		if not chaser.is_active():
			break
		var here: Vector2 = _local(player.global_position)
		walked += here.distance_to(last)
		last = here
		if chaser.elapsed < reaction:
			continue
		if not moving:
			moving = true
			_key(KEY_W)
			if uses > 0:
				_key(KEY_SHIFT)
				shift = true
				report["uses"] = 1
		if waypoint < route.size() - 1 and here.distance_to(route[waypoint]) < WAYPOINT_REACHED:
			waypoint += 1
		_face(route[waypoint])
		if shift and player.stamina.exhausted:
			_key(KEY_SHIFT, false)
			shift = false
			exhausted_once = true
		elif (
			uses >= 2
			and exhausted_once
			and not shift
			and second_start < 0.0
			and (
				_left(route, waypoint)
				<= player.run_speed * player.stamina.value * (player.stamina.drain_time)
			)
		):
			_key(KEY_SHIFT)
			shift = true
			second_start = chaser.elapsed
			report["uses"] = 2
		if in_window and chaser.can_escape():
			_check(
				scene.hud.prompt.visible and scene.hud.prompt.text == scene.hud.ESCAPE_PROMPT,
				"Aviso [E] Entrar no elevador na janela (%s)" % label
			)
			report["pursuit"] = chaser.pursuit_distance()
			report["time"] = chaser.elapsed
			report["walked"] = walked
			report["stamina"] = player.stamina.value
			_press_e()
		in_window = chaser.can_escape()
	if second_start >= 0.0:
		report["second_use"] = report.get("time", chaser.elapsed) - second_start
	if chaser.state == chaser.State.CAPTURED:
		report["outcome"] = "captured"
		report["time"] = chaser.elapsed
		report["left"] = _left(route, waypoint)
		print(
			(
				"ESCAPE_METRIC %s: PEGA em %.3f s; faltavam %.2f m até a janela; andou %.2f m"
				% [label, report["time"], report["left"], walked]
			)
		)
	elif chaser.state == chaser.State.ESCAPED:
		report["outcome"] = "escaped"
		report["margin_m"] = report["pursuit"] - chaser.capture_range
		report["margin_s"] = report["margin_m"] / chaser.speed
		await _after_escape(report, label)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	await _close()
	return report


## Do E aceito até a porta fechar com a jogadora dentro: tempos e Boris.
func _after_escape(report: Dictionary, label: String) -> void:
	var door: AnimatableBody3D = scene.subsolo_door
	var frames: int = 0
	var closing_seen := false
	while frames < 900:
		await physics_frame
		frames += 1
		if door.target == 0.0 and door.openness < 1.0:
			closing_seen = true
		if closing_seen and door.is_closed():
			break
	report["close_after"] = frames / 60.0
	report["closed_at"] = report["time"] + report["close_after"]
	var boris: Vector2 = _local(room.boris.global_position)
	report["boris_door"] = boris.distance_to(E3_DOOR)
	_check(chaser.state == chaser.State.ESCAPED, "Sem captura depois do E (%s)" % label)
	_check(
		scene.is_in_subsolo_cabin(player.global_position),
		"Jogadora dentro da cabine com a porta fechada (%s)" % label
	)
	_check(boris.y > scene.DOORWAY_OUTER_Z, "Boris do lado de fora da porta fechada (%s)" % label)
	print(
		(
			(
				"ESCAPE_METRIC %s: E aceito em %.3f s (rota percorrida %.2f m, barra %.2f, 2º uso %.2f"
				+ " s); Boris a %.2f m pelo caminho (folga %.2f m = %.3f s); porta fechada %.2f s"
				+ " depois (%.2f s), Boris a %.2f m da porta"
			)
			% [
				label,
				report["time"],
				report["walked"],
				report["stamina"],
				report["second_use"],
				report["pursuit"],
				report["margin_m"],
				report["margin_s"],
				report["close_after"],
				report["closed_at"],
				report["boris_door"],
			]
		)
	)


## Caminho que falta da jogadora até a janela do E.
func _left(route: Array[Vector2], waypoint: int) -> float:
	var here: Vector2 = _local(player.global_position)
	var total: float = 0.0
	for index in range(waypoint, route.size()):
		total += here.distance_to(route[index])
		here = route[index]
	total += here.distance_to(E3_DOOR)
	return maxf(total - chaser.escape_range, 0.0)


func _balance() -> void:
	var player_script: GDScript = load("res://src/gameplay/day5/scripts/day5_player.gd")
	var defaults: Node = player_script.new()
	_check(defaults.stamina_drain_time == 3.0, "Barra cheia esvazia em 3 s correndo")
	defaults.free()
	await _open()
	_check(player.stamina.drain_time == 3.0, "Stamina da cena: 3 s de corrida")
	# Barra cheia com Shift preso: 3 s de corrida a 5 m/s.
	scene.stage = scene.Stage.SUBSOLO
	await _place(Vector2(0, 2.0))
	_face(Vector2(0, 12.75))
	_key(KEY_W)
	_key(KEY_SHIFT)
	var ran: int = 0
	for frame in 300:
		await physics_frame
		if player.running:
			ran += 1
		if player.stamina.exhausted:
			break
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	_check(absi(ran - 180) <= 1, "Corre 3 s com a barra cheia (%d ticks)" % ran)
	await _close()

	for reaction: float in [0.0, 0.5]:
		var tag := "reação %.1f s" % reaction
		for route_name: String in ["centro", "curva fechada"]:
			var route: Array[Vector2] = CENTER_ROUTE if route_name == "centro" else TIGHT_ROUTE
			var walk: Dictionary = await _flee(
				route, 0, reaction, "0 usos, %s, %s" % [route_name, tag]
			)
			_check(walk["outcome"] == "captured", "Sem a barra é pega (%s, %s)" % [route_name, tag])
		var one: Dictionary = await _flee(CENTER_ROUTE, 1, reaction, "1 uso, centro, " + tag)
		_check(one["outcome"] == "escaped", "1 uso bem feito foge (%s)" % tag)
		if one["outcome"] == "escaped" and reaction > 0.0:
			_check(
				one["margin_m"] >= ONE_USE_MIN_MARGIN and one["margin_m"] <= ONE_USE_MAX_MARGIN,
				"1 uso: pouca folga (%.2f m, %s)" % [one["margin_m"], tag]
			)
		var two: Dictionary = await _flee(CENTER_ROUTE, 2, reaction, "2 usos, centro, " + tag)
		_check(two["outcome"] == "escaped" and two["uses"] == 2, "2 usos foge (%s)" % tag)
		if two["outcome"] == "escaped":
			_check(two["second_use"] > 0.5, "2º uso real da barra (%.2f s)" % two["second_use"])
			_check(
				(
					two["margin_m"] >= TWO_USES_MIN_MARGIN
					and two["margin_m"] >= one.get("margin_m", 0.0) + TWO_USES_EXTRA_MARGIN
				),
				"2 usos: folga confortável (%.2f m, %s)" % [two["margin_m"], tag]
			)


## Encenação da fuga: porta abre no E, entrada automática, porta fecha; Boris anda, grita "NÃO!"
## a cada ~1 s e para diante do E3; o balão dele vai sendo coberto pela porta.
func _staging() -> void:
	await _open()
	scene.stage = scene.Stage.SUBSOLO
	await _place(Vector2(15, 9.3))
	scene._arrive()
	await _frames(5)
	await _strike()
	await _frames(ceili(2.1 * 60))
	var door: AnimatableBody3D = scene.subsolo_door
	_check(door.is_closed(), "Porta fechada na perseguição")
	await _place(Vector2(0, 0.6))
	_face(Vector2(0, -1.5))
	room.boris.global_position = scene.subsolo.to_global(Vector3(0, 0, 9.0))
	await _frames(1)
	_check(chaser.can_escape(), "Na janela do E3")
	_check(scene.hud.prompt.text == scene.hud.ESCAPE_PROMPT, "Texto do aviso na janela")
	_press_e()
	await _frames(2)
	_check(chaser.state == chaser.State.ESCAPED, "E aceito: fuga travada")
	_check(player.locked, "Sem controle durante a entrada")
	_check(not scene.hud.prompt.visible, "Aviso some depois do E")
	_check(door.target == 1.0, "E abre a porta")
	_check(chaser.rushing, "Boris segue para o E3")
	var speech: Node = scene.hud.speech
	var shout_frames: Array[int] = []
	var boris_moves_while_door: int = 0
	var last_boris: Vector3 = room.boris.global_position
	var last_shouts: int = chaser.shouts
	var partial_clip := false
	var closed_hidden := false
	var gap_open_full := false
	var entered_auto := false
	var frames: int = 0
	var closing := false
	while frames < 900:
		await physics_frame
		frames += 1
		if chaser.shouts != last_shouts:
			last_shouts = chaser.shouts
			shout_frames.append(frames)
			_check(
				speech.text == Lines.NO and speech.actor == room.boris,
				"Balão de Boris com NÃO! (%d)" % chaser.shouts
			)
		var moved: float = room.boris.global_position.distance_to(last_boris)
		last_boris = room.boris.global_position
		if door.openness > 0.0 and door.openness < 1.0 and moved > 0.0:
			boris_moves_while_door += 1
		if scene.is_in_subsolo_cabin(player.global_position):
			entered_auto = true
		if door.is_open() and scene.balloon_clip() is Rect2:
			var gap: Rect2 = scene.balloon_clip()
			gap_open_full = gap_open_full or gap.has_area()
		if door.target == 0.0:
			closing = true
		if closing and door.openness > 0.2 and door.openness < 0.8 and speech.is_speaking():
			var clip: Variant = scene.balloon_clip()
			if clip is Rect2 and speech.visible_rect.has_area():
				var whole: Rect2 = speech.body_rect
				if speech.tail_tip != Vector2.INF:
					whole = whole.expand(speech.tail_tip)
				partial_clip = (
					partial_clip
					or (
						(clip as Rect2).encloses(speech.visible_rect)
						and speech.visible_rect.get_area() < whole.get_area()
					)
				)
		if closing and door.is_closed():
			break
	_check(entered_auto, "Entra sozinha na cabine")
	_check(door.is_closed(), "Porta fecha com ela dentro")
	_check(boris_moves_while_door > 0, "Boris anda enquanto a porta abre/fecha")
	_check(shout_frames.size() >= 2, "NÃO! repetido (%d balões)" % shout_frames.size())
	var regular := true
	for index in range(1, shout_frames.size()):
		var interval: float = (shout_frames[index] - shout_frames[index - 1]) / 60.0
		regular = regular and absf(interval - chaser.shout_interval) <= 1.0 / 60.0 + 0.0001
	_check(regular, "Intervalo de ~%.1f s entre os NÃO!" % chaser.shout_interval)
	_check(gap_open_full, "Porta aberta: fresta com área (balão visível pelo vão)")
	_check(partial_clip, "Porta fechando: o balão aparece só pela fresta, coberto em parte")
	# Porta fechada: a fresta some e o balão de Boris (lá fora) não é visível (geometria e Board).
	_check(
		scene.door_gap_on_screen(player.camera) == Rect2(),
		"Projeção da fresta vazia com a folha fechada"
	)
	scene.hud.say(Lines.speaker_name("BORIS"), Lines.NO, room.boris)
	await process_frame
	var at_close: Variant = scene.balloon_clip()
	_check(
		at_close is Rect2 and not (at_close as Rect2).has_area(), "Fresta vazia com a porta fechada"
	)
	closed_hidden = (
		speech.is_speaking()
		and not speech.visible_rect.has_area()
		and not root.get_node("Dialogue").get_node("Board").visible
	)
	_check(closed_hidden, "Balão de Boris invisível com a porta fechada")
	scene.hud.say("", "")
	# Boris para diante do E3 (do lado de fora) e se cala.
	for frame in 240:
		if not chaser.rushing or room.boris_speed == 0.0:
			if room.boris.global_position.distance_to(chaser.door_stop_point()) < 0.001:
				break
		await physics_frame
	var stop: Vector3 = chaser.door_stop_point()
	_check(
		room.boris.global_position.distance_to(stop) < 0.001,
		"Boris para diante do E3 (%.2f m da parada)" % room.boris.global_position.distance_to(stop)
	)
	_check(not speech.is_speaking() or speech.text != Lines.NO, "Grito termina com a porta fechada")
	await _frames(30)
	_check(room.boris.global_position.distance_to(stop) < 0.001, "Boris fica parado diante do E3")
	_check(chaser.state == chaser.State.ESCAPED, "Continua fuga (sem captura)")
	# Fala nova nas duas línguas.
	_check(tr(Lines.NO) == "NÃO!", "NÃO! em pt_BR")
	var rescue: String = Lines.RESCUE["text"]
	_check(
		rescue == "Você não deveria ter vindo aqui, novata. Eles são loucos! Vão matar todos nós!",
		"Fala do Godofredo no plural (pt_BR)"
	)
	_check(tr(rescue) == rescue, "Fala do Godofredo traduzida para pt_BR")
	TranslationServer.set_locale("en")
	_check(tr(Lines.NO) == "NO!", "NO! em inglês")
	_check(
		tr(rescue) == "You shouldn't have come here, rookie. They're crazy! They'll kill us all!",
		"Fala do Godofredo em inglês"
	)
	_check(tr(scene.hud.ESCAPE_PROMPT) == "[E] Enter the elevator", "Aviso em inglês")
	TranslationServer.set_locale("pt_BR")
	await _close()
	# Retry: a cena nova volta com a porta fechada e sem perseguição.
	await _open()
	_check(scene.subsolo_door.is_closed() and chaser.state == chaser.State.IDLE, "Retry reinicia")
	_check(not chaser.rushing and chaser.shouts == 0, "Retry sem grito pendente")
	await _close()
	_finished = true
