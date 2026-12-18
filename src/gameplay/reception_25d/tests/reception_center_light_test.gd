extends SceneTree
## LUZ-CENTRAL: no Dia 1, na abertura e depois dela, nenhuma luz sem luminária fica sobre o centro
## do teto (medição: a RearLight, em (0, 4,04, -7,08) global, acendia primeiro e fazia o clarão),
## e os plafons de LED lideram a abertura e ficam acesos depois dela.
## godot --headless --fixed-fps 60 --path . -s res://src/gameplay/reception_25d/tests/reception_center_light_test.gd
## Isolado: ELEVATOR_QA_DIR, ELEVATOR_REPLAY_QA_DIR e XDG_* absolutos.

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
## Faixa do centro do teto (global): perto do eixo x = 0 e acima de 3,3 m. Os plafons ficam a
## 1,6 m do eixo e são as únicas luzes de teto legítimas.
const CENTER_RADIUS_X := 1.0
const CEILING_MIN_Y := 3.3

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _sweep(scene: Node, label: String) -> void:
	var lights := scene.find_children("*", "Light3D", true, false)
	_check(lights.size() >= 8, "%s: luzes varridas (%d)" % [label, lights.size()])
	for light: Light3D in lights:
		if light is DirectionalLight3D or light.is_queued_for_deletion():
			continue
		var centered := absf(light.global_position.x) < CENTER_RADIUS_X \
			and light.global_position.y > CEILING_MIN_Y
		_check(not centered, "%s: sem luz sobre o centro do teto (%s em %s)" % [
			label, scene.get_path_to(light), light.global_position])
	_check(scene.get_node("RoomViewport/Room").get_node_or_null("RearLight") == null, "%s: sem RearLight" % label)
	_check(scene.get_node("RoomViewport/Room").get_node_or_null("CeilingLight") == null, "%s: sem CeilingLight" % label)


func _run() -> void:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
	root.get_node("CampaignState").reset()
	Presenter.dia_em_andamento = load("res://src/gameplay/schedules/campaign/campaign_day1.tres")
	var scene = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	var decor_lights: Array[Light3D] = scene.get_node("RoomViewport/Room/Decor").panel_lights()
	var others: Array[Light3D] = []
	for name in ["Elevators/Elevator01/Cabin/Light", "ReceptionDesk/FaceFill"]:
		others.append(scene.get_node("RoomViewport/Room/" + name))
	var first_panel := -1
	var first_other := -1
	await process_frame
	_sweep(scene, "abertura (quadro 1)")
	for frame in 900:
		await process_frame
		if first_panel < 0 and decor_lights.any(func(l: Light3D) -> bool: return l.light_energy > 0.0):
			first_panel = frame
		if first_other < 0 and others.any(func(l: Light3D) -> bool: return l.light_energy > 0.0):
			first_other = frame
		if frame == 20:
			_sweep(scene, "abertura (quadro 20)")
	_check(first_panel >= 0, "Algum plafon acende na abertura")
	_check(first_panel <= first_other, "Plafons acendem antes das demais luzes (%d <= %d)" % [first_panel, first_other])
	_sweep(scene, "depois da abertura")
	for light in decor_lights:
		_check(light.light_energy > 0.0, "%s: plafon aceso depois da abertura" % light.get_parent().name)
		var lens := light.get_meta("diffuser") as StandardMaterial3D
		_check(lens.emission_energy_multiplier > 0.0, "%s: difusor emissivo aceso" % light.get_parent().name)
	var room_has_light := scene.get_node("RoomViewport/Room/ReceptionDesk/DeskLamp") as SpotLight3D
	_check(room_has_light.light_energy > 0.0, "Abajur do balcão aceso")
	Presenter.dia_em_andamento = null
	scene.queue_free()
	await process_frame
	print("CENTER_LIGHT_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
