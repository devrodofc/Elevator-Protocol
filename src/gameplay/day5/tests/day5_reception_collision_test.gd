extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_collision_test.gd
## Fase 1 da recepção do Dia 5: colisores gerados dos AABBs e WASD em primeira pessoa.
## Anda (W, pela entrada real repassada ao RoomViewport) contra cada parede, a porta do E3, a
## porta de entrada, a mesa pelos dois lados e uma cadeira; a posição não pode atravessar.

const FRAMES := 240
const Epilogue := preload("res://src/gameplay/day5/scripts/day5_epilogue.gd")
## Mínimo entre o jogador (raio da cápsula 0,25 m + folga) e cada móvel decorativo.
const PLAYER_CLEARANCE := 0.45
## Pontos de chão (espaço da sala) que o jogador e o Godofredo percorrem: a pé entre a mesa e as
## portas (E3, entrada), mais as rotas encenadas do epílogo (day5_epilogue.gd).
const PLAYER_ROUTES: Array = [
	[Vector2(0, 1.2), Vector2(0, -1.5), Vector2(3.6, -9.4), Vector2(3.6, -11.0)],
	[Vector2(0, -1.5), Vector2(6.2, -8.6), Vector2(8.0, -8.6)],
	[Vector2(-3.0, 4.5), Vector2(3.0, 4.5), Vector2(3.0, -1.5)],
]

# [nome, início no espaço da sala, direção, eixo, limite, true = deve ficar acima do limite]
const CASES: Array = [
	["parede esquerda", Vector3(-5.0, 0.05, 3.0), Vector3.LEFT, 0, -7.4, true],
	["parede da frente", Vector3(3.0, 0.05, 4.0), Vector3.BACK, 2, 5.9, false],
	["parede do fundo", Vector3(0.0, 0.05, -8.0), Vector3.FORWARD, 2, -10.9, true],
	["parede direita", Vector3(5.0, 0.05, 2.0), Vector3.RIGHT, 0, 7.4, false],
	# As folhas ficam recuadas 0,64 m no vão (face em x = 8,08): pode entrar no recesso, não passar.
	["porta do E3", Vector3(5.0, 0.05, -8.6), Vector3.RIGHT, 0, 8.05, false],
	["porta de entrada", Vector3(-3.6, 0.05, -8.0), Vector3.FORWARD, 2, -12.0, true],
	["mesa pela frente", Vector3(0.0, 0.05, -1.5), Vector3.BACK, 2, 0.1, false],
	# Superfície de trabalho da mesa do jogo (desk_dressing): vai até z = 2,65.
	["mesa por trás", Vector3(0.0, 0.05, 3.6), Vector3.FORWARD, 2, 2.85, true],
	# A poltrona da decoração (ChairSouth, centro z = -4,25) substitui a cadeira antiga.
	["poltrona ChairSouth", Vector3(-3.5, 0.05, -4.25), Vector3.LEFT, 0, -5.25, true],
	["sofá", Vector3(-3.5, 0.05, -6.1), Vector3.LEFT, 0, -6.5, true],
]

