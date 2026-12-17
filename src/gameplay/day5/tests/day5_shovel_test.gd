extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_shovel_test.gd
## D5-CENA item 3: a pá fica junto à saída da sala (o caminho de volta ao E3), ao lado de uma
## lâmpada, visível de longe; pegá-la continua igual (só na etapa da pá, ao alcance, com E).

## Pontos locais ao Subsolo (XZ) de onde a pá deve ser vista: Godofredo, fundo da sala, Marta.
const FAR_VIEWS: Array[Vector2] = [Vector2(19, 16.5), Vector2(22.5, 14.5), Vector2(18, 12.0)]
const EYE := 1.65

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
	print("DAY5_SHOVEL_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _place(point: Vector2) -> void:
	player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
	player.velocity = Vector3.ZERO
	await _frames(4)


## A luz mais forte que alcança `point` (local ao Subsolo): {"light", "distance"}.
func _nearest_light(point: Vector3) -> Dictionary:
	var best: Dictionary = {}
	for node in scene.subsolo.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		var at: Vector3 = scene.subsolo.to_local(light.global_position)
		var distance: float = at.distance_to(point)
		if distance <= light.omni_range and (best.is_empty() or distance < best["distance"]):
			best = {"light": light, "distance": distance}
	return best


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	player = scene.player
	room = scene.room
	if "alert_range" in scene.chaser:
		scene.chaser.alert_range = 0.0
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	scene._arrive()
	await _frames(10)

	var shovel: Vector3 = room.shovel.position
	var flat := Vector2(shovel.x, shovel.z)
	var door := Vector2(room.ROOM_ENTRANCE.x, room.ROOM_ENTRANCE.z)
	_check(room.AREA.has_point(flat), "Pá dentro da sala (pegável)")
	_check(
		flat.distance_to(door) <= 3.0,
		"Pá junto à porta da sala, a saída para o E3 (%.2f m)" % flat.distance_to(door)
	)
	var marta := Vector2(room.marta.position.x, room.marta.position.z)
	_check(
		flat.distance_to(marta) >= 4.0,
		"Pá longe da cena da discussão (%.2f m)" % flat.distance_to(marta)
	)
	var lit: Dictionary = _nearest_light(shovel + Vector3.UP * 0.6)
	_check(not lit.is_empty(), "Uma luz alcança a pá")
	if not lit.is_empty():
		var at: Vector3 = scene.subsolo.to_local(lit["light"].global_position)
		var beside: float = Vector2(at.x - shovel.x, at.z - shovel.z).length()
		_check(beside <= 1.0, "Lâmpada logo acima/ao lado da pá (%.2f m no chão)" % beside)
		_check(lit["light"].light_energy >= 0.5, "Lâmpada acesa o bastante para destacá-la")

	# Visível de longe: nada entre o olho da jogadora e o cabo da pá.
	var space: PhysicsDirectSpaceState3D = room.get_world_3d().direct_space_state
	var target: Vector3 = scene.subsolo.to_global(shovel + Vector3.UP * 0.8)
	for view in FAR_VIEWS:
		var eye: Vector3 = scene.subsolo.to_global(Vector3(view.x, EYE, view.y))
		var query := PhysicsRayQueryParameters3D.create(eye, target)
		query.exclude = [player.get_rid()]
		var hit: Dictionary = space.intersect_ray(query)
		_check(
			hit.is_empty() and eye.distance_to(target) >= 4.0,
			"Pá à vista de %s a %.1f m" % [view, eye.distance_to(target)]
		)

	# A lógica de pegar não mudou: fora da etapa, nada; na etapa e ao alcance, E pega.
	var near := flat + Vector2(0.95, 0.0)
	await _place(near)
	_check(not room.can_interact(), "Antes do resgate a pá não é pegável")
	room._set_step(room.Step.SHOVEL)
	await _place(flat + Vector2(2.2, 0.0))
	_check(not room.can_interact(), "Fora do alcance não pega")
	await _place(near)
	_check(room.can_interact(), "Ao alcance, na etapa da pá, pode pegar")
	_check(room.interact(), "E pega a pá")
	_check(room.step == room.Step.APPROACH and not room.shovel.visible, "Pá recolhida")
	_check(player.camera.has_node("PaNaMao"), "Pá na mão")
	_check(room.get_node("LuzDaPa").visible, "A lâmpada continua acesa depois")
