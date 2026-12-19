extends SceneTree
## Run with --headless --fixed-fps 60 in an isolated QA environment.

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const SCHEDULE := "res://src/gameplay/schedules/day%d.tres"
const Day5Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
## No screen warp in any gameplay day, at rest or during glitches (day 4 shares the day 3 look).
const IDLE_DISTORTION := [0.0, 0.0, 0.0, 0.0]
const GLITCH_DISTORTION := [0.0, 0.0, 0.0, 0.0]
## Day 4 keeps the Day 3 vignette and only adds grain and aberration during glitches.
const IDLE_VIGNETTE := [0.32, 0.45, 0.6, 0.6]
const IDLE_GRAIN := [0.025, 0.04, 0.06, 0.0]
const IDLE_ABERRATION := [0.0, 0.5, 1.1, 0.0]
## With glitch(0.5): grain + 0.025, aberration + 2.0.
const GLITCH_GRAIN := [0.05, 0.065, 0.085, 0.025]
const GLITCH_ABERRATION := [2.0, 2.5, 3.1, 2.0]

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for day in range(1, 5):
		_check(await _check_day(day), "Day %d distortion scenario completed" % day)
	await _check_day5_room_view()
	print("RECEPTION_DISTORTION_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check_day(day: int) -> bool:
	seed(4203)
	var scene: Node = load(SCENE).instantiate()
	scene.dia_em_andamento = load(SCHEDULE % day)
	root.add_child(scene)
	current_scene = scene
	var material := scene.get_node("RoomView").material as ShaderMaterial
	var correct_scene: bool = scene.session.day_number == day and material != null
	if correct_scene:
		_check_parameter(material, "distortion", IDLE_DISTORTION[day - 1], day)
		_check_parameter(material, "grain", IDLE_GRAIN[day - 1], day)
		_check_parameter(material, "aberration", IDLE_ABERRATION[day - 1], day)
		scene.director.glitch(0.5)
		scene.director._update_post(0.0)
		_check_parameter(material, "distortion", GLITCH_DISTORTION[day - 1], day)
		_check_parameter(material, "vignette", IDLE_VIGNETTE[day - 1], day)
		_check_parameter(material, "grain", GLITCH_GRAIN[day - 1], day)
		_check_parameter(material, "aberration", GLITCH_ABERRATION[day - 1], day)
		scene.director._post_pulse = 0.4
		scene.director._update_post(0.0)
		_check_parameter(material, "red_pulse", 0.4, day)
		_check_parameter(material, "vignette", IDLE_VIGNETTE[day - 1] + 0.14, day)
		_check_parameter(material, "distortion", 0.0, day)
		scene.director._update_post(1.0)
		_check_parameter(material, "grain", IDLE_GRAIN[day - 1], day)
		_check_parameter(material, "aberration", IDLE_ABERRATION[day - 1], day)
	scene.dia_em_andamento = null
	scene.queue_free()
	await process_frame
	return correct_scene


func _check_day5_room_view() -> void:
	for path in [Day5Campaign.RECEPTION_SCENE, Day5Campaign.EPILOGUE_SCENE]:
		var scene: Node = load(path).instantiate()
		root.add_child(scene)
		current_scene = scene
		var view := scene.get_node("RoomView") as Sprite2D
		_check(view.material == null, "Day 5 %s keeps RoomView without a post material" % path)
		scene.queue_free()
		await process_frame


func _check_parameter(
	material: ShaderMaterial, parameter: String, expected: float, day: int
) -> void:
	var actual: Variant = material.get_shader_parameter(parameter)
	_check(
		actual is float and is_equal_approx(actual, expected),
		"Day %d %s: expected %s, got %s" % [day, parameter, expected, actual]
	)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