var failures: int = 0
var checks: int = 0
var scene: Node2D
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


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _scenario()
	_check(_finished, "O cenário chegou ao fim")
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_RECEPTION_COLLISION_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5_reception.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	await _frames(5)
	_check(scene.colliders.get_child_count() > 40, "Colisores gerados das malhas da sala")
	_check(
		scene.phone != null and scene.phone_box.has_volume(), "Telefone da mesa com caixa de clique"
	)
	_check(player.process_mode == Node.PROCESS_MODE_DISABLED, "Sentada, sem corpo ativo")
	var shape: CapsuleShape3D = player.get_node(^"CollisionShape3D").shape
	_check(shape.radius <= 0.3 and shape.height <= 1.7, "Cápsula pequena")

	scene.start_free_movement()
	await _frames(20)
	_check(player.is_on_floor(), "Movimento livre começa sobre o chão")
	_check(player.camera.current, "Câmera da protagonista ativa")

	for entry: Array in CASES:
		var start: Vector3 = entry[1]
		var direction: Vector3 = entry[2]
		player.position = start
		player.rotation.y = atan2(-direction.x, -direction.z)
		player.reset_physics_interpolation()
		await _frames(3)
		_key(KEY_W)
		await _frames(FRAMES)
		_key(KEY_W, false)
		await _frames(3)
		var here: Vector3 = player.position
		var value: float = here[entry[3]]
		var inside: bool = value > entry[4] if entry[5] else value < entry[4]
		_check(inside, "%s: atravessou (%.2f contra %.2f)" % [entry[0], value, entry[4]])
		_check(
			Vector2(here.x - start.x, here.z - start.z).length() > 0.3,
			"%s: W repassado ao RoomViewport move a protagonista" % entry[0]
		)
		_check(absf(here.y) < 0.2, "%s: continua no piso (y = %.2f)" % [entry[0], here.y])
	_decor_checks()
	_chair_checks()
	_finished = true


