extends Node
## Prólogo em primeira pessoa (roteiro v4.1, P-01 a P-04): linha do tempo automática.
## E2: rua, calçada com pedestres e carros, fachada, caminhada com balanço e celular (P-01).
## E3: porta, escada, saguão vazio, caminhada até o balcão e sentar na pose de jogo do tutorial.
## A Marta (E4) vem depois.
## Quem integra (menu/tutorial) conecta `prologue_finished`; este script não troca cena.

## Emitido uma vez, ao terminar ou ao pular ("Pular cena" no menu de pausa). Com a tela já
## preta, salvo `cut_on_finish`.
signal prologue_finished

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
const Subtitles = preload("res://src/gameplay/prologue/prologue_subtitles.gd")
const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const Walk = preload("res://src/gameplay/prologue/prologue_walk.gd")
const Phone = preload("res://src/gameplay/prologue/prologue_phone.gd")
const Lobby = preload("res://src/gameplay/prologue/prologue_lobby.gd")
const AudioHooks = preload("res://src/gameplay/prologue/prologue_audio.gd")
const MartaScript = preload("res://src/gameplay/prologue/prologue_marta.gd")
const Look = preload("res://src/gameplay/prologue/prologue_look.gd")
const POST_SHADER = preload("res://src/gameplay/reception_25d/shaders/room_post.gdshader")
## Pós-processamento do Dia 1 (horror_director.gd: DAY_LOOK[0]).
const POST_VIGNETTE := 0.32
const POST_GRAIN := 0.025

## Pose de jogo do tutorial (reception_3d.gd: CAMERA_POSITION e CAMERA_PITCH_DEG;
## fov da base reception.tscn). Usada na E4; conferida por prologue_test.gd.
const FINAL_CAMERA_POSITION := Walk.FINAL_POSITION
const FINAL_CAMERA_PITCH_DEG := Walk.FINAL_PITCH_DEG
const FINAL_CAMERA_FOV := 70.0

const FADE_OUT := 0.6
const PHONE_SECONDS := 0.35
const PHONE_READING_PITCH_DEG := -10.0
## O jogo renderiza em 640×360 × fator inteiro (até 4) e reduz na tela (reception_3d.gd).
const BASE_SIZE := Vector2(640.0, 360.0)

## Multiplicador de tempo (testes usam valores altos). 1 = ritmo normal.
@export_range(0.1, 100.0, 0.1) var time_scale: float = 1.0
@export var auto_start: bool = true

## Encerra sem escurecer, com o último quadro na tela, para quem integra cortar direto.
var cut_on_finish: bool = false

var camera: Camera3D
var rig: Node3D
var phone: Node3D
var walk: Walk
var world: Dictionary
var lobby: Dictionary
var marta: MartaScript
var audio: AudioHooks
var look: Look
var finished: bool = false
var walk_time: float = 0.0

var _viewport: SubViewport
var _view: Sprite2D
var _black: ColorRect
var _subtitles: Subtitles
var _skipping: bool = false
var _walking: bool = false
var _generation: int = 0
var _phone_tween: Tween
var _room_environment_active: bool = false
var _city_applied: bool = false
## Falas que a linha do tempo já soltou. `_line` é a que está na tela; igual a `_lines.size()`,
## não há balão aberto. As anteriores a `_seen` já foram mostradas.
var _lines: Array[Dictionary] = []
var _line: int = 0
var _seen: int = 0
var _closing: bool = false
## Quantas falas a linha do tempo já soltou (`_say`) e quantas ações ela já começou. `_lines`
## pode estar à frente de `_said`: o clique puxa a fala seguinte (ver `_pull_next_line`).
var _said: int = 0
var _actions_started: int = 0
## Falas do roteiro na ordem, com o número de ações que as precedem.
var _plan: Array[Dictionary] = []
## Segundos (no tempo da cena) até a legenda de pensamento na tela sair sozinha; < 0: nenhuma.
var _thought_left: float = -1.0


