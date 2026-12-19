extends CanvasLayer
## Console de desenvolvimento (abre com "/"). Teclado só por _input, sem ações no InputMap.
##
## O console se mantém como último filho de root: a Godot entrega _input em ordem inversa da
## árvore, então sem isso a cena veria as teclas digitadas antes dele.

## Desliga o console em qualquer build. No release, sem "--dev", ele já fica inerte (DevGate).
const CONSOLE_ENABLED := true
const LINGER_SECONDS := 5.0
const FADE_SECONDS := 1.0
const RECENT_LINES := 8
const FPS_REFRESH_SECONDS := 0.5
const MAX_INPUT_LENGTH := 120
const SCROLL_STEP := 24.0
const FONT := preload("res://assets/fonts/pixeloid_sans.ttf")
const FONT_SIZE := 8
const PANEL_COLOR := Color(0.25, 0.25, 0.25, 0.72)
const MARGIN := 4.0
const WIDTH := 332.0
const INPUT_HEIGHT := 16.0
const MAX_LOG_HEIGHT := 160.0
const COMMANDS := {
	"help": "lista os comandos",
	"extra": "admite um figurante [male_1|male_2|male_3|woman_1|woman_2] (debug)",
	"jump": "abre o seletor de dias (CheatMenu)",
	"fps": "liga/desliga o contador de FPS",
	"fw": "liga/desliga o avanço rápido (teclas 1-5 = 1x-5x)",
}
const EXTRA_TEXTURES := {
	"male_1": preload("res://src/npcs/assets/npc_male_1/npc_male_1_frame_1.png"),
	"male_2": preload("res://src/npcs/assets/npc_male_2/npc_male_2 .png"),
	"male_3": preload("res://src/npcs/assets/npc_male_3/npc_male_3.png"),
	"woman_1": preload("res://src/npcs/assets/npc_woman_1/npc mulher 1.png"),
	"woman_2": preload("res://src/npcs/assets/npc_woman_2/npc_woman_2.png"),
}
const SPEED_KEYS := {
	KEY_1: 1, KEY_2: 2, KEY_3: 3, KEY_4: 4, KEY_5: 5,
	KEY_KP_1: 1, KEY_KP_2: 2, KEY_KP_3: 3, KEY_KP_4: 4, KEY_KP_5: 5,
}
const MENU_SCENES: Array[String] = [
	"res://src/ui/menus/scenes/menu_urban_blockout.tscn",
	"res://src/ui/menus/scenes/menu.tscn",
]

var log_lines := PackedStringArray()
var commands := PackedStringArray()
var text := ""
## Posição de edição em text, de 0 a text.length().
var caret := 0
var fast_forward := false

var _open := false
var _recall := 0
var _draft := ""
var _fade_elapsed := INF
var _opening_key: Key = KEY_NONE
## Teclas cujo pressionamento o console consumiu; o eco e a soltura também não vão ao jogo.
var _swallowed := {}
## Câmeras com keyboard_look suspenso: elas leem A/D por polling, fora do alcance de _input.
var _suspended: Array[Node] = []
var _fps_frames := 0
var _fps_elapsed := 0.0

var _log: RichTextLabel
var _bar: Label
var _fps: Label


func _ready() -> void:
	if not _enabled():
		set_process(false)
		set_process_input(false)
		return
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	get_tree().root.child_order_changed.connect(_schedule_keep_first)
	get_tree().scene_changed.connect(_on_scene_changed)
	_schedule_keep_first()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_swallowed.clear()


func is_open() -> bool:
	return _open


static func _enabled() -> bool:
	return CONSOLE_ENABLED and DevGate.enabled()


func open() -> void:
	if _open or not _enabled():
		return
	_open = true
	text = ""
	caret = 0
	_draft = ""
	_recall = commands.size()
	_bar.show()
	_refresh_bar()
	_show_lines(log_lines)
	_suspend_cameras()


func close() -> void:
	if not _open:
		return
	_open = false
	text = ""
	caret = 0
	_bar.hide()
	_restore_cameras()
	_show_recent()


static func parse(line: String) -> String:
	var clean := line.strip_edges()
	if not clean.begins_with("/"):
		return ""
	var command := clean.substr(1).get_slice(" ", 0).to_lower()
	return command if COMMANDS.has(command) else ""


func execute(line: String) -> void:
	if not _enabled():
		return
	var clean := line.strip_edges()
	close()
	# "/" sozinho é o campo recém-aberto: vale como Enter vazio.
	if clean.is_empty() or clean == "/":
		return
	commands.append(clean)
	log_lines.append("> " + clean)
	match parse(clean):
		"help":
			for command: String in COMMANDS:
				log_lines.append("/%s - %s" % [command, COMMANDS[command]])
		"jump":
			log_lines.append(_jump())
		"extra":
			log_lines.append(_extra(clean))
		"fps":
			_fps.visible = not _fps.visible
			_fps_frames = 0
			_fps_elapsed = 0.0
			_fps.text = "-- FPS | -- ms"
			log_lines.append("Contador de FPS " + ("ligado." if _fps.visible else "desligado."))
		"fw":
			fast_forward = not fast_forward
			if not fast_forward:
				Engine.time_scale = 1.0
			log_lines.append("avanço rápido: " + ("ligado" if fast_forward else "desligado"))
		_:
			log_lines.append("Comando desconhecido: %s (use /help)" % clean)
	_show_recent()


