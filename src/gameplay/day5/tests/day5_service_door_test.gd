extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_service_door_test.gd
## Porta de serviço do Subsolo (parede leste da sala): Tião anda até ela, ela abre, ele passa e ela
## fecha. A porta não atrapalha a perseguição e o instante em que a etapa RESCUE começa (o primeiro
## marco depois da saída de Tião) continua o de antes: 4,82 s de caminhada a 60 FPS.

const DOORSIDE := Vector2(15, 9.3)
## Rota de Tião e velocidade originais (antes da porta): define a duração esperada da saída.
const OLD_ROUTE: Array[Vector2] = [Vector2(21.6, 16.0), Vector2(22.6, 11.3), Vector2(25.2, 10.0)]
const OLD_SPEED := 1.6
const ESCAPE_ROUTE_XZ: Array[Vector2] = [
	Vector2(19, 16.4),
	Vector2(15.5, 12.75),
	Vector2(13, 12.75),
	Vector2(0, 12.75),
	Vector2(0, 1),
	Vector2(0, -1.6),
]

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D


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


func _run() -> void:
	await _scenario()
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_SERVICE_DOOR_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	await _frames(4)


func _route_length(points: Array[Vector2]) -> float:
	var total := 0.0
	for index in range(1, points.size()):
		total += points[index - 1].distance_to(points[index])
	return total


## Distância mínima (planta) entre o segmento a→b e o ponto p.
func _segment_distance(a: Vector2, b: Vector2, p: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


## Raio horizontal à altura do peito, em coordenadas locais ao Subsolo; true se algo o bloqueia.
func _blocked(from: Vector3, to: Vector3, exclude: Array[RID]) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		scene.subsolo.to_global(from), scene.subsolo.to_global(to)
	)
	query.exclude = exclude
	return not scene.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	var steps: Dictionary = room.get_script().get_script_constant_map()["Step"]
	room.line_base_time = 0.3
	room.reading_speed = 120.0
	room.pause_scale = 0.2
	await _frames(10)

	# A porta existe, fechada, na parede leste, com o vão e o batente.
	var door: AnimatableBody3D = room.get_node_or_null("PortaDeServico")
	_check(door != null, "Porta de serviço existe na cena")
	_check(door.has_method("open") and door.has_method("close"), "Porta usa o componente de porta")
	_check(door.is_closed(), "Porta começa fechada")
	_check(
		absf(door.position.x - 25.47) < 0.01 and absf(door.position.z - 10.0) < 0.01,
		"Porta no lugar"
	)
	var collision: CollisionShape3D = door.get_node("Colisao")
	_check(collision.shape != null and not collision.disabled, "Porta fechada tem colisão")
	_check(room.has_node("Batente/Verga") and room.has_node("Batente/Lado1"), "Porta com batente")
	_check(scene.subsolo.has_node("Blockout/ServiceDoorway"), "Vão aberto na parede leste")
	var cut: CSGBox3D = scene.subsolo.get_node("Blockout/ServiceDoorway")
	_check(cut.operation == CSGShape3D.OPERATION_SUBTRACTION, "O vão subtrai a parede")
	_check(
		cut.position.x - cut.size.x / 2.0 < 25.5 and cut.position.x + cut.size.x / 2.0 > 25.8,
		"Vão atravessa a face da parede"
	)

	scene.start_in_subsolo()
	await _place(DOORSIDE)
	_check(room.step == steps.DISCUSSION, "A discussão começa")
	var guard := 0
	while room.step != steps.TIAO_LEAVING and guard < 3600:
		guard += 1
		await physics_frame
	_check(room.step == steps.TIAO_LEAVING, "Tião começa a sair")
	_check(door.is_closed(), "Porta ainda fechada quando Tião está longe")
	var start_frame: int = Engine.get_physics_frames()
	var start_at: Vector3 = room.tiao.position

	# Caminhada: a porta abre antes de Tião chegar e o trajeto não atravessa nada.
	var opened_at_distance := -1.0
	var max_open := 0.0
	var tiao_body: RID = room.tiao.get_node("Body").get_rid()
	var blocked_rays := 0
	var previous: Vector3 = room.tiao.position
	guard = 0
	while room.step == steps.TIAO_LEAVING and guard < 900:
		guard += 1
		await physics_frame
		max_open = maxf(max_open, door.openness)
		if opened_at_distance < 0.0 and door.target > 0.0:
			opened_at_distance = (
				Vector2(
					room.tiao.position.x - door.position.x, room.tiao.position.z - door.position.z
				)
				. length()
			)
		var here: Vector3 = room.tiao.position
		if (
			here != previous
			and _blocked(previous + Vector3(0, 0.9, 0), here + Vector3(0, 0.9, 0), [tiao_body])
		):
			blocked_rays += 1
		previous = here
	var walk_frames: int = Engine.get_physics_frames() - start_frame
	_check(room.step == steps.RESCUE, "Tião chega e começa o resgate")
	_check(
		opened_at_distance > 0.9 and opened_at_distance <= 1.7,
		"Porta abre quando Tião se aproxima (%.2f m)" % opened_at_distance
	)
	_check(
		max_open >= 0.999,
		"Porta chegou a abrir por completo antes de Tião passar (%.2f)" % max_open
	)
	_check(blocked_rays == 0, "Trajeto de Tião não atravessa objetos (%d trechos)" % blocked_rays)
	var end_xz := Vector2(previous.x, previous.z)
	_check(end_xz.x > 25.5, "Tião termina depois da face da parede (atravessou o vão)")
	_check(not room.tiao.visible, "Tião some no vão")

	# O instante é o de antes: duração da rota original à velocidade original.
	var old_frames: float = _route_length(OLD_ROUTE) / OLD_SPEED * 60.0
	_check(
		absf(walk_frames - old_frames) <= 2.0,
		"Saída de Tião dura %d quadros (antes: %.1f)" % [walk_frames, old_frames]
	)
	_check(start_at.is_equal_approx(Vector3(21.6, 0, 16.0)), "Tião parte do mesmo ponto")

	# Fecha depois que ele passa.
	_check(door.target == 0.0, "Porta manda fechar depois de Tião passar")
	await _frames(70)
	_check(door.is_closed(), "Porta fechada de novo")
	_check(room.step == steps.RESCUE, "Passo da sala segue em RESCUE")

	# Não bloqueia a perseguição: a rota de fuga e a sala ficam longe da porta e do vão.
	var door_xz := Vector2(door.position.x, door.position.z)
	var nearest := INF
	for index in range(1, ESCAPE_ROUTE_XZ.size()):
		nearest = minf(
			nearest, _segment_distance(ESCAPE_ROUTE_XZ[index - 1], ESCAPE_ROUTE_XZ[index], door_xz)
		)
	_check(nearest > 6.0, "Rota de fuga/perseguição longe da porta (%.1f m)" % nearest)
	var escape: Array = room.get_script().get_script_constant_map()["ESCAPE_ROUTE"]
	_check(escape.size() == ESCAPE_ROUTE_XZ.size(), "Rota de fuga não mudou")
	var same := true
	for index in escape.size():
		var at: Vector3 = escape[index]
		same = same and Vector2(at.x, at.z).is_equal_approx(ESCAPE_ROUTE_XZ[index])
	_check(same, "Pontos da rota de fuga idênticos")
