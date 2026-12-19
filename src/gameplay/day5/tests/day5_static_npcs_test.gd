extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_static_npcs_test.gd
## D5-CENA item 1: Marta, Boris e Tião ficam parados no Subsolo, com quadro e orientação fixos
## (Marta de costas, Tião em 3/4) por mais que a jogadora ande e gire a câmera.
## D5-CENA-2: Boris de costas (quadros back/) e Godofredo preso à parede do fundo, sem virar.

# Pontos locais ao Subsolo (XZ): corredor, porta da sala e em volta dos três NPCs.
const VIEW_POINTS: Array[Vector2] = [
	Vector2(6, 12.75),
	Vector2(13.5, 12.75),
	Vector2(15, 9.3),
	Vector2(15, 16.5),
	Vector2(19, 16.6),
	Vector2(23, 16.5),
	Vector2(23, 9.0),
	Vector2(17.5, 8.5),
]
const YAWS: Array[float] = [0.0, 1.6, PI, -2.2]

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
	print("DAY5_STATIC_NPCS_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _snapshot(actor: Node3D) -> Dictionary:
	var sprite: Sprite3D = actor.get_node("Sprite")
	return {
		"texture": sprite.texture,
		"sprite": sprite.global_transform,
		"actor": actor.global_transform,
	}


func _same(a: Dictionary, b: Dictionary) -> bool:
	return (
		a["texture"] == b["texture"]
		and a["sprite"].is_equal_approx(b["sprite"])
		and a["actor"].is_equal_approx(b["actor"])
	)


## Ângulo (graus) entre a normal do plano do sprite e a direção até a porta da sala.
func _angle_to_door(actor: Node3D) -> float:
	var sprite: Sprite3D = actor.get_node("Sprite")
	var normal := Vector3(sprite.global_basis.z.x, 0.0, sprite.global_basis.z.z).normalized()
	var door: Vector3 = scene.subsolo.to_global(room.ROOM_ENTRANCE) - actor.global_position
	door.y = 0.0
	return rad_to_deg(normal.angle_to(door.normalized()))


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	# A discussão não avança durante o teste: Tião continua na sala.
	room.line_base_time = 1000.0
	if "alert_range" in scene.chaser:
		scene.chaser.alert_range = 0.0
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	scene._arrive()
	await _frames(10)

	var actors: Array[Node3D] = [room.marta, room.boris, room.tiao, room.godofredo]
	for actor in actors:
		_check(room.is_static(actor), "%s parado antes da discussão" % actor.name)

	player.global_position = scene.subsolo.to_global(
		Vector3(VIEW_POINTS[0].x, 0.02, VIEW_POINTS[0].y)
	)
	await _frames(4)
	var first: Dictionary = {}
	for actor in actors:
		first[actor] = _snapshot(actor)

	# Quadro certo de cada um (quadros que já existem: costas e frente parados).
	var marta_back: Texture2D = (
		room.marta.get_node("Sprite").paper_animations[0].frame(true, 0).texture
	)
	var boris_front: Texture2D = (
		room.boris.get_node("Sprite").paper_animations[0].frame(false, 0).texture
	)
	var tiao_front: Texture2D = (
		room.tiao.get_node("Sprite").paper_animations[0].frame(false, 0).texture
	)
	_check(first[room.marta]["texture"] == marta_back, "Marta mostra o quadro de costas")
	# D5-AJUSTES: Boris de perfil/3/4 para Tião, com o quadro de frente (não de costas).
	_check(first[room.boris]["texture"] == boris_front, "Boris mostra o quadro parado de frente")
	_check(first[room.tiao]["texture"] == tiao_front, "Tião mostra o quadro parado de frente")
	var marta_angle := _angle_to_door(room.marta)
	_check(marta_angle > 120.0, "Plano de Marta de costas para a porta (%.1f°)" % marta_angle)
	var boris_angle := _angle_to_door(room.boris)
	_check(
		absf(boris_angle - room.boris_three_quarter_angle) < 1.0 and boris_angle < 90.0,
		"Plano de Boris em 3/4, frente visível da porta (%.1f°)" % boris_angle
	)
	# Girado para o lado de Tião: a normal do plano fica mais perto da direção de Tião que a porta.
	var boris_normal: Vector3 = room.boris.get_node("Sprite").global_basis.z
	var to_tiao: Vector3 = room.tiao.global_position - room.boris.global_position
	var to_door: Vector3 = scene.subsolo.to_global(room.ROOM_ENTRANCE) - room.boris.global_position
	var normal_flat := Vector2(boris_normal.x, boris_normal.z).normalized()
	var tiao_flat := Vector2(to_tiao.x, to_tiao.z).normalized()
	var door_flat := Vector2(to_door.x, to_door.z).normalized()
	_check(
		normal_flat.dot(tiao_flat) > door_flat.dot(tiao_flat),
		(
			"Boris virado para o lado de Tião (%.1f° de Tião)"
			% rad_to_deg(normal_flat.angle_to(tiao_flat))
		)
	)
	# Godofredo: preso à parede do fundo (z 19,25), voltado para dentro da sala.
	var wall_gap: float = 19.25 - room.godofredo.position.z
	_check(wall_gap > 0.0 and wall_gap <= 0.22, "Godofredo junto à parede nova (%.2f m)" % wall_gap)
	var inward: float = room.godofredo.get_node("Sprite").global_basis.z.dot(Vector3.FORWARD)
	_check(inward > 0.999, "Plano de Godofredo voltado para dentro da sala")
	var tiao_angle := _angle_to_door(room.tiao)
	_check(
		absf(tiao_angle - room.tiao_three_quarter_angle) < 1.0, "Tião em 3/4 (%.1f°)" % tiao_angle
	)

	# Andar e girar a câmera em volta não muda quadro, plano nem posição.
	var moved: int = 0
	for point in VIEW_POINTS:
		for yaw in YAWS:
			player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
			player.velocity = Vector3.ZERO
			player.rotation.y = yaw
			player.head.rotation.x = -0.3 if yaw > 0.0 else 0.2
			await _frames(3)
			for actor in actors:
				if not _same(first[actor], _snapshot(actor)):
					moved += 1
					push_error("%s mudou visto de %s (giro %.1f)" % [actor.name, point, yaw])
	_check(
		moved == 0,
		"Nenhuma mudança de quadro/posição em %d vistas" % (VIEW_POINTS.size() * YAWS.size())
	)
	_check(room.step == room.Step.DISCUSSION, "A cena seguia na discussão durante as vistas")

	# Fora do contrato estático: Tião anda ao sair e Boris volta a se mover na perseguição.
	room._set_step(room.Step.TIAO_LEAVING)
	_check(not room.is_static(room.tiao), "Tião deixa a pose fixa ao sair")
	_check(room.is_static(room.boris), "Boris segue parado enquanto Tião sai")
	room._set_step(room.Step.DONE)
	_check(not room.is_static(room.boris), "Boris deixa a pose fixa na perseguição")
	_check(room.is_static(room.marta), "Marta só some no golpe (pose fixa até lá)")