func _ready() -> void:
	var pause := get_node_or_null(^"Pause")
	if pause:
		pause.set_skip_enabled(true)
		pause.skip_requested.connect(skip)
	_build_view()
	var room := Node3D.new()
	room.name = "Street"
	_viewport.add_child(room)
	world = World.build(room)
	lobby = Lobby.build(room, world["exterior"], self)
	marta = MartaScript.new()
	marta.build(lobby["room"])
	var post := ShaderMaterial.new()
	post.shader = POST_SHADER
	post.set_shader_parameter("vignette", POST_VIGNETTE)
	post.set_shader_parameter("grain", POST_GRAIN)
	_view.material = post
	look = Look.new(room, world["city"], world["exterior"], _view, post)
	rig = Node3D.new()
	rig.name = "WalkRig"
	room.add_child(rig)
	camera = Camera3D.new()
	camera.name = "PrologueCamera"
	camera.fov = FINAL_CAMERA_FOV
	camera.far = 400.0  # cobre a rua visível inteira; o fim da névoa é 240 m
	camera.current = true
	rig.add_child(camera)
	phone = Phone.new()
	phone.name = "Phone"
	camera.add_child(phone)

	var a := Lines.FADE_IN + Lines.scene_seconds(0)
	var away := Lines.FADE_IN + Lines.seconds_until_action(0, "phone_away")
	var beats: Array = Lines.SCENES[1]["beats"]
	walk = Walk.new(
		a, away, Lines.beat_seconds(beats[0]), Lines.beat_seconds(beats[2]),
		Lines.beat_seconds(beats[3])
	)
	walk.look_yaw_deg = Walk.LOOK_MARGIN_DEG + Walk.min_yaw_out(
		marta.bounds_points(Walk.FINAL_POSITION), FINAL_CAMERA_FOV, BASE_SIZE.x / BASE_SIZE.y
	)
	audio = AudioHooks.new(self, walk)
	_apply_walk(0.0)

	var layer := CanvasLayer.new()
	layer.name = "Overlay"
	layer.layer = 5
	add_child(layer)
	_subtitles = Subtitles.new()
	_subtitles.name = "Subtitles"
	layer.add_child(_subtitles)
	_black = ColorRect.new()
	_black.name = "Black"
	_black.color = Color.BLACK
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_black)
	layer.move_child(_black, 0)  # a legenda fica acima do preto
	marta.attach_balloon()
	if auto_start:
		play()


func _process(delta: float) -> void:
	var speed := 0.0
	if _walking:
		var before := walk.position_at(walk_time)
		_step_walk(delta * time_scale)
		var moved := walk.position_at(walk_time) - before
		if delta > 0.0 and time_scale > 0.0:
			speed = Vector2(moved.x, moved.z).length() / (delta * time_scale)
	# Sprint 45.5: passos só com a câmera andando de fato (nada ao pular a cena ou no fim).
	audio.steps(0.0 if _skipping or finished else speed)
	if marta:
		marta.update(delta, camera)
	_tick_thought(delta * time_scale)


## Avança a cena. A Marta só é ligada num quadro em que a câmera está no extremo esquerdo da
## virada: um salto de tempo grande é cortado nesse instante.
func _step_walk(seconds: float) -> void:
	var next := minf(walk_time + seconds, walk.end_time())
	var reveal := not _skipping and not marta.ground.visible and next >= walk.appear_time()
	if reveal:
		next = walk.appear_time()
	walk_time = next
	_apply_walk(walk_time)
	if reveal:
		marta.appear()
	if not _skipping:
		audio.update(walk_time)


## Esc fica com o menu de pausa (Pause, em prologue.tscn), que oferece "Pular cena".
func _unhandled_input(event: InputEvent) -> void:
	if finished or _skipping or _closing or _lines.is_empty():
		return
	if event.is_action_pressed("ui_right") or event.is_action_pressed("ui_accept"):
		_next_line()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left"):
		_previous_line()
		get_viewport().set_input_as_handled()
	elif _is_left_click(event) and _waits_for_player(_line):
		# Clique na fala da Marta: as setas do balão voltam/avançam a página; fora delas, avança.
		# Num pensamento que espera o jogador, o clique só avança.
		if _lines[_line]["kind"] == Lines.MARTA and marta.arrow_at(event.position, _view, camera) < 0:
			_previous_line()
		else:
			_next_line()
		get_viewport().set_input_as_handled()


