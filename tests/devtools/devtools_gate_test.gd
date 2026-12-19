extends SceneTree
## DevGate: no release sem "--dev" nenhuma ferramenta de desenvolvimento reage; em debug ou com
## "--dev", todas reagem. O release é simulado com DevGate.forced = false
## (o binário de teste é debug).
## Rodar SEMPRE com --fixed-fps 60 e ELEVATOR_QA_DIR apontando para uma pasta temporária:
## godot --headless --fixed-fps 60 --path . -s res://tests/devtools/devtools_gate_test.gd

const RECEPTION_2D := "res://src/gameplay/reception/scenes/reception.tscn"
const RECEPTION_3D := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const RECEPTION_BASE := "res://src/gameplay/reception_25d/scenes/reception.tscn"
## load() em tempo de execução: os autoloads ainda não existem quando o script compila.
const PRESENTATION := "res://src/gameplay/reception_25d/scripts/reception_presentation.gd"

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_environment("ELEVATOR_QA_DIR").is_empty():
		push_error("Defina ELEVATOR_QA_DIR com uma pasta temporária.")
		quit(2)
		return
	_check(await _scenario(), "scenario completed")
	DevGate.forced = null
	print("DEVTOOLS_GATE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _key(code: Key, unicode := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = unicode
		event.pressed = down
		root.push_input(event, true)


func _wait_scene(path: String) -> bool:
	for frame in 1200:
		if is_instance_valid(current_scene) and current_scene.scene_file_path == path \
				and not root.get_node("SceneTransition").is_busy():
			return true
		await process_frame
	return false


func _wait_transition() -> void:
	var transition: Node = root.get_node("SceneTransition")
	for frame in 1200:
		if not transition.is_busy():
			return
		await process_frame


func _scenario() -> bool:
	_gate_rule()
	await _cheat_menu()
	await _console()
	_development_tutorial()
	await _free_camera_and_scene_keys()
	await _skip_day_2d()
	await _skip_day_3d()
	return true


## The rule itself: debug build OR "--dev" (anywhere on the command line).
func _gate_rule() -> void:
	_check(not DevGate.evaluate(false, PackedStringArray()), "release without --dev: off")
	_check(not DevGate.evaluate(false, PackedStringArray(["--devx", "dev"])),
		"only the exact --dev counts")
	_check(DevGate.evaluate(false, PackedStringArray(["--dev"])), "release with --dev: on")
	_check(DevGate.evaluate(true, PackedStringArray()), "debug build: on")
	DevGate.forced = null
	_check(DevGate.enabled() == OS.is_debug_build() or "--dev" in OS.get_cmdline_user_args(),
		"enabled() follows the build when not forced")
	DevGate.forced = false
	_check(not DevGate.enabled(), "forced release: off")
	DevGate.forced = true
	_check(DevGate.enabled(), "forced --dev: on")


func _cheat_menu() -> void:
	var cheat: Node = root.get_node("CheatMenu")
	var transition: Node = root.get_node("SceneTransition")
	var blank := Node.new()
	change_scene_to_node(blank)
	await _frames(3)
	DevGate.forced = false
	cheat.open()
	_check(not cheat.is_open() and not paused, "release: CheatMenu.open() does nothing")
	cheat.go_to_day5_scene()
	cheat.go_to_day(1)
	await _frames(2)
	_check(not transition.is_busy() and current_scene == blank, "release: CheatMenu jumps do nothing")
	DevGate.forced = true
	cheat.open()
	_check(cheat.is_open() and paused, "--dev: CheatMenu opens")
	cheat.close()
	_check(not cheat.is_open() and not paused, "--dev: CheatMenu closes")


func _console() -> void:
	var console: Node = root.get_node("DevConsole")
	DevGate.forced = false
	_key(KEY_SLASH, 47)
	await _frames(1)
	_check(not console.is_open(), "release: / does not open the console")
	var lines: int = console.log_lines.size()
	console.execute("/fw")
	console.execute("/jump")
	_check(console.log_lines.size() == lines and not console.fast_forward,
		"release: commands do nothing")
	_check(not root.get_node("CheatMenu").is_open() and not paused,
		"release: /jump does not open CheatMenu")
	console.open()
	_check(not console.is_open(), "release: open() does nothing")
	DevGate.forced = true
	_key(KEY_SLASH, 47)
	await _frames(1)
	_check(console.is_open(), "--dev: / opens the console")
	_key(KEY_ESCAPE)
	await _frames(1)
	_check(not console.is_open(), "--dev: Esc closes the console")
	console.execute("/fw")
	_check(console.fast_forward, "--dev: /fw toggles fast-forward")
	console.execute("/fw")
	_check(not console.fast_forward and Engine.time_scale == 1.0, "--dev: /fw toggles back")


func _development_tutorial() -> void:
	var store := CampaignSaveStore.new(OS.get_environment("ELEVATOR_QA_DIR").path_join("gate_saves"))
	var run: Node = root.get_node("CampaignRun")
	DevGate.forced = false
	_check(run.start_development_tutorial(1, store).error == ERR_UNAVAILABLE,
		"release: development tutorial refused")
	DevGate.forced = true
	# Empty slot: refused for another reason, i.e. past the gate (campaign_flow covers the launch).
	_check(run.start_development_tutorial(1, store).error not in [OK, ERR_UNAVAILABLE],
		"--dev: development tutorial passes the gate")


## Free camera (F), the P orientation toggle and the 1/2/R movement test of the base 2.5D scene.
func _free_camera_and_scene_keys() -> void:
	var scene: Node = load(RECEPTION_BASE).instantiate()
	root.add_child(scene)
	await _frames(2)
	var debug: Node = scene.get_node("DebugFreeCamera")
	var orientation: Node = scene.get_node("VisitorOrientation")
	var movement_test: Node = scene.get_node("VisitorMovementTest")
	var mode: int = orientation.orientation_mode
	DevGate.forced = false
	_key(KEY_F)
	_check(debug.enable_debug_exploration and not debug.active,
		"release: F does not open the free camera")
	_key(KEY_P)
	_check(orientation.orientation_mode == mode, "release: P does not toggle the orientation")
	_key(KEY_1)
	_check(not movement_test._waiting_for_open, "release: 1 does not start the movement test")
	DevGate.forced = true
	_key(KEY_F)
	_check(debug.active, "--dev: F opens the free camera")
	_key(KEY_F)
	_check(not debug.active, "--dev: F closes the free camera")
	_key(KEY_P)
	_check(orientation.orientation_mode != mode, "--dev: P toggles the orientation")
	_key(KEY_P)
	_key(KEY_1)
	_check(movement_test._waiting_for_open, "--dev: 1 starts the movement test")
	scene.queue_free()
	await _frames(2)


func _skip_day_2d() -> void:
	_check(change_scene_to_file(RECEPTION_2D) == OK, "2D reception loads")
	_check(await _wait_scene(RECEPTION_2D), "2D reception ready")
	await _frames(10)
	var scene: Node = current_scene
	DevGate.forced = false
	_key(KEY_F9)
	await _frames(2)
	_check(not scene._saindo and not root.get_node("SceneTransition").is_busy(),
		"release: F9 does not skip the 2D day")
	DevGate.forced = true
	_key(KEY_F9)
	await _frames(1)
	_check(scene._saindo, "--dev: F9 skips the 2D day")
	await _wait_transition()
	await _frames(5)


func _skip_day_3d() -> void:
	var Presentation: GDScript = load(PRESENTATION)
	Presentation.dia_em_andamento = null
	_check(change_scene_to_file(RECEPTION_3D) == OK, "3D reception loads")
	_check(await _wait_scene(RECEPTION_3D), "3D reception ready")
	await _frames(10)
	var scene: Node = current_scene
	var stage: int = scene.stage
	# Straight to the scene's key handler: during Marta's intro the dialogue takes keys first,
	# so a pushed F9 would not reach it even in debug. This isolates the gate.
	DevGate.forced = false
	scene._unhandled_key_input(_f9())
	await _frames(2)
	_check(scene.stage == stage and scene.stage != Presentation.Stage.LEAVING_SCENE
		and not root.get_node("SceneTransition").is_busy(), "release: F9 does not skip the 3D day")
	DevGate.forced = true
	scene._unhandled_key_input(_f9())
	_check(scene.stage == Presentation.Stage.LEAVING_SCENE, "--dev: F9 skips the 3D day")
	await _wait_transition()
	await _frames(5)
	Presentation.dia_em_andamento = null


func _f9() -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_F9
	event.physical_keycode = KEY_F9
	event.pressed = true
	return event
