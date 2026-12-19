extends SceneTree
## Run with --headless --windowed --resolution 640x360 --fixed-fps 60.

const ORIENTATION := "res://src/gameplay/reception_25d/scripts/visitor_orientation.gd"
const CAMERA := "res://src/gameplay/reception_25d/scripts/reception_camera.gd"

var checks := 0
var failures := 0
var console: CanvasLayer
var cheat: CanvasLayer
var probe: Probe


## Stands in for the game: records every key that survives up to each input stage.
class Probe:
	extends Node
	var seen: Array[String] = []

	func _input(event: InputEvent) -> void:
		if event is InputEventKey:
			seen.append("input:%d:%s" % [event.keycode, event.pressed])

	func _unhandled_key_input(event: InputEvent) -> void:
		seen.append("unhandled:%d:%s" % [event.keycode, event.pressed])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(await _scenario(), "scenario completed")
	print("DEV_CONSOLE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _event(code: Key, pressed: bool, unicode := 0, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.unicode = unicode
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)


func _key(code: Key, unicode := 0) -> void:
	_event(code, true, unicode)
	_event(code, false)


func _type(line: String) -> void:
	for character in line:
		var code := character.to_upper().unicode_at(0) as Key
		_key(code, character.unicode_at(0))


func _open() -> void:
	_key(KEY_SLASH, 47)


## The opening "/" is already in the bar, so only the rest of the line is typed.
func _command(line: String) -> void:
	_open()
	_type(line.trim_prefix("/"))
	_key(KEY_ENTER)


func _last() -> String:
	return console.log_lines[-1] if not console.log_lines.is_empty() else ""