static func _is_left_click(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT


func play() -> void:
	_generation += 1
	var generation := _generation
	finished = false
	_skipping = false
	_closing = false
	_lines.clear()
	_line = 0
	_seen = 0
	_said = 0
	_actions_started = 0
	_plan = _build_plan()
	_thought_left = -1.0
	walk_time = 0.0
	walk.t_marta = INF
	walk.t_look = INF
	audio.reset()
	marta.cancel()
	marta.ground.hide()
	_walking = true
	_black.color.a = 1.0
	_subtitles.clear()
	_apply_walk(0.0)
	await _wait(0.3)  # tela preta, em silêncio até existir ambiente de rua
	if not _alive(generation):
		return
	await _fade_black(0.0, Lines.FADE_IN)
	for scene in Lines.SCENES:
		for beat: Dictionary in scene["beats"]:
			if not _alive(generation):
				return
			if beat["kind"] == "action":
				_actions_started += 1
				await _perform(beat["text"])
			else:
				await _say(beat["text"], beat["kind"])
	# O fim espera o jogador dispensar a última fala.
	while _alive(generation) and _line < _lines.size():
		await get_tree().process_frame
	if not _alive(generation):
		return
	_closing = true
	if not cut_on_finish:
		await _fade_black(1.0, FADE_OUT)
	_finish(generation)


## "Pular cena" (menu de pausa): apaga a legenda, escurece suavemente (salvo `cut_on_finish`)
## e encerra com o mesmo sinal.
func skip() -> void:
	if finished or _skipping:
		return
	_skipping = true
	_generation += 1
	var generation := _generation
	_subtitles.clear()
	if cut_on_finish:
		marta.cancel()  # a fala em curso espera um timer da árvore, que sobrevive à troca de cena
	else:
		await _fade_black(1.0, FADE_OUT)
	_finish(generation)


## Posiciona o rig, o balanço e a inclinação da câmera para o instante `t` da caminhada.
func _apply_walk(t: float) -> void:
	rig.position = walk.position_at(t)
	rig.rotation.y = deg_to_rad(walk.yaw_deg_at(t))
	var bob := walk.bob_at(t)
	camera.position = Vector3(bob.x, bob.y, 0.0)
	var jolt := walk.jolt_deg_at(t)
	camera.rotation = Vector3(
		deg_to_rad(PHONE_READING_PITCH_DEG) * phone.raise_amount
		+ deg_to_rad(walk.pitch_deg_at(t) + walk.glance_pitch_deg_at(t) + jolt.x),
		deg_to_rad(walk.look_yaw_deg_at(t) + jolt.y),
		deg_to_rad(bob.z),
	)
	var leaves: Array = world["door_panels"]
	var open := walk.door_open_at(t) * World.DOOR_SLIDE
	var quarter := World.DOOR_WIDTH * 0.25
	leaves[0].position.z = World.DOOR_Z - quarter - open
	leaves[1].position.z = World.DOOR_Z + quarter + open
	lobby["chair"].position.z = lerpf(
		Lobby.CHAIR_TUCKED_Z, Lobby.CHAIR_PULLED_Z, walk.chair_pull_at(t)
	)
	_apply_environment(walk.interior_at(t))
	_show_city(t < walk.t_c)
	World.City.cull_behind(world["city"], camera.global_position.z)
	var clouds: ShaderMaterial = world["environment"].sky.sky_material
	clouds.set_shader_parameter(&"cloud_time", t)


## A cidade só existe do lado de fora. Do pé da escada em diante (janelas às costas da câmera),
## volta o exterior da recepção, o mesmo que o tutorial mostra pelas janelas.
func _show_city(outside: bool) -> void:
	var city: Node3D = world["city"]
	if city.visible == outside and _city_applied:
		return
	_city_applied = true
	city.visible = outside
	var exterior: Node3D = world["exterior"]
	var street := exterior.get_node("Street")
	for child in exterior.get_children():
		if child is Node3D and child != street:
			(child as Node3D).visible = not outside
	for child in street.get_children():
		var always: bool = child.name in [&"Traffic", &"Pedestrians", &"StreetLight"]
		if child is Node3D and not always:
			(child as Node3D).visible = not outside


## Do clima da rua para o do saguão (o mesmo ambiente do jogo, ao final).
func _apply_environment(amount: float) -> void:
	look.apply(amount)
	var street: Environment = world["environment"]
	var room_environment: Environment = lobby["room_environment"]
	var node: WorldEnvironment = world["environment_node"]
	if amount >= 1.0:
		if not _room_environment_active:
			node.environment = room_environment
			_room_environment_active = true
		return
	if _room_environment_active:
		node.environment = street
		_room_environment_active = false
	var clouds: ShaderMaterial = street.sky.sky_material
	var sky_color := World.SKY.lerp(room_environment.background_color, amount)
	clouds.set_shader_parameter(&"zenith_color", sky_color)
	clouds.set_shader_parameter(&"horizon_color", sky_color)
	clouds.set_shader_parameter(&"cloud_intensity", World.CLOUD_INTENSITY * (1.0 - amount))
	# O saguão usa luz ambiente do sky, sem sky: a luz ambiente efetiva dele é a cor de fundo.
	street.ambient_light_color = Look.AMBIENT_COLOR.lerp(
		room_environment.background_color, amount
	)
	street.ambient_light_energy = lerpf(Look.AMBIENT_ENERGY, 1.0, amount)
	_blend_fog(street, room_environment, amount)
	_blend_tonemap(street, room_environment, amount)


## A névoa por profundidade da rua some até a metade da entrada; daí em diante cresce a
## exponencial do saguão. O modo é atribuído antes da densidade: trocá-lo redefine a densidade.
func _blend_fog(street: Environment, room_environment: Environment, amount: float) -> void:
	if amount < 0.5:
		street.fog_mode = Environment.FOG_MODE_DEPTH
		street.fog_light_color = World.SKY
		street.fog_density = 1.0 - amount * 2.0
	else:
		street.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		street.fog_light_color = room_environment.fog_light_color
		street.fog_density = room_environment.fog_density * (amount * 2.0 - 1.0)


## O saguão usa tonemap filmic com contraste; a rua, linear. O modo não se interpola, então a
## curva do saguão entra aos poucos por uma LUT, e em amount = 1 a troca de ambiente não muda a cor.
func _blend_tonemap(street: Environment, room_environment: Environment, amount: float) -> void:
	street.adjustment_enabled = amount > 0.0
	if amount <= 0.0:
		street.adjustment_color_correction = null
		return
	if street.adjustment_color_correction == null:
		var texture := GradientTexture1D.new()
		texture.gradient = Gradient.new()
		street.adjustment_color_correction = texture
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	var white := _filmic(room_environment.tonemap_white)
	for i in 33:
		var value := i / 32.0
		var linear := Color(value, value, value).srgb_to_linear().r
		var mapped := _filmic(linear * room_environment.tonemap_exposure) / white
		var target := Color(mapped, mapped, mapped).linear_to_srgb().r
		target = clampf(lerpf(0.5, target, room_environment.adjustment_contrast), 0.0, 1.0)
		var out := lerpf(value, target, amount)
		offsets.append(value)
		colors.append(Color(out, out, out))
	var gradient := (street.adjustment_color_correction as GradientTexture1D).gradient
	gradient.offsets = offsets
	gradient.colors = colors


## Curva filmic do Godot (tonemap.glsl), sem a divisão pelo branco.
static func _filmic(x: float) -> float:
	const A := 0.88
	const B := 0.6
	const C := 0.1
	const D := 0.2
	const E := 0.01
	const F := 0.3
	return (x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F) - E / F


## Ações da cena: o celular sobe e desce; entrar e sentar duram o que a trajetória pede.
## `marta_appears`: a câmera olha para os lados (a Marta surge enquanto ela está fora do quadro),
## volta ao centro e dá um tranco curto. Sem passos nem som.
## `settle_camera`: a câmera já está na pose final; só marca o fim do tranco.
func _perform(action: String) -> void:
	var seconds := Lines.ACTION_SECONDS
	audio.fire(action, time_scale)
	match action:
		"phone_out":
			_move_phone(1.0)
		"phone_away":
			_move_phone(0.0)
		"enter_building":
			seconds = walk.enter_seconds
		"sit_down":
			seconds = walk.sit_seconds
		"marta_appears":
			walk.t_look = walk_time
			walk.t_marta = walk.t_look + 3.0 * Walk.LOOK_LEG_SECONDS
			var generation := _generation
			while _alive(generation) and walk_time < walk.t_marta:
				await get_tree().process_frame
			if not _alive(generation):
				return
			seconds = Walk.JOLT_SECONDS
		"settle_camera":
			seconds = maxf(walk.end_time() - walk_time, 0.0)  # termina o tranco
	if seconds > 0.0:
		await _wait(seconds)


func _move_phone(target: float) -> void:
	if _phone_tween and _phone_tween.is_valid():
		_phone_tween.kill()
	_phone_tween = create_tween()
	_phone_tween.tween_method(_set_phone, phone.raise_amount, target, PHONE_SECONDS / time_scale)


func _set_phone(amount: float) -> void:
	phone.raise_amount = amount
	_apply_walk(walk_time)


## Solta a fala no instante dela e segue a linha do tempo (caminhada e câmera não esperam a
## leitura). Se ainda há fala aberta, a nova espera na fila. A legenda de pensamento sai sozinha
## no tempo dela; o balão da Marta só o jogador troca.
func _say(text: String, speaker: String = "thought") -> void:
	_said += 1
	# Já solta pelo clique do jogador (_pull_next_line): só espera o tempo da linha do tempo.
	if _said > _lines.size():
		_lines.append({"kind": speaker, "text": text})
		if _line == _lines.size() - 1:
			_show_line()
	# Os balões e as reações depois da chegada da Marta já esperam pelo jogador.
	if not _waits_for_player(_said - 1):
		await _wait(Lines.beat_seconds({"kind": speaker, "text": text}))


func _next_line() -> void:
	if _line >= _lines.size():
		return
	if _lines[_line]["kind"] == Lines.MARTA and marta.next_page():
		return
	if _line + 1 >= _lines.size() and _waits_for_player(_line):
		_pull_next_line()
	_line += 1
	_show_line()


## O jogador dispensou uma fala que espera por ele e a linha do tempo ainda não soltou a seguinte:
## solta-a já, sem esperar o `beat_seconds`, desde que nenhuma ação (câmera, Marta, tranco...)
## anterior a ela ainda não tenha começado. Os instantes da linha do tempo não mudam.
func _pull_next_line() -> void:
	var index := _lines.size()
	if index >= _plan.size() or _plan[index]["actions_before"] > _actions_started:
		return
	_lines.append({"kind": _plan[index]["kind"], "text": _plan[index]["text"]})


static func _build_plan() -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	var actions := 0
	for scene in Lines.SCENES:
		for beat: Dictionary in scene["beats"]:
			if beat["kind"] == "action":
				actions += 1
			else:
				plan.append({"kind": beat["kind"], "text": beat["text"], "actions_before": actions})
	return plan


## Volta uma página ou uma fala, inclusive à última dispensada. Antes da primeira, nada acontece.
func _previous_line() -> void:
	if _line < _lines.size() and _lines[_line]["kind"] == Lines.MARTA and marta.previous_page():
		return
	if _line == 0:
		return
	_line -= 1
	_show_line(true)


## Põe na tela a fala `_line` (Marta: balão; pensamento: legenda), ou nada se não houver.
func _show_line(last_page: bool = false) -> void:
	var line: Dictionary = _lines[_line] if _line < _lines.size() else {}
	var kind: String = line.get("kind", "")
	if kind != Lines.MARTA:
		marta.cancel()
	if kind == Lines.THOUGHT:
		_subtitles.show_text(line["text"], Lines.TEXT_FADE * Lines.pace(kind) / time_scale)
	else:
		_subtitles.hide_text(Lines.TEXT_FADE / time_scale)
	if kind == Lines.MARTA:
		# Só o primeiro balão da Marta ensina a avançar ("[Espaço/clique] continuar").
		var first_marta := _lines.find_custom(
			func(entry: Dictionary) -> bool: return entry["kind"] == Lines.MARTA
		)
		marta.speak(line["text"], camera, _line < _seen, last_page, _line == first_marta)
	if not line.is_empty():
		_seen = maxi(_seen, _line + 1)
	_thought_left = (
		Lines.beat_seconds(line) if kind == Lines.THOUGHT and not _waits_for_player(_line) else -1.0
	)


## A fala `index` só sai com o jogador (clique/Espaço/→): o balão da Marta e, depois que ela já
## falou, também os pensamentos ("QUE SUSTO!", "De onde ela saiu?!").
func _waits_for_player(index: int) -> bool:
	if index < 0 or index >= _lines.size():
		return false
	var kind: String = _lines[index]["kind"]
	if kind == Lines.MARTA:
		return true
	return kind == Lines.THOUGHT and _lines.slice(0, index).any(
		func(entry: Dictionary) -> bool: return entry["kind"] == Lines.MARTA
	)


## Legenda de pensamento no ritmo de antes dos balões manuais: entra, fica e sai no tempo dela
## (Lines.beat_seconds, o mesmo da linha do tempo) e dá lugar à fala seguinte da fila.
## Espaço/→ adiantam; ← volta.
func _tick_thought(seconds: float) -> void:
	if _thought_left < 0.0 or finished or _skipping or _closing:
		return
	var fade := Lines.TEXT_FADE * Lines.pace(Lines.THOUGHT)
	var before := _thought_left
	_thought_left -= seconds
	if _thought_left <= 0.0:
		_thought_left = -1.0
		_next_line()
	elif before > fade and _thought_left <= fade:
		_subtitles.hide_text(_thought_left / time_scale)


func _fade_black(target: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_black, "color:a", target, duration / time_scale)
	await tween.finished


func _wait(seconds: float) -> void:
	# Sem process_always: o timer para com a árvore pausada (menu de pausa).
	await get_tree().create_timer(seconds / time_scale, false).timeout


func _alive(generation: int) -> bool:
	return generation == _generation and is_inside_tree()


func _finish(generation: int) -> void:
	if generation != _generation or finished:
		return
	finished = true
	_walking = false
	prologue_finished.emit()


## Mesma técnica da recepção: 3D em SubViewport 640×360 × fator inteiro, exibido por um Sprite2D.
func _build_view() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "StreetViewport"
	_viewport.own_world_3d = true
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	var layer := CanvasLayer.new()
	layer.name = "View"
	layer.layer = 0
	add_child(layer)
	_view = Sprite2D.new()
	_view.name = "StreetView"
	_view.centered = false
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_view.texture = _viewport.get_texture()
	layer.add_child(_view)
	_apply_resolution()
	get_tree().root.size_changed.connect(_apply_resolution)


func _apply_resolution() -> void:
	var window := Vector2(get_tree().root.size)
	var factor := clampf(minf(window.x / BASE_SIZE.x, window.y / BASE_SIZE.y), 1.0, 4.0)
	var size := Vector2i((BASE_SIZE * roundf(factor)).round())
	_viewport.size = size
	_view.scale = BASE_SIZE / Vector2(size)


func _exit_tree() -> void:
	for helper in lobby.get("desk", {}).get("helpers", []):
		if is_instance_valid(helper) and not helper.is_inside_tree():
			helper.free()
	var root := get_tree().root
	if root.size_changed.is_connected(_apply_resolution):
		root.size_changed.disconnect(_apply_resolution)