func _speed_for(key: InputEventKey, id: Key) -> int:
	if not fast_forward or not SPEED_KEYS.has(id) or not _can_open():
		return 0
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed or key.shift_pressed:
		return 0
	return SPEED_KEYS[id]


func _set_speed(speed: int) -> void:
	Engine.time_scale = speed
	log_lines.append("velocidade: %dx" % speed)
	_show_recent()


func _on_scene_changed() -> void:
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path in MENU_SCENES:
		Engine.time_scale = 1.0


func _jump() -> String:
	var menu := get_node_or_null(^"/root/CheatMenu")
	if menu == null:
		return "CheatMenu não encontrado."
	menu.open()
	return "CheatMenu aberto." if menu.is_open() else "CheatMenu indisponível agora."


func _extra(line: String) -> String:
	if not _enabled():
		return "/extra disponível apenas em debug ou com --dev."
	var args := line.replace("\t", " ").split(" ", false)
	if args.size() > 2 or (args.size() == 2 and not EXTRA_TEXTURES.has(args[1].to_lower())):
		return "Uso: /extra [male_1|male_2|male_3|woman_1|woman_2]"
	var scene := get_tree().current_scene
	var ambient := scene.get_node_or_null(^"AmbientCirculation") if scene else null
	if ambient == null or not ambient.has_method("force_entry"):
		return "/extra requer a recepção 3D."
	var texture: Texture2D = EXTRA_TEXTURES[args[1].to_lower()] if args.size() == 2 else null
	var admitted: Texture2D = ambient.force_entry(texture)
	return "Figurante entrou: %s" % admitted.resource_path if admitted else "Entrada indisponível agora."


func _input(event: InputEvent) -> void:
	if not _enabled():
		return
	var button := event as InputEventMouseButton
	if button and _open:
		if button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			get_viewport().set_input_as_handled()
			if button.pressed:
				_scroll(-SCROLL_STEP if button.button_index == MOUSE_BUTTON_WHEEL_UP else SCROLL_STEP)
		return
	var key := event as InputEventKey
	if key == null:
		return
	var id: Key = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	if not key.pressed:
		if _swallowed.erase(id):
			get_viewport().set_input_as_handled()
		if id == _opening_key:
			_opening_key = KEY_NONE
		return
	if _open:
		_swallowed[id] = true
		get_viewport().set_input_as_handled()
		if not (key.echo and id == _opening_key):
			_type(key)
	elif key.echo:
		if _swallowed.has(id):
			get_viewport().set_input_as_handled()
	elif _is_open_key(key) and _can_open():
		_swallowed[id] = true
		_opening_key = id
		get_viewport().set_input_as_handled()
		open()
		text = "/"
		caret = 1
		_refresh_bar()
	elif _speed_for(key, id):
		_swallowed[id] = true
		get_viewport().set_input_as_handled()
		_set_speed(_speed_for(key, id))


func _is_open_key(key: InputEventKey) -> bool:
	# Pelo caractere, com qualquer modificador: no ABNT2 o "/" muda de tecla e pode vir com AltGr.
	if key.unicode == 47:
		return true
	if key.ctrl_pressed or key.alt_pressed or key.meta_pressed or key.shift_pressed:
		return false
	return key.keycode == KEY_KP_DIVIDE or key.physical_keycode == KEY_KP_DIVIDE


func _can_open() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return false
	var menu := get_node_or_null(^"/root/CheatMenu")
	return menu == null or not menu.is_open()


func _type(key: InputEventKey) -> void:
	match key.keycode:
		KEY_ESCAPE:
			if not key.echo:
				close()
		KEY_ENTER, KEY_KP_ENTER:
			if not key.echo:
				execute(text)
		KEY_UP:
			_recall_command(-1)
		KEY_DOWN:
			_recall_command(1)
		KEY_PAGEUP:
			_scroll(-_log.size.y * 0.8)
		KEY_PAGEDOWN:
			_scroll(_log.size.y * 0.8)
		KEY_LEFT:
			_move_caret(caret - 1)
		KEY_RIGHT:
			_move_caret(caret + 1)
		KEY_HOME:
			_move_caret(0)
		KEY_END:
			_move_caret(text.length())
		KEY_DELETE:
			text = text.erase(caret)
			_refresh_bar()
		KEY_BACKSPACE:
			if key.ctrl_pressed:
				text = ""
				caret = 0
			elif caret > 0:
				caret -= 1
				text = text.erase(caret)
			_refresh_bar()
		_:
			if key.unicode >= 32 and key.unicode != 127 and text.length() < MAX_INPUT_LENGTH:
				text = text.insert(caret, String.chr(key.unicode))
				caret += 1
				_refresh_bar()


