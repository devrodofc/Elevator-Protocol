extends SceneTree
## Run with --headless --fixed-fps 60 --path <temporary project>
##   -s res://src/gameplay/day5/tests/day5_marta_down_test.gd
## Estado depois do golpe: Marta deitada (idle normal do PAPER, -90° em X, a 0,02 m do chão, sem
## billboard nem colisão, cabeça no sentido da queda) e nenhuma Marta em pé, durante a perseguição.

const MARTA_PAPER := preload("res://src/npcs/assets/marta/paper_animation.tres")
const BEHIND_MARTA := Vector2(17.8, 13.9)

var failures: int = 0
var checks: int = 0
var scene: Node3D
var player: CharacterBody3D
var room: Node3D
var chase_signals: int = 0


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


func _colliders(node: Node) -> int:
	var count: int = 1 if node is CollisionObject3D else 0
	for child in node.get_children():
		count += _colliders(child)
	return count


func _run() -> void:
	await _scenario()
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_MARTA_DOWN_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	scene.chase_ready.connect(func() -> void: chase_signals += 1)
	await _frames(30)

	# Antes do golpe: Marta em pé, sem Marta deitada.
	var down: Node3D = room.marta_down
	_check(room.marta.visible and not down.visible, "Antes do golpe: só Marta em pé")

	room.tiao.hide()
	room.tiao.get_node("Body/CollisionShape3D").disabled = true
	room.step = room.Step.APPROACH
	player.global_position = scene.subsolo.to_global(Vector3(BEHIND_MARTA.x, 0.02, BEHIND_MARTA.y))
	await _frames(4)
	room._finish_strike()
	await _frames(60)

	_check(chase_signals == 1, "Sinal da perseguição emitido")
	_check(not room.marta.visible, "Marta em pé não aparece")
	_check(room.marta.get_node("Body/CollisionShape3D").disabled, "Marta em pé sem colisão")
	_check(down.visible, "Marta deitada aparece")

	var sprite: Sprite3D = down.get_node_or_null("Sprite")
	_check(sprite != null, "Marta deitada tem sprite")
	if sprite == null:
		return
	var frame = MARTA_PAPER.frame(false, 0)
	_check(sprite.texture == frame.texture, "Usa o idle normal do perfil PAPER")
	_check(sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "Sem billboard")
	_check(is_equal_approx(sprite.rotation.x, -PI * 0.5), "Rotação -90° em X")
	_check(is_equal_approx(sprite.position.y, 0.02), "A 0,02 m do chão (local)")
	_check(
		is_equal_approx(sprite.global_position.y - room.global_position.y, 0.02), "y global 0,02"
	)
	_check(_colliders(down) == 0, "Marta deitada sem colisão")
	_check(down.position.is_equal_approx(room.marta.position), "Ancorada onde Marta estava")
	# De costas no chão: a face do plano olha para cima; a cabeça aponta para a frente de Marta.
	_check(sprite.global_basis.z.dot(Vector3.UP) > 0.999, "Face para cima")
	_check(
		sprite.global_basis.y.dot(room.marta.global_basis.z) > 0.999, "Cabeça no sentido da queda"
	)

	# Permanece durante a perseguição, sem ser girada nem escondida pelo _process da sala.
	var pose: Transform3D = sprite.global_transform
	await _frames(240)
	_check(down.visible and not room.marta.visible, "Permanece deitada durante a perseguição")
	_check(sprite.global_transform.is_equal_approx(pose), "Pose estável durante a perseguição")
	_check(sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "Continua sem billboard")
