extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_balloon_test.gd
## D5-AJUSTES item 1: o balão do Dia 5 segue quem fala (ponta na cabeça projetada), fica dentro
## da tela, não cobre o falante, tem o tamanho do texto e devolve o balão global como estava.

const SPEECH := "res://src/gameplay/day5/scripts/day5_speech.gd"
const ROOM := "res://src/gameplay/day5/scenes/day5_room.tscn"
const TEXTURE := "res://src/npcs/assets/geraldo/police/front/idle.png"
const SHORT := "Pare!"
const LONG := (
	"Você não deveria ter vindo aqui, novata. Eles são loucos! Vão matar todos nós! "
	+ "Corra para o elevador enquanto ainda dá tempo."
)

var failures: int = 0
var checks: int = 0
var _speech: Node
var _camera: Camera3D
var _actor: Node3D
var _sprite: Sprite3D


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count := 2) -> void:
	for frame in count:
		await process_frame


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	_camera = Camera3D.new()
	world.add_child(_camera)
	_camera.make_current()
	_actor = Node3D.new()
	world.add_child(_actor)
	_sprite = Sprite3D.new()
	_sprite.name = "Sprite"
	_sprite.texture = load(TEXTURE)
	_sprite.pixel_size = 0.0084
	_sprite.position.y = 0.9
	_actor.add_child(_sprite)
	_speech = load(SPEECH).new()
	world.add_child(_speech)
	var board: TextureRect = root.get_node("Dialogue/Board")
	var original := {"texture": board.texture, "position": board.position, "size": board.size}
	await _frames()

	var screen := root.get_visible_rect()
	for spot: Vector3 in [
		Vector3(0.0, 0.0, -4.0),
		Vector3(-2.2, 0.0, -4.0),
		Vector3(2.2, 0.0, -4.0),
		Vector3(0.0, 0.4, -2.2),
	]:
		_actor.position = spot
		_speech.say("Geraldo", LONG, _actor)
		await _frames()
		var head := _head()
		var body: Rect2 = _speech.body_rect
		var label := "ator em %s" % spot
		_check(screen.grow(0.5).encloses(body), label + ": balão dentro da tela")
		_check(not body.intersects(_actor_rect().grow(-1.0)), label + ": balão não cobre o falante")
		# Cabeça fora da tela (ator perto da câmera): a ponta para na borda, na direção dela.
		var aim := head.clamp(screen.position + Vector2.ONE * 6.0, screen.end - Vector2.ONE * 6.0)
		_check(
			_speech.tail_tip != Vector2.INF and _speech.tail_tip.distance_to(aim) < 1.0,
			label + ": ponta aponta para a cabeça"
		)
		_check(board.position == body.position, label + ": o balão oficial acompanha")
		_speech.clear()

	_actor.position = Vector3(0.0, 0.0, -4.0)
	_speech.say("Geraldo", SHORT, _actor)
	await _frames()
	var short: Rect2 = _speech.body_rect
	_speech.say("Geraldo", LONG, _actor)
	await _frames()
	var long: Rect2 = _speech.body_rect
	_check(short.size.x < original["size"].x * 0.75, "fala curta: balão estreito")
	_check(short.size.y < long.size.y, "fala longa: balão mais alto")
	var text_label: Label = board.get_node("TextLabel")
	_speech.next()  # completa a digitação: o Label só quebra os caracteres já visíveis
	await _frames()
	_check(_speech.body_rect == long, "o balão não muda de tamanho ao completar o texto")
	_check(text_label.get_line_count() >= 2, "fala longa quebra em linhas")
	var line_height: float = text_label.get_theme_font("font").get_height(
		text_label.get_theme_font_size("font_size")
	)
	_check(
		text_label.size.y >= text_label.get_line_count() * line_height - 2.0 * 2,
		"todas as linhas cabem no balão"
	)
	_check(
		text_label.get_line_count() <= _speech.MAX_LINES,
		"fala longa cabe em %d linhas por página" % _speech.MAX_LINES
	)
	_check(board.get_node("NameLabel").text == tr("Geraldo"), "nome do falante no balão")
	_check(board.texture == null and board.has_node("Day5BalloonShape"), "corpo desenhado")

	_actor.position = Vector3(0.0, 0.0, 4.0)
	await _frames()
	_check(_speech.tail_tip == Vector2.INF, "falante atrás da câmera: sem ponta")
	_check(
		absf(_speech.body_rect.get_center().x - screen.get_center().x) < 1.0,
		"falante atrás da câmera: balão no alto, centralizado"
	)
	_speech.say("Geraldo", SHORT)
	await _frames()
	_check(_speech.tail_tip == Vector2.INF, "sem ator: sem ponta")

	_speech.clear()
	_check(
		(
			board.texture == original["texture"]
			and board.position == original["position"]
			and board.size == original["size"]
			and not board.has_node("Day5BalloonShape")
		),
		"fechar devolve o balão global como estava"
	)

	var room: Node3D = load(ROOM).instantiate()
	world.add_child(room)
	_check(
		(
			room.actor_for("MARTA") == room.marta
			and room.actor_for("TIÃO") == room.tiao
			and room.actor_for("BORIS") == room.boris
			and room.actor_for("GODOFREDO") == room.godofredo
		),
		"cada fala da sala segue o seu ator"
	)
	print("DAY5_BALLOON_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _head() -> Vector2:
	var box: AABB = _sprite.global_transform * _sprite.get_aabb()
	var top := box.get_center()
	top.y = box.end.y
	return _camera.unproject_position(top)


func _actor_rect() -> Rect2:
	var box: AABB = _sprite.global_transform * _sprite.get_aabb()
	var rect := Rect2(_camera.unproject_position(box.position), Vector2.ZERO)
	for corner in 8:
		rect = rect.expand(_camera.unproject_position(box.get_endpoint(corner)))
	return rect
