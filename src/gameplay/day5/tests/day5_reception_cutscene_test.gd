extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_reception_cutscene_test.gd
## Fase 3 da recepção do Dia 5: Marta sai da cadeira (subida + fade, sem pose de levantar),
## anda de costas até o E3 com os frames PAPER do estado escolhido (normal, raiva, sangue) e
## some; o movimento livre começa com o tutorial W A S D / "Mover", que some ao andar.

const Day5Reception = preload("res://src/gameplay/day5/scripts/day5_reception.gd")
const LOOKS: Array = [
	[Day5Reception.MartaLook.NORMAL, "normal"],
	[Day5Reception.MartaLook.ANGER, "raiva"],
	[Day5Reception.MartaLook.BLOODY, "sangue"],
]

var failures: int = 0
var checks: int = 0
var scene: Node2D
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
		await process_frame


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	for entry: Array in LOOKS:
		await _scenario(entry[0], entry[1], entry == LOOKS[0])
	_check(_finished, "Os cenários chegaram ao fim")
	for frame in 5:
		await process_frame
	print("DAY5_RECEPTION_CUTSCENE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario(look: int, label: String, with_tutorial: bool) -> void:
	_finished = false
	scene = load("res://src/gameplay/day5/scenes/day5_reception.tscn").instantiate()
	scene.marta_look = look
	root.add_child(scene)
	current_scene = scene
	await _frames(2)
	var sprite: Sprite3D = scene.marta_sprite
	var animation: Resource = sprite.paper_animations[0]
	var back_textures: Array[Texture2D] = []
	for step in 4:
		back_textures.append(animation.frame(true, step).texture)
	_check(sprite.has_paper_animation(), "%s: sprite PAPER da Marta" % label)
	_check(not scene.marta_ground.visible, "%s: Marta oculta antes da cutscene" % label)

	scene.start_marta_cutscene()
	await _frames(2)
	_check(scene.stage == Day5Reception.Stage.CUTSCENE, "%s: cutscene" % label)
	_check(scene.marta_ground.visible and sprite.transparency > 0.8, "%s: surge em fade" % label)
	_check(scene.marta_ground.position.y < -0.2, "%s: começa abaixo, na cadeira" % label)
	await _frames(ceili(scene.marta_fade_time * 60.0) + 4)
	_check(sprite.transparency < 0.01, "%s: termina o fade" % label)
	_check(absf(scene.marta_ground.position.y) < 0.01, "%s: de pé no piso" % label)
	_check(scene.player.process_mode == Node.PROCESS_MODE_DISABLED, "%s: ainda sentada" % label)

	await _frames(120)
	var walking_from: Vector3 = scene.marta_ground.position
	await _frames(60)
	_check(
		scene.marta_ground.position.distance_to(walking_from) > 1.0, "%s: anda para o E3" % label
	)
	_check(sprite.texture in back_textures, "%s: de costas indo para o E3" % label)

	var guard: int = 0
	while scene.stage == Day5Reception.Stage.CUTSCENE and guard < 1200:
		guard += 1
		await process_frame
	_check(scene.stage == Day5Reception.Stage.FREE, "%s: movimento livre depois dela" % label)
	_check(not scene.marta_ground.visible, "%s: Marta some no E3" % label)
	var e3_local: Vector3 = scene.e3.position
	_check(
		(
			(
				Vector2(
					scene.marta_ground.position.x - e3_local.x,
					scene.marta_ground.position.z - e3_local.z
				)
				. length()
			)
			< 1.2
		),
		"%s: some junto ao E3" % label
	)
	_check(scene.player.process_mode != Node.PROCESS_MODE_DISABLED, "%s: corpo ativo" % label)
	_check(scene.player.camera.current, "%s: câmera em primeira pessoa" % label)
	_check(scene.tutorial.visible, "%s: tutorial visível" % label)

	if with_tutorial:
		_check(scene.move_label.text == tr(Day5Reception.MOVE_LABEL), "Rótulo Mover via tr()")
		var keys: Array[String] = []
		for name: String in ["KeyW", "KeyA", "KeyS", "KeyD"]:
			keys.append(scene.tutorial.get_node(name).text)
		_check(keys == ["W", "A", "S", "D"], "Só as teclas W A S D")
		await _frames(30)
		_check(scene.tutorial.visible, "Parada, o tutorial continua")
		_key(KEY_D)
		await _frames(20)
		_key(KEY_D, false)
		await _frames(2)
		_check(not scene.tutorial.visible, "Tutorial some quando a jogadora se mexe")
	scene.queue_free()
	await _frames(3)
	_finished = true
