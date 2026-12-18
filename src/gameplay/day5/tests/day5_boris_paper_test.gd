extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_boris_paper_test.gd
## Perfil PAPER do Boris no Subsolo do Dia 5: seis quadros próprios (frente e costas, parado e
## andando), ligados ao Sprite3D da sala, e o quadro certo conforme a direção em relação à câmera.

const PROFILE = preload("res://src/npcs/assets/boris/paper_animation.tres")
const FRAME_SIZE := Vector2i(256, 256)

var failures: int = 0
var checks: int = 0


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
	_check_profile()
	await _check_scene()
	print("DAY5_BORIS_PAPER_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _check_profile() -> void:
	var seen := {}
	for back in [false, true]:
		for step in 4:
			var frame = PROFILE.frame(back, step)
			_check(frame != null and frame.texture != null, "Quadro %s/%d existe" % [back, step])
			if frame == null or frame.texture == null:
				continue
			seen[frame.texture] = true
			_check(
				Vector2i(frame.texture.get_size()) == FRAME_SIZE,
				"Quadro %s/%d tem %s" % [back, step, FRAME_SIZE]
			)
	# Frente e costas: parado + dois passos cada (o passo 0 e o 2 repetem o parado).
	_check(seen.size() == 6, "Seis texturas distintas (%d)" % seen.size())
	_check(
		PROFILE.frame(true, 0).texture != PROFILE.frame(false, 0).texture,
		"Costas parado difere de frente parado"
	)
	var back_idle: Texture2D = load("res://src/npcs/assets/boris/back/idle.png")
	_check(
		PROFILE.back_idle == back_idle and PROFILE.frame(true, 0).texture != null,
		"Costas parado vem de boris/back/idle.png"
	)


func _check_scene() -> void:
	var scene: Node3D = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	var room: Node3D = scene.room
	room.line_base_time = 1000.0
	if "alert_range" in scene.chaser:
		scene.chaser.alert_range = 0.0
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	scene._arrive()
	await _frames(10)

	var sprite: Sprite3D = room.boris.get_node("Sprite")
	_check(sprite.has_paper_animation(), "Sprite do Boris usa o perfil PAPER")
	_check(sprite.paper_animations == [PROFILE], "Sprite do Boris liga o perfil de Boris")

	# Perseguição liberada: Boris deixa a pose fixa e a câmera decide o lado.
	room._set_step(room.Step.DONE)
	var player: CharacterBody3D = scene.player
	var camera: Camera3D = get_root().get_viewport().get_camera_3d()
	var boris: Node3D = room.boris
	var ahead := Vector3(0.0, 0.0, 3.0)
	player.global_position = boris.global_position + ahead
	player.global_position.y = boris.global_position.y + 0.02
	await _frames(4)
	var back_set := [PROFILE.frame(true, 0).texture, PROFILE.frame(true, 1).texture]
	back_set.append(PROFILE.frame(true, 3).texture)
	var front_set := [PROFILE.frame(false, 0).texture, PROFILE.frame(false, 1).texture]
	front_set.append(PROFILE.frame(false, 3).texture)

	# Andando para longe da câmera: quadros de costas.
	boris.global_rotation.y = atan2(-ahead.x, -ahead.z)
	room.boris_speed = 1.5
	await _frames(30)
	_check(not room.is_static(boris), "Boris fora da pose fixa")
	_check(sprite.texture in back_set, "Boris andando para longe mostra costas")
	_check(sprite.facing_camera(camera) < 0.0, "Plano de costas para a câmera")

	# Andando em direção à câmera: quadros de frente.
	boris.global_rotation.y = atan2(ahead.x, ahead.z)
	await _frames(30)
	_check(sprite.texture in front_set, "Boris andando para a câmera mostra frente")
	_check(sprite.facing_camera(camera) > 0.0, "Plano de frente para a câmera")

	# Costas de novo ao se afastar (sem ficar preso à frente).
	boris.global_rotation.y = atan2(-ahead.x, -ahead.z)
	room.boris_speed = 0.0
	await _frames(30)
	_check(sprite.texture == PROFILE.frame(true, 0).texture, "Parado de costas usa back/idle")

	scene.queue_free()
	for frame in 5:
		await process_frame
