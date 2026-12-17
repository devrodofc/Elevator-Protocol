extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_collision_test.gd
## Fase 1 da recepção do Dia 5: colisores gerados dos AABBs e WASD em primeira pessoa.
## Anda (W, pela entrada real repassada ao RoomViewport) contra cada parede, a porta do E3, a
## porta de entrada, a mesa pelos dois lados e uma cadeira; a posição não pode atravessar.

const FRAMES := 240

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
	["cadeira 02", Vector3(-3.5, 0.05, -4.0), Vector3.LEFT, 0, -5.25, true],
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
	_finished = true