func _scenario() -> bool:
	await _frames(3)
	console = root.get_node("DevConsole")
	cheat = root.get_node("CheatMenu")
	console.set_process(false)

	var scene := Node.new()
	probe = Probe.new()
	scene.add_child(probe)
	root.add_child(scene)
	current_scene = scene
	await _frames(2)
	_check(console.get_index() == root.get_child_count() - 1, "console stays last (first in _input)")

	# Opening key.
	_event(KEY_SLASH, true, 47)
	_check(console.is_open(), "/ opens")
	_check(console.text == "/", "opening / is the first character")
	_event(KEY_SLASH, true, 47, true)
	_check(console.text == "/", "echo of the opening / is not typed")
	_event(KEY_SLASH, false)
	_key(KEY_SLASH, 47)
	_check(console.text == "//", "a later / is typed")
	_key(KEY_ESCAPE)
	_check(not console.is_open(), "Esc closes")
	_check(probe.seen.is_empty(), "no press or release of //Esc reached the game: %s" % [probe.seen])
	for unicode: int in [47, 0]:
		_key(KEY_KP_DIVIDE, unicode)
		_check(console.is_open() and console.text == "/", "numpad / opens (unicode %d)" % unicode)
		_key(KEY_ESCAPE)
	# The character decides, not the key: ABNT2 has / elsewhere, possibly behind AltGr.
	var altgr := InputEventKey.new()
	altgr.keycode = KEY_Q
	altgr.physical_keycode = KEY_Q
	altgr.unicode = 47
	altgr.ctrl_pressed = true
	altgr.alt_pressed = true
	altgr.pressed = true
	root.push_input(altgr, true)
	_check(console.is_open() and console.text == "/", "AltGr+Q producing / opens")
	_event(KEY_Q, false)
	_key(KEY_ESCAPE)
	_key(KEY_SLASH, 59)
	_check(not console.is_open(), "the US slash position typing ; does not open")
	for code: Key in [KEY_0, KEY_KP_0]:
		_key(code, 48)
		_check(not console.is_open(), "0 does not open (key %d)" % code)

	# Nothing reaches the game while open.
	probe.seen.clear()
	_open()
	_type("abc pf12")
	for code: Key in [KEY_F9, KEY_SPACE, KEY_LEFT, KEY_TAB, KEY_UP, KEY_PAGEUP, KEY_SHIFT]:
		_key(code)
	_check(probe.seen.is_empty(), "no key reached _input or _unhandled while open: %s" % [probe.seen])
	_key(KEY_ESCAPE)
	_key(KEY_X, 120)
	_check(probe.seen.has("unhandled:%d:true" % KEY_X), "control: keys reach the game when closed")

	# Enter: its echo and release stay swallowed after the bar is gone.
	probe.seen.clear()
	_open()
	_type("fw")
	_event(KEY_ENTER, true)
	_check(not console.is_open(), "Enter closes the bar immediately")
	_event(KEY_ENTER, true, 0, true)
	_event(KEY_ENTER, false)
	_check(probe.seen.is_empty(), "Enter echo/release do not leak: %s" % [probe.seen])
	_check(_last() == "avanço rápido: ligado", "/fw answers its state")
	_command("/fw")
	console.commands.resize(1)

	# Parser.
	for case: Array in [["/help", "help"], ["  /FPS  ", "fps"], ["/jump now", "jump"],
			["/fw", "fw"], ["/nope", ""], ["jump", ""], ["/", ""], ["", ""]]:
		_check(console.parse(case[0]) == case[1], "parse %s" % [case])
	var before: int = console.log_lines.size()
	_command("/nope")
	_check(console.log_lines.size() == before + 2, "unknown: echo plus one line")
	_check(_last().begins_with("Comando desconhecido"), "unknown message")
	before = console.log_lines.size()
	_command("/help")
	var help := "\n".join(console.log_lines.slice(before))
	for command: String in ["/help", "/jump", "/fps", "/fw"]:
		_check(help.contains(command), "help lists " + command)

	# History and recall.
	_check(console.commands == PackedStringArray(["/fw", "/nope", "/help"]), "command history")
	_open()
	_check(console._log.text == "\n".join(console.log_lines), "opening shows the whole log")
	_type("dr")
	_key(KEY_UP)
	_check(console.text == "/help", "up: newest")
	_key(KEY_UP)
	_key(KEY_UP)
	_key(KEY_UP)
	_check(console.text == "/fw", "up: clamps at oldest")
	_key(KEY_DOWN)
	_check(console.text == "/nope", "down: newer")
	_key(KEY_DOWN)
	_key(KEY_DOWN)
	_check(console.text == "/dr", "down: restores the draft")
	_key(KEY_BACKSPACE)
	_check(console.text == "/d", "backspace")
	_key(KEY_ESCAPE)
	_command("")
	_check(console.commands.size() == 3, "empty Enter is not recorded")
	_check_extra_variants()

	# Scrolling.
	for index in 80:
		console.log_lines.append("linha %d" % index)
	_open()
	await _frames(4)
	console.advance(0.0)
	await _frames(4)
	var bar: VScrollBar = console._log.get_v_scroll_bar()
	bar.value = bar.max_value
	var bottom := bar.value
	_check(bottom > 0.0, "long history overflows")
	_key(KEY_PAGEUP)
	_check(bar.value < bottom, "PageUp scrolls up")
	var paged := bar.value
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	root.push_input(wheel, true)
	_check(bar.value < paged, "wheel scrolls up")
	_check(not console._log.scroll_following, "scrolled up: not pinned to the end")
	for step in 80:
		_key(KEY_PAGEDOWN)
	_check(console._log.scroll_following, "PageDown to the end pins again")
	_key(KEY_ESCAPE)

	# Fade on simulated frames.
	_check(not console._bar.visible and console._log.visible, "bar gone at once, lines remain")
	_check(console._log.get_parsed_text().count("\n") == console.RECENT_LINES - 1, "only recent lines")
	for frame in 49:
		console.advance(0.1)
	_check(is_equal_approx(console._log.modulate.a, 1.0), "opaque at 4.9 s")
	for frame in 6:
		console.advance(0.1)
	_check(absf(console._log.modulate.a - 0.5) < 0.02, "half alpha at 5.5 s")
	_check(console._log.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fading log ignores mouse")
	_check(bar.mouse_filter == Control.MOUSE_FILTER_IGNORE, "its scrollbar ignores mouse")
	_check(console._log.focus_mode == Control.FOCUS_NONE, "fading log takes no focus")
	probe.seen.clear()
	_key(KEY_X, 120)
	_check(probe.seen.has("unhandled:%d:true" % KEY_X), "fading log takes no keys")
	for frame in 6:
		console.advance(0.1)
	_check(not console._log.visible, "hidden after 6 s")
	_open()
	_check(console._log.visible, "reopen shows the log")
	_check(is_equal_approx(console._log.modulate.a, 1.0), "reopen restores alpha")
	console.advance(30.0)
	_check(is_equal_approx(console._log.modulate.a, 1.0), "no fade while open")

	# Layout at 640x360.
	await _frames(3)
	console.advance(0.0)
	var screen := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var bar_rect: Rect2 = console._bar.get_rect()
	var log_rect: Rect2 = console._log.get_rect()
	_check(screen.encloses(bar_rect) and screen.encloses(log_rect), "bar and log inside the screen")
	_check(log_rect.end.y <= bar_rect.position.y, "log sits above the bar")
	_check(bar_rect.position.x < 16 and bar_rect.end.y > screen.size.y - 16, "bottom-left corner")
	_key(KEY_ESCAPE)

	# /fps.
	_command("/fps")
	_check(console._fps.visible and _last().contains("ligado"), "/fps turns on")
	_check(console._fps.mouse_filter == Control.MOUSE_FILTER_IGNORE, "fps ignores mouse")
	for frame in 29:
		console.advance(1.0 / 60.0)
	_check(console._fps.text.begins_with("--"), "no refresh before 0.5 s")
	for frame in 2:
		console.advance(1.0 / 60.0)
	_check(console._fps.text == "60 FPS | 16.7 ms", "refresh at 0.5 s: " + console._fps.text)
	_command("/fps")
	_check(not console._fps.visible and _last().contains("desligado"), "/fps turns off")

	_check(await _fast_forward(scene), "fast forward scenario completed")
	_check(_caret_editing(), "caret scenario completed")

	# Polled A/D camera look is suspended while typing.
	var camera: Camera3D = load(CAMERA).new()
	camera.keyboard_look = true
	scene.add_child(camera)
	await _frames(2)
	_open()
	_check(not camera.keyboard_look, "keyboard_look off while open")
	_key(KEY_ESCAPE)
	_check(camera.keyboard_look, "keyboard_look restored")
	camera.keyboard_look = false
	_open()
	_key(KEY_ESCAPE)
	_check(not camera.keyboard_look, "a camera that had it off stays off")
	camera.free()

	# P: no longer opens CheatMenu; still the PAPER/BILLBOARD toggle (_input, in the scene).
	var orientation: Node = load(ORIENTATION).new()
	orientation.set_process(false)
	orientation.sprite = load("res://src/gameplay/reception_25d/scripts/test_sprite.gd").new()
	orientation.movement = load("res://src/gameplay/reception_25d/scripts/visitor_movement.gd").new()
	orientation.movement.visitor = Node3D.new()
	for node: Node in [orientation.sprite, orientation.movement.visitor, orientation.movement]:
		node.set_process(false)
	orientation.camera = Camera3D.new()
	scene.add_child(orientation.camera)
	scene.add_child(orientation.sprite)
	scene.add_child(orientation.movement.visitor)
	scene.add_child(orientation)
	orientation.set_process(false)
	await _frames(2)
	_check(orientation.allow_mode_key, "PAPER/BILLBOARD key is live in this test")
	var mode: int = orientation.orientation_mode
	_open()
	_type("jump")
	_check(console.text == "/jump", "p is typed into the bar")
	_check(not cheat.is_open() and not paused, "p in the bar does not open CheatMenu")
	_check(orientation.orientation_mode == mode, "p in the bar does not toggle PAPER/BILLBOARD")
	_key(KEY_ESCAPE)
	_check(not cheat.is_open(), "Esc without executing does not open CheatMenu")
	_key(KEY_P, 112)
	_check(orientation.orientation_mode != mode, "control: P toggles PAPER/BILLBOARD when closed")
	_check(not cheat.is_open(), "control: that P was consumed by the scene")
	orientation.allow_mode_key = false
	probe.seen.clear()
	_key(KEY_P, 112)
	_check(probe.seen.has("unhandled:%d:true" % KEY_P), "control: that P reached unhandled input")
	_check(not cheat.is_open() and not paused, "P with the bar closed does not open CheatMenu")
	cheat.open()
	_check(cheat.is_open() and paused, "CheatMenu.open() still opens")
	_key(KEY_P, 112)
	_check(cheat.is_open() and paused, "P does not close CheatMenu")
	_open()
	_check(not console.is_open(), "/ does not open over CheatMenu")
	_key(KEY_ESCAPE)
	_check(not cheat.is_open() and not paused, "CheatMenu still closes with Esc")

	# /jump goes through CheatMenu.open(), including its own availability rules.
	_command("/jump")
	_check(cheat.is_open() and paused, "/jump opens the real CheatMenu")
	_check(_last() == "CheatMenu aberto.", "/jump logs success")
	cheat.close()
	current_scene = null
	_command("/jump")
	_check(not cheat.is_open(), "/jump respects CheatMenu._can_use")
	_check(_last() == "CheatMenu indisponível agora.", "/jump logs refusal")

	# A focused text field keeps its slash.
	var field := LineEdit.new()
	scene.add_child(field)
	field.grab_focus()
	await _frames(2)
	_open()
	_check(not console.is_open(), "/ does not open while a LineEdit has focus")

	orientation.movement.visitor = null
	Engine.time_scale = 1.0
	scene.queue_free()
	await _frames(3)
	return true


## /extra accepts the five random visitor looks and nothing else.
func _check_extra_variants() -> void:
	const VARIANTS := ["male_1", "male_2", "male_3", "woman_1", "woman_2"]
	var pools: Array[Texture2D] = []
	for path in ["res://src/npcs/resources/Day1/common_npc_male1.tres",
			"res://src/npcs/resources/Day1/common_npc_female1.tres"]:
		pools.append_array((load(path) as VisitorData).sprites)
	var textures: Dictionary = console.EXTRA_TEXTURES
	_check(textures.keys() == VARIANTS, "/extra lists the five random looks: %s" % [textures.keys()])
	for variant: String in VARIANTS:
		var texture: Texture2D = textures.get(variant)
		_check(texture != null and pools.has(texture),
			"/extra %s admits a texture from the common visitor pools" % variant)
	_check(textures.get("male_3") != null
		and textures["male_3"].resource_path.ends_with("/npc_male_3/npc_male_3.png"),
		"/extra male_3 admits the teal-suit visitor")
	var history: int = console.commands.size()
	var usage := "[" + "|".join(VARIANTS) + "]"
	console.execute("/help")
	_check(_help_line("/extra").contains(usage), "help lists /extra " + usage)
	console.execute("/extra male_4")
	_check(_last() == "Uso: /extra " + usage, "unknown variant shows the five-look usage")
	for variant: String in VARIANTS:
		console.execute("/extra " + variant.to_upper())
		_check(not _last().begins_with("Uso:"), "/extra accepts %s" % variant)
	console.commands.resize(history)


func _help_line(command: String) -> String:
	for line in console.log_lines:
		if line.begins_with(command + " - "):
			return line
	return ""


func _fast_forward(scene: Node) -> bool:
	var keys := [
		[KEY_1, KEY_2, KEY_3, KEY_4, KEY_5], [KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5],
	]
	_check(not console.fast_forward and Engine.time_scale == 1.0, "/fw starts off at 1x")
	for row: Array in keys:
		for code: Key in row:
			probe.seen.clear()
			_key(code)
			_check(Engine.time_scale == 1.0, "off: key %d changes nothing" % code)
			_check(probe.seen.has("unhandled:%d:true" % code), "off: key %d reaches the game" % code)

	_command("/fw")
	_check(console.fast_forward and _last() == "avanço rápido: ligado", "/fw turns on")
	_check(Engine.time_scale == 1.0, "turning on does not change the speed")
	for row: Array in keys:
		for index in [1, 2, 3, 4, 0]:
			probe.seen.clear()
			_key(row[index])
			_check(Engine.time_scale == index + 1, "on: key %d => %dx" % [row[index], index + 1])
			_check(_last() == "velocidade: %dx" % (index + 1), "on: speed is logged")
			_check(probe.seen.is_empty(), "on: press and release of %d are consumed" % row[index])

	_key(KEY_3)
	_event(KEY_5, true, 0, true)
	_check(Engine.time_scale == 3.0, "an echo does not change the speed")
	var shifted := InputEventKey.new()
	shifted.keycode = KEY_5
	shifted.physical_keycode = KEY_5
	shifted.shift_pressed = true
	shifted.pressed = true
	root.push_input(shifted, true)
	_event(KEY_5, false)
	_check(Engine.time_scale == 3.0, "Shift+5 does not change the speed")

	_open()
	for digit in range(1, 6):
		_key((KEY_0 + digit) as Key, 48 + digit)
		_check(Engine.time_scale == 3.0, "bar open: %d does not change the speed" % digit)
	_key(KEY_KP_5, 53)
	_check(console.text == "/123455" and Engine.time_scale == 3.0, "bar open: digits are text")
	_key(KEY_ESCAPE)

	var field := LineEdit.new()
	scene.add_child(field)
	field.grab_focus()
	await _frames(2)
	_key(KEY_5, 53)
	_check(Engine.time_scale == 3.0, "a focused LineEdit keeps its digits")
	field.free()

	paused = true
	_key(KEY_4)
	_check(Engine.time_scale == 4.0 and paused, "keys work while paused, pause untouched")
	paused = false

	# /fps and the fade get real time: a scaled delta must be divided back.
	_command("/fps")
	Engine.time_scale = 5.0
	for frame in 31:
		console._process(5.0 / 60.0)
	_check(console._fps.text == "60 FPS | 16.7 ms", "/fps at 5x: " + console._fps.text)
	_check(is_equal_approx(console._log.modulate.a, 1.0), "log does not fade 5x sooner")
	_command("/fps")

	_command("/fw")
	_check(not console.fast_forward and _last() == "avanço rápido: desligado", "/fw turns off")
	_check(Engine.time_scale == 1.0, "turning off restores 1x")
	_key(KEY_5)
	_check(Engine.time_scale == 1.0, "off again: 5 does nothing")

	# Reaching a main menu resets; any other scene does not. The real signal, stand-in scenes.
	_command("/fw")
	var cases := [["res://other.tscn", 5.0]]
	for path: String in console.MENU_SCENES:
		_check(ResourceLoader.exists(path), "menu scene exists: " + path)
		cases.append([path, 1.0])
	for case: Array in cases:
		var stand_in := Node.new()
		stand_in.scene_file_path = case[0]
		root.add_child(stand_in)
		current_scene = stand_in
		Engine.time_scale = 5.0
		scene_changed.emit()
		_check(Engine.time_scale == case[1], "scene_changed to %s => %.0fx" % case)
		current_scene = scene
		stand_in.free()
	_check(console.MENU_SCENES.has(ProjectSettings.get_setting("application/run/main_scene")),
			"the main scene is a reset target")
	_command("/fw")
	await _frames(2)
	return true


func _caret_editing() -> bool:
	_open()
	_type("fps")
	_check(console.text == "/fps" and console.caret == 4, "caret follows typing")
	_key(KEY_LEFT)
	_key(KEY_LEFT)
	_check(console.caret == 2 and console._bar.text == "/f_ps", "left moves the drawn caret")
	_type("x")
	_check(console.text == "/fxps" and console.caret == 3, "insert in the middle")
	_key(KEY_BACKSPACE)
	_check(console.text == "/fps" and console.caret == 2, "backspace removes before the caret")
	_key(KEY_DELETE)
	_check(console.text == "/fs" and console.caret == 2, "Delete removes at the caret")
	_key(KEY_HOME)
	_check(console.caret == 0 and console._bar.text == "_/fs", "Home")
	_key(KEY_LEFT)
	_key(KEY_BACKSPACE)
	_check(console.text == "/fs" and console.caret == 0, "left and backspace clamp at the start")
	_key(KEY_END)
	_check(console.caret == 3 and console._bar.text == "/fs_", "End")
	_key(KEY_RIGHT)
	_key(KEY_DELETE)
	_check(console.text == "/fs" and console.caret == 3, "right and Delete clamp at the end")
	_key(KEY_LEFT)
	_key(KEY_RIGHT)
	_check(console.caret == 3, "right moves forward")
	_key(KEY_HOME)
	_key(KEY_UP)
	_check(console.caret == console.text.length(), "recall puts the caret at the end")
	_key(KEY_DOWN)
	_check(console.text == "/fs" and console.caret == 3, "the draft returns with the caret at the end")
	_key(KEY_ESCAPE)
	_open()
	_check(console.text == "/" and console.caret == 1, "reopening resets the caret")
	_key(KEY_ESCAPE)
	return true
