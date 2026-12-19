extends SceneTree
## Run with --headless --fixed-fps 60 --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_corner_test.gd
## A cápsula correndo contra a quina interna da curva, por teclas e com física: rumo fixo em vários
## ângulos (inclusive mira exata) e mira refeita a cada tick num ponto junto à quina. Controles:
## parede plana de frente e canto côncavo continuam parando.

# Coordenadas locais ao Subsolo, no plano XZ.
## D5-CENA: corredores alargados de 2,5 para 3,5 m (quina era (1,25; 11,5)).
const CORNER := Vector2(1.75, 11.0)
## Direção da quina até o ponto de partida: 90° fica sobre a face z, 180° sobre a face x.
const ANGLES: Array[float] = [
	90.0,
	92.0,
	95.0,
	100.0,
	105.0,
	115.0,
	125.0,
	135.0,
	145.0,
	155.0,
	165.0,
	170.0,
	175.0,
	178.0,
	180.0
]
## Afastamento lateral entre a linha de corrida e a quina.
const OFFSETS: Array[float] = [-0.07, -0.03, -0.01, 0.0, 0.01, 0.03, 0.07]
const START_DISTANCE := 1.0
## 0,5 s: chega à quina em ~0,14 s e não alcança a parede seguinte.
const RUN_FRAMES := 30
const MIN_SPEED := 0.1
## Distâncias, pela bissetriz, do ponto mirado até a quina.
const AIM_POINTS: Array[float] = [0.21, 0.3, 0.4, 0.5]

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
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


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _local() -> Vector2:
	var local: Vector3 = scene.subsolo.to_local(player.global_position)
	return Vector2(local.x, local.z)


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	player.stamina.value = 1.0
	player.stamina.exhausted = false
	await _frames(4)


func _face_direction(direction: Vector2) -> void:
	player.rotation.y = atan2(-direction.x, -direction.y)


func _start_running() -> void:
	_key(KEY_W)
	_key(KEY_SHIFT)


func _stop_running() -> void:
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)


func _run() -> void:
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_CORNER_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	await _place(Vector2(0, 5))
	scene._arrive()
	await _frames(60)

	var slowest: float = INF
	for angle in ANGLES:
		for offset in OFFSETS:
			slowest = minf(slowest, await _fixed_heading(angle, offset))
	print("CORNER_METRIC rumo fixo: menor velocidade em um tick %.3f m/s" % slowest)
	for distance in AIM_POINTS:
		await _aimed_route(distance)
	await _stops("Parede plana de frente", Vector2(0, 6), Vector2(1, 0))
	# Mesmo afastamento (0,65; -0,65) do canto côncavo, agora em (-1,75; 14,5).
	await _stops("Canto côncavo", Vector2(-1.1, 13.85), Vector2(-1, 1).normalized())
	_finished = true


## Devolve a menor velocidade horizontal real de um tick, com o rumo travado desde a largada.
func _fixed_heading(angle: float, offset: float) -> float:
	var outward := Vector2.from_angle(deg_to_rad(angle))
	await _place(CORNER + outward * START_DISTANCE + outward.orthogonal() * offset)
	_face_direction(-outward)
	_start_running()
	var slowest: float = INF
	var stopped: int = 0
	var previous: Vector2 = _local()
	for frame in RUN_FRAMES:
		await physics_frame
		var here: Vector2 = _local()
		var speed: float = here.distance_to(previous) * 60.0
		previous = here
		if frame < 2:
			continue
		slowest = minf(slowest, speed)
		if speed < MIN_SPEED:
			stopped += 1
	_stop_running()
	await _frames(2)
	_check(stopped == 0, "Rumo %.0f°, desvio %+.2f m: %d ticks parada" % [angle, offset, stopped])
	return slowest


## Como a fuga: mira num ponto junto à quina e, ao chegar perto, no corredor de volta ao E3.
func _aimed_route(distance: float) -> void:
	var aim: Vector2 = CORNER + Vector2(-1, 1).normalized() * distance
	var target: Vector2 = aim
	await _place(Vector2(5, 12.2))
	_start_running()
	var stopped: int = 0
	var previous: Vector2 = _local()
	var passed := false
	for frame in 240:
		if target == aim and _local().distance_to(aim) < 0.2:
			target = Vector2(0, 0.5)
		_face_direction(target - _local())
		await physics_frame
		var here: Vector2 = _local()
		if frame >= 2 and here.distance_to(previous) * 60.0 < MIN_SPEED:
			stopped += 1
		previous = here
		if here.y < 9.5:
			passed = true
			break
	_stop_running()
	await _frames(2)
	_check(stopped == 0, "Mira a %.2f m da quina: %d ticks parada" % [distance, stopped])
	_check(passed, "Mira a %.2f m da quina: faz a curva" % distance)


func _stops(label: String, from: Vector2, direction: Vector2) -> void:
	await _place(from)
	_face_direction(direction)
	_start_running()
	await _frames(60)
	var before: Vector2 = _local()
	await _frames(30)
	_check(_local().distance_to(before) < 0.01, label + " continua parando")
	_stop_running()
	await _frames(2)