func _decor_checks() -> void:
	var room: Node3D = scene.room
	var decor := room.get_node_or_null("Decor") as Node3D
	_check(decor != null and decor.is_visible_in_tree(), "Decoração visível no Dia 5")
	if decor == null:
		return
	# Decisão LUZES: o Dia 5 tem os plafons acesos e piscando, sem sombra e sem colisor.
	_check(decor.get_node("Lights").get_child_count() == 2, "Dois plafons na decoração do Dia 5")
	var decor_lights := room.find_children("*", "OmniLight3D", true, false).filter(
		func(light: Node) -> bool: return decor.is_ancestor_of(light))
	_check(decor_lights.size() == 2 and decor_lights.all(
		func(light: OmniLight3D) -> bool: return not light.shadow_enabled), "Luz dos plafons, sem sombra")
	_check(decor.get_node("Lights").find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Plafons sem colisor")
	_check(not room.get_node("WaitingArea/Chairs").visible, "Cadeiras antigas desligadas")
	var to_room := room.global_transform.affine_inverse()
	var routes: Array = PLAYER_ROUTES.duplicate()
	routes.append([_flat(Epilogue.CABIN_SPOT), _flat(Epilogue.CABIN_EXIT), _flat(Epilogue.TALK_SPOT)])
	routes.append(
		[_flat(Epilogue.GODOFREDO_SPOT), _flat(Epilogue.DOOR_APPROACH), _flat(Epilogue.DOOR)]
	)
	var pieces: Array[Node3D] = []
	for group in ["Seating", "Plants"]:
		for node: Node3D in decor.get_node(group).get_children():
			pieces.append(node)
	for piece in pieces:
		var rect := Rect2()
		var first := true
		for mesh: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = to_room * mesh.global_transform * mesh.get_aabb()
			var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			rect = flat if first else rect.merge(flat)
			first = false
		var nearest := INF
		for route: Array in routes:
			for k in range(route.size() - 1):
				nearest = minf(nearest, _segment_distance(route[k], route[k + 1], rect))
		_check(nearest >= PLAYER_CLEARANCE, "%s fora das rotas do jogador e do Godofredo (%.2f m)" % [
			piece.name, nearest])
	# Colisores gerados: um para cada peça de sofá, mesa, cadeira e vaso; nenhum para os pôsteres.
	var generated := 0
	for mesh in decor.find_children("*", "MeshInstance3D", true, false):
		if (
			decor.get_node("Seating").is_ancestor_of(mesh)
			or decor.get_node("Plants").is_ancestor_of(mesh)
		):
			generated += 1
	_check(
		scene.colliders.get_child_count() >= generated,
		"Colisores cobrem a decoração (%d malhas)" % generated
	)
	# Pôsteres: sem cobrir janela, porta, elevador nem mesa (folga de 3 cm, como no Dia 1).
	var blockers: Array[AABB] = []
	for path in ["WaitingArea/Windows", "Elevators", "Entrances", "ReceptionDesk"]:
		for mesh: MeshInstance3D in room.get_node(path).find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh and mesh.is_visible_in_tree():
				blockers.append(to_room * mesh.global_transform * mesh.get_aabb())
	var posters := decor.get_node("Posters").get_children()
	_check(posters.size() >= 5, "Pôsteres no Dia 5 (%d)" % posters.size())
	for poster: Node3D in posters:
		var paper: AABB = to_room * (poster.get_node("Paper") as MeshInstance3D).global_transform \
			* (poster.get_node("Paper") as MeshInstance3D).get_aabb()
		var free := true
		for box in blockers:
			free = free and not paper.grow(0.03).intersects(box)
		_check(free, "%s não cobre janela, porta, elevador nem mesa" % poster.name)
		var nearest := INF
		for route: Array in routes:
			for k in range(route.size() - 1):
				nearest = minf(nearest, _segment_distance(route[k], route[k + 1],
					Rect2(paper.position.x, paper.position.z, paper.size.x, paper.size.z)))
		_check(nearest >= 0.4, "%s fora do caminho (%.2f m da parede)" % [poster.name, nearest])


## Cadeira de balcão (só visual): fora das rotas a pé, sem tapar o balcão na vista sentada.
func _chair_checks() -> void:
	var chair := scene.chair as Node3D
	_check(chair != null, "Cadeira de balcão existe")
	if chair == null:
		return
	var routes: Array = PLAYER_ROUTES.duplicate()
	routes.append([_flat(Epilogue.CABIN_SPOT), _flat(Epilogue.CABIN_EXIT), _flat(Epilogue.TALK_SPOT)])
	routes.append(
		[_flat(Epilogue.GODOFREDO_SPOT), _flat(Epilogue.DOOR_APPROACH), _flat(Epilogue.DOOR)]
	)
	# Pose final (a da jogadora livre): caixa 0,5 x 0,5 em volta do centro, encosto até +0,25.
	var rect := Rect2(chair.position.x - 0.25, chair.position.z - 0.25, 0.5, 0.5 + 0.025)
	var nearest := INF
	for route: Array in routes:
		for k in range(route.size() - 1):
			nearest = minf(nearest, _segment_distance(route[k], route[k + 1], rect))
	_check(nearest >= PLAYER_CLEARANCE, "Cadeira empurrada fora das rotas (%.2f m)" % nearest)
	# Pose sentada: nenhum canto da cadeira dentro do frustum da câmera de mesa.
	var seated_camera := Camera3D.new()
	scene.room.add_child(seated_camera)
	seated_camera.position = scene.DESK_CAMERA_POSITION
	seated_camera.rotation = Vector3(deg_to_rad(scene.SEATED_PITCH_DEG), 0.0, 0.0)
	seated_camera.fov = scene.player.camera.fov
	seated_camera.near = 0.05
	seated_camera.far = 80.0
	var seen := 0
	var seat_z: float = scene.CHAIR_SEATED_Z
	for dx in [-0.25, 0.25]:
		for dz in [-0.25, 0.25]:
			for y in [0.0, 0.49, 0.76, 1.01]:
				var corner := Vector3(chair.position.x + dx, y, seat_z + dz)
				if seated_camera.is_position_in_frustum(scene.room.to_global(corner)):
					seen += 1
	_check(seen == 0, "Cadeira fora da imagem da câmera sentada (%d cantos visíveis)" % seen)
	seated_camera.free()


func _flat(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z)


func _segment_distance(a: Vector2, b: Vector2, rect: Rect2) -> float:
	var best := INF
	var steps := maxi(1, ceili(a.distance_to(b) / 0.02))
	for s in steps + 1:
		var at := a.lerp(b, float(s) / steps)
		var dx := maxf(maxf(rect.position.x - at.x, 0.0), at.x - rect.end.x)
		var dz := maxf(maxf(rect.position.y - at.y, 0.0), at.y - rect.end.y)
		best = minf(best, Vector2(dx, dz).length())
	return best