func _move_caret(position: int) -> void:
	caret = clampi(position, 0, text.length())
	_refresh_bar()


func _recall_command(step: int) -> void:
	if commands.is_empty():
		return
	if _recall == commands.size():
		_draft = text
	_recall = clampi(_recall + step, 0, commands.size())
	text = _draft if _recall == commands.size() else commands[_recall]
	caret = text.length()
	_refresh_bar()


func _scroll(amount: float) -> void:
	var bar := _log.get_v_scroll_bar()
	bar.value += amount
	# Só volta a acompanhar o fim quando a rolagem chega lá.
	_log.scroll_following = bar.value >= bar.max_value - bar.page - 1.0


func _process(delta: float) -> void:
	# O delta vem multiplicado por Engine.time_scale; fade e /fps medem tempo real.
	advance(delta / Engine.time_scale if Engine.time_scale > 0.0 else delta)


## Avança fade e contador; separado de _process para os testes simularem quadros.
func advance(delta: float) -> void:
	if _open:
		_suspend_cameras()
	elif _log.visible:
		_fade_elapsed += delta
		_log.modulate.a = 1.0 - clampf((_fade_elapsed - LINGER_SECONDS) / FADE_SECONDS, 0.0, 1.0)
		if _fade_elapsed >= LINGER_SECONDS + FADE_SECONDS:
			_log.hide()
	if _log.visible:
		_layout_log()
	if _fps.visible:
		_fps_frames += 1
		_fps_elapsed += delta
		if _fps_elapsed >= FPS_REFRESH_SECONDS:
			_fps.text = "%d FPS | %.1f ms" % [
				roundi(_fps_frames / _fps_elapsed), _fps_elapsed * 1000.0 / _fps_frames
			]
			_fps_frames = 0
			_fps_elapsed = 0.0


func _show_recent() -> void:
	_show_lines(log_lines.slice(maxi(0, log_lines.size() - RECENT_LINES)))
	_fade_elapsed = 0.0


func _show_lines(lines: PackedStringArray) -> void:
	_log.text = "\n".join(lines)
	_log.modulate.a = 1.0
	_log.visible = not lines.is_empty()
	_log.scroll_following = true
	_layout_log()


func _layout_log() -> void:
	var height := minf(_log.get_content_height() + 4.0, MAX_LOG_HEIGHT)
	var bottom := get_viewport().get_visible_rect().size.y - MARGIN - INPUT_HEIGHT - 2.0
	_log.position = Vector2(MARGIN, bottom - height)
	_log.size = Vector2(WIDTH, height)


func _refresh_bar() -> void:
	_bar.text = text.left(caret) + "_" + text.substr(caret)
	_bar.position = Vector2(MARGIN, get_viewport().get_visible_rect().size.y - MARGIN - INPUT_HEIGHT)
	_bar.size = Vector2(WIDTH, INPUT_HEIGHT)


func _suspend_cameras() -> void:
	for camera in get_tree().root.find_children("*", "Camera3D", true, false):
		if camera.get("keyboard_look") == true:
			camera.set("keyboard_look", false)
			_suspended.append(camera)


func _restore_cameras() -> void:
	for camera in _suspended:
		if is_instance_valid(camera):
			camera.set("keyboard_look", true)
	_suspended.clear()


func _schedule_keep_first() -> void:
	_keep_first.call_deferred()


func _keep_first() -> void:
	var root := get_tree().root
	if get_parent() == root and get_index() != root.get_child_count() - 1:
		root.move_child(self, -1)


func _build_ui() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 2
	style.content_margin_bottom = 2

	_log = RichTextLabel.new()
	_log.name = "Log"
	_log.bbcode_enabled = false
	_log.scroll_following = true
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.focus_mode = Control.FOCUS_NONE
	_log.add_theme_stylebox_override("normal", style)
	_log.add_theme_font_override("normal_font", FONT)
	_log.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	_log.get_v_scroll_bar().mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log.hide()
	add_child(_log)

	# Label e não LineEdit: as teclas são consumidas em _input, antes de chegarem à GUI.
	_bar = Label.new()
	_bar.name = "Bar"
	_bar.clip_text = true
	_bar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("normal", style)
	_bar.add_theme_font_override("font", FONT)
	_bar.add_theme_font_size_override("font_size", FONT_SIZE)
	_bar.hide()
	add_child(_bar)

	_fps = Label.new()
	_fps.name = "Fps"
	_fps.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fps.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_fps.offset_left = -110.0
	_fps.offset_right = -MARGIN
	_fps.offset_top = MARGIN
	_fps.add_theme_font_override("font", FONT)
	_fps.add_theme_font_size_override("font_size", FONT_SIZE)
	_fps.hide()
	add_child(_fps)
