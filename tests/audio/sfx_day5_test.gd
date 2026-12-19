extends SceneTree
## Sprint 45.4: Dia 5, Subsolo e perseguição. Passos só com deslocamento real (corrida só correndo),
## respiração ao esgotar a stamina, whoosh/golpe/queda em ordem, corrente, porta de serviço,
## Game Over uma vez por captura, polícia do final bom, ambiência do Subsolo com pausas;
## tudo some com a cena.
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/sfx_day5_test.gd

const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const DAY5_RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _run() -> void:
	audio = root.get_node("Audio")
	await _steps_and_room()
	await _capture()
	await _police()
	await _chair()
	print("SFX_DAY5_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _physics(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(seconds: float) -> void:
	await _frames(ceili(seconds * 60.0) + 2)


func _count(id: StringName) -> int:
	return int(audio.sfx_count.get(id, 0))


func _walking() -> bool:
	return audio.is_sfx_loop_playing(&"day5_steps_walk")


func _running() -> bool:
	return audio.is_sfx_loop_playing(&"day5_steps_run")


func _day5() -> Node:
	var scene: Node = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(3)
	scene.start_in_subsolo()
	await _frames(3)
	return scene


func _steps_and_room() -> void:
	var scene: Node = await _day5()
	var player: CharacterBody3D = scene.player
	# Sem o alerta de Boris: correndo até esgotar, a jogadora chegaria à sala e seria travada.
	scene.chaser.alert_range = 0.0
	# Ambiência do Subsolo: gotejamento e metal distante com pausas, filhos do Subsolo.
	check(scene.subsolo.has_node("ScatterD13") and scene.subsolo.has_node("ScatterC04"),
		"Subsolo: D13 e C04 com pausas naturais")
	# Parada: sem passos.
	await _physics(30)
	check(not _walking() and not _running(), "parada: sem passos")
	# Andando: D02; correndo: D01 (e só ele).
	player._keys[KEY_W] = true
	await _physics(12)
	check(_walking() and not _running(), "andando: D02")
	player._keys[KEY_SHIFT] = true
	await _physics(12)
	check(_running() and not _walking(), "correndo: D01, sem o D02 junto")
	var run_loop: Node = audio.sfx_loop(&"day5_steps_run")
	check(run_loop.get_parent() == player and run_loop.stream.loop, "D01 em loop, filho da jogadora")
	# Pausa: os passos param com a árvore.
	paused = true
	check(not run_loop.can_process(), "pausa: passos pausados")
	paused = false
	# A pausa solta as teclas seguradas (day5_player._notification): aperta de novo.
	player._keys[KEY_W] = true
	player._keys[KEY_SHIFT] = true
	# Stamina esgotada: corrida acaba, respiração uma vez, volta a andar.
	var breaths := _count(&"D03")
	var guard := 0
	while not player.stamina.exhausted and guard < 600:
		guard += 1
		await physics_frame
	await _physics(6)
	check(player.stamina.exhausted, "stamina esgota")
	check(_count(&"D03") == breaths + 1, "esgotou: respiração D03 uma vez")
	var real := player.get_real_velocity()
	var speed := Vector2(real.x, real.z).length()
	check(not _running(), "sem stamina: sem corrida")
	check(_walking() == (speed > player.STEP_MIN_SPEED),
		"sem stamina: passos de andar só se ela ainda se desloca (%.2f m/s)" % speed)
	await _physics(30)
	check(_count(&"D03") == breaths + 1, "respiração não repete enquanto esgotada")
	# Soltou: para.
	player._keys[KEY_W] = false
	player._keys[KEY_SHIFT] = false
	await _physics(10)
	check(not _walking() and not _running(), "soltou: passos param")
	# Travada (encenações): sem passos mesmo com a tecla.
	player.locked = true
	player._keys[KEY_W] = true
	await _physics(15)
	check(not _walking() and not _running(), "travada: sem passos")
	player._keys[KEY_W] = false
	player.locked = false
	# Sala: corrente, porta de serviço, golpe sincronizado (whoosh -> impacto -> queda).
	var room: Node3D = scene.room
	var chains := _count(&"D12_CORRENTE")
	room._free_godofredo()
	check(_count(&"D12_CORRENTE") == chains + 1, "amarras soltas: corrente D12")
	var door := _count(&"D05_ABRIR")
	room.service_door.open()
	room.service_door.open()
	check(_count(&"D05_ABRIR") == door + 1, "porta de serviço: D05 uma vez")
	var counts := {&"D08": _count(&"D08"), &"D07": _count(&"D07"), &"D09": _count(&"D09")}
	var at := {}
	room.step = room.Step.STRIKING
	room._strike_elapsed = 0.0
	for frame in ceili((room.strike_time + 0.6) * 60.0):
		await physics_frame
		for id: StringName in counts:
			if not at.has(id) and _count(id) > counts[id]:
				at[id] = frame
	check(at.size() == 3, "golpe: whoosh, impacto e queda tocaram (%s)" % [at])
	if at.size() == 3:
		check(at[&"D08"] < at[&"D07"] and at[&"D07"] < at[&"D09"], "ordem whoosh -> impacto -> queda")
		var whoosh_at: float = at[&"D08"] / 60.0
		check(absf(whoosh_at - room.strike_time * room.WHOOSH_AT) < 0.1, "whoosh a 55% do golpe")
		var gap: float = (at[&"D09"] - at[&"D07"]) / 60.0
		check(absf(gap - room.BODY_FALL_DELAY) < 0.1, "queda 0,25 s depois do impacto")
	for id: StringName in counts:
		check(_count(id) == counts[id] + 1, "%s uma vez por golpe" % id)
	# Troca de cena: passos, ambiência e sons 3D saem junto.
	player._keys[KEY_W] = true
	await _physics(10)
	scene.queue_free()
	await _frames(3)
	check(audio.sfx_loop(&"day5_steps_walk") == null, "fim da cena: passos liberados")
	check(root.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(),
		"fim da cena: nenhum som 3D sobra")


func _capture() -> void:
	var scene: Node = await _day5()
	var finale: Node = _find(scene, "_on_captured")
	finale.navigate = false
	var grunts := _count(&"D04")
	var overs := _count(&"D11")
	finale._on_captured()
	finale._on_captured()
	check(_count(&"D04") == grunts + 1, "captura: grunhido D04 uma vez")
	await _seconds(finale.hold_time + finale.fade_time + finale.turn_time + 1.0)
	check(_count(&"D11") == overs + 1, "Game Over D11 uma vez por captura")
	scene.queue_free()
	await _frames(3)


func _police() -> void:
	var scene: Node = await _day5()
	var finale: Node = _find(scene, "_stage_police")
	finale.navigate = false
	var sirens := _count(&"D14_SIRENE")
	var steps := _count(&"D15")
	finale._stage_police()
	check(_count(&"D14_SIRENE") == sirens + 1, "final bom: sirene D14")
	await _seconds(finale.turn_time + finale.fade_time + 0.5)
	check(_count(&"D15") == steps + 1, "policiais andando: D15")
	if audio.last_sfx.has(&"D15"):
		var player: Node = audio.last_sfx[&"D15"]["player"]
		check(player is AudioStreamPlayer3D, "passos dos policiais em 3D")
	scene.queue_free()
	await _frames(3)


func _chair() -> void:
	var scene: Node = load(DAY5_RECEPTION).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(3)
	var creaks := _count(&"D12_CADEIRA")
	scene.start_standing()
	check(_count(&"D12_CADEIRA") == creaks + 1, "levantar: cadeira D12")
	scene.queue_free()
	await _frames(3)


func _find(node: Node, method: String) -> Node:
	if node.has_method(method):
		return node
	for child in node.get_children():
		var found := _find(child, method)
		if found:
			return found
	return null
