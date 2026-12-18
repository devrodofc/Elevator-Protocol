extends SceneTree
## Sprint 45.2: elevadores (B01–B06). Portas acompanham a animação, motor só durante a viagem (para
## na parada, no cancelamento e na pausa), bipe a cada andar, tranco na parada, descida do Dia 5.
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/sfx_elevators_test.gd

const SCENE := "res://src/gameplay/reception_25d/tests/reception_service_fixture.tscn"
const DAY5_RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"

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
	await _reception()
	await _day5_doors()
	await _day5_descent()
	print("SFX_ELEVATORS_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _seconds(seconds: float) -> void:
	await _frames(ceili(seconds * 60.0) + 2)


func _count(id: StringName) -> int:
	return int(audio.sfx_count.get(id, 0))


func _reception() -> void:
	var scene: Node = load(SCENE).instantiate()
	scene.enable_departure = false
	scene.test_day = 1
	root.add_child(scene)
	await _frames(20)
	var cabin: Node3D = _find(scene, "begin_travel")
	check(cabin != null, "fixture tem cabine de elevador")
	if cabin == null:
		scene.queue_free()
		return
	cabin.cancel_operation()
	cabin.floor = 0
	# Portas: B01 ao abrir, 3D na porta, cortado depois da animação; B02 ao fechar.
	var opens := _count(&"B01")
	cabin.open()
	check(_count(&"B01") == opens + 1, "porta abrindo: B01")
	var sound: Node = cabin._door_sound
	check(sound is AudioStreamPlayer3D and sound.get_parent() == cabin, "B01 é 3D, na porta")
	await _seconds(cabin.opening_duration + cabin.DOOR_TAIL + 0.2)
	check(not is_instance_valid(sound) or not sound.playing, "B01 acaba com a animação")
	var closes := _count(&"B02")
	cabin.close()
	check(_count(&"B02") == closes + 1, "porta fechando: B02")
	await _seconds(cabin.closing_duration + cabin.DOOR_TAIL + 0.2)
	# Motor: liga com a viagem, bipe a cada andar, parada no destino = motor para + B06.
	var op: int = cabin.reserve(_none(), false)
	check(op != 0 and cabin.begin_travel(op, true), "viagem começa")
	check(cabin.motor_playing(), "motor durante a viagem")
	var beeps := _count(&"B05")
	var stops := _count(&"B06")
	cabin.floor = 1
	cabin.floor = 2
	check(_count(&"B05") == beeps + 2, "um bipe por andar (B05)")
	check(cabin.motor_playing(), "motor segue enquanto o indicador anda")
	# Pausa: o loop do motor é filho da cabine e para com a árvore.
	paused = true
	var motor: Node = audio.sfx_loop(cabin._motor_key())
	check(motor != null and not motor.can_process(), "motor pausa com o jogo")
	paused = false
	await _seconds(cabin.MOTOR_IDLE + 0.2)
	check(not cabin.motor_playing(), "parada no andar: motor para")
	check(_count(&"B06") == stops + 1, "parada no andar: B06 uma vez")
	cabin.floor = 1
	check(cabin.motor_playing(), "volta a andar: motor de novo")
	cabin.floor = 0
	cabin.end_travel(op)
	check(not cabin.motor_playing(), "fim da viagem: motor para")
	check(_count(&"B06") == stops + 2, "fim da viagem com motor: B06")
	cabin.release(op)
	# Cancelamento: motor para, sem tranco.
	op = cabin.reserve(_none(), false)
	cabin.begin_travel(op, true)
	cabin.floor = 1
	var before_cancel := _count(&"B06")
	cabin.cancel_operation()
	check(not cabin.motor_playing() and _count(&"B06") == before_cancel, "cancelar: sem motor nem B06")
	cabin.floor = 0
	# Andar trocado sem viagem (preparação da cena) não bipa.
	var quiet := _count(&"B05")
	cabin.floor = -1
	cabin.floor = 0
	check(_count(&"B05") == quiet, "indicador fora de viagem não bipa")
	# Troca de cena: o motor (filho da cabine) sai junto.
	op = cabin.reserve(_none(), false)
	cabin.begin_travel(op, true)
	scene.queue_free()
	await _frames(3)
	check(root.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(),
		"troca de cena: nenhum som 3D do elevador sobra")


func _day5_doors() -> void:
	var scene: Node = load(DAY5).instantiate()
	root.add_child(scene)
	await _frames(5)
	var door: Node = scene.lobby_door
	check(door.open_sound == &"B01" and door.close_sound == &"B02", "E3 do Dia 5 usa B01/B02")
	var opens := _count(&"B01")
	door.open()
	door.open()
	check(_count(&"B01") == opens + 1, "Dia 5: abrir de novo não repete o som")
	var sound: Node = door._sound
	await _seconds(door.travel_time + door.SOUND_TAIL + 0.2)
	check(not is_instance_valid(sound) or not sound.playing, "Dia 5: som acaba com a folha")
	scene.queue_free()
	await _frames(3)


func _day5_descent() -> void:
	var scene: Node = load(DAY5_RECEPTION).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(2)
	scene.start_free_movement()
	var player: CharacterBody3D = scene.player
	player.position = Vector3(4.0, 0.05, -8.6)
	player.rotation.y = -PI / 2.0
	player.reset_physics_interpolation()
	await _frames(3)
	_key(KEY_W, true)
	var guard := 0
	while not scene.can_board() and guard < 300:
		guard += 1
		await physics_frame
	_key(KEY_W, false)
	var descents := _count(&"B04")
	scene._try_board()
	check(_count(&"B04") == descents + 1, "embarque no E3: descida B04")
	var sound: Node = audio.last_sfx[&"B04"]["player"]
	check(sound.playing, "B04 tocando no escuro")
	guard = 0
	while current_scene == scene and guard < 600:
		guard += 1
		await process_frame
	await _seconds(1.0)
	check(not sound.playing, "chegada ao Subsolo: B04 some")
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await _frames(3)


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event)


func _find(node: Node, method: String) -> Node:
	if node.has_method(method):
		return node
	for child in node.get_children():
		var found := _find(child, method)
		if found:
			return found
	return null


func _none() -> Array[String]:
	var empty: Array[String] = []
	return empty
