extends RefCounted
## Marta no prólogo (P-03 e P-04): o mesmo ator do jogo (sprite PAPER e balão), parado no ponto de
## atendimento, de frente para a câmera. Aparece sem passos e sem som. Reaproveita o componente de
## balão da recepção (`paper_dialogue.gd`) sem editá-lo; carregado por load() porque usa o autoload
## Dialogue (ver desk_service.gd). A pose e a posição são as do tutorial (MartaActor.setup / SERVICE_POINT).

const PaperAnimation = preload("res://src/gameplay/reception_25d/scripts/paper_animation.gd")
const MARTA_PAPER := "res://src/npcs/assets/marta/paper_animation.tres"
const MARTA_SPRITE = preload("res://src/npcs/assets/marta/marta_1_frame.png")
const BALLOON_SCRIPT := "res://src/gameplay/reception_25d/scripts/paper_dialogue.gd"
const TYPING_CPS := 40.0  # autoload/dialogue/dialogue.gd: chars_per_second
const HINT := "[Espaço/clique] continuar"  # mesma chave da SkipHint (dialogue.gd)

var ground: Node3D
## Dica "[Espaço/clique] continuar" no balão; só o primeiro balão da Marta a mostra.
var hint: Label
var sprite: Sprite3D
var paper: Node3D
var speaking: bool = false
var _scale := Vector3.ONE


## `room`: o Room do saguão.
func build(room: Node3D) -> void:
	var service_point := room.get_node("VisitorPositions/ServicePoint") as Marker3D
	ground = Node3D.new()
	ground.name = "MartaGround"
	var visitor_ground := room.get_node("VisitorGround")
	for part in ["TestVisitor", "ContactShadow"]:
		ground.add_child(visitor_ground.get_node(part).duplicate())
	ground.position = service_point.position
	room.add_child(ground)
	sprite = ground.get_node("TestVisitor")
	# Ajustes que reception_3d.gd:_ready aplica ao sprite do visitante antes de a Marta o duplicar.
	sprite.shaded = true
	sprite.pixel_size = 0.0084
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.paper_animations.assign([load(MARTA_PAPER)])
	sprite.apply_visit_texture(MARTA_SPRITE)
	# Modo PAPER do jogo (VisitorOrientation): sem billboard, o plano gira para a câmera.
	_scale = sprite.global_basis.get_scale()
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	ground.hide()


func appear() -> void:
	ground.show()


## Vértices (globais) das caixas do sprite, já virado para `eye`, e da sombra de contato.
func bounds_points(eye: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	var facing := eye - ground.global_position
	sprite.global_basis = Basis(Vector3.UP, atan2(facing.x, facing.z)).scaled(_scale)
	for part: VisualInstance3D in ground.find_children("*", "VisualInstance3D", false, false):
		var box := part.get_aabb()
		if part == sprite:
			# O AABB do Sprite3D só é recalculado de forma adiada; o retângulo do item é imediato.
			var rect := sprite.get_item_rect()
			box = AABB(
				Vector3(rect.position.x, rect.position.y, 0.0) * sprite.pixel_size,
				Vector3(rect.size.x, rect.size.y, 0.0) * sprite.pixel_size
			)
		for i in 8:
			points.append(part.global_transform * box.get_endpoint(i))
	return points


## Vira o plano para a câmera e avança a animação PAPER, parada (VisitorOrientation._process).
func update(delta: float, camera: Camera3D) -> void:
	var facing := camera.global_position - ground.global_position
	var yaw := atan2(facing.x, facing.z)
	sprite.global_basis = Basis(Vector3.UP, yaw).scaled(_scale)
	if sprite.has_paper_animation():
		sprite.update_paper_animation(delta, sprite.facing_camera(camera), 0.0)


## Cria o balão (precisa de a cena estar na árvore). `fixed_to_actor` como no jogo.
func attach_balloon() -> void:
	var balloon_script := load(BALLOON_SCRIPT) as GDScript
	balloon_script.screen_space = false  # reception_3d.gd:_ready
	paper = balloon_script.new()
	paper.fixed_to_actor = true
	ground.add_child(paper)
	# Dica de avanço do primeiro balão: no lugar e no estilo da SkipHint do jogo (entre as setas,
	# abaixo do texto). Label própria: a SkipHint é reescrita pela caixa de fala a cada página.
	var board := paper.dialogue.get_node("Board") as Control
	hint = (board.get_node("SkipHint") as Label).duplicate() as Label
	hint.name = "PrologueHint"
	hint.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hint.text = tr(HINT)
	# A 9 px (×3) o texto padrão passa da faixa entre as setas ‹ ›; 8 px cabe sem cobri-las.
	hint.add_theme_font_size_override("font_size", 8 * 3)
	hint.hide()
	board.add_child(hint)


## Tempo para digitar `text`, em segundos.
static func typing_seconds(text: String) -> float:
	return text.length() / TYPING_CPS


## Mostra a fala no balão, até o jogador dispensá-la. Fala longa vira várias páginas. `seen`: fala
## já vista, sem digitação; `last_page`: abre na última página (ao voltar da fala seguinte);
## `show_hint`: mostra a dica de avanço no balão.
func speak(
	text: String, camera: Camera3D, seen: bool, last_page: bool, show_hint: bool = false
) -> void:
	speaking = true
	paper.present({"nome": "Marta"}, ground, sprite, camera)
	var dialogue: CanvasLayer = paper.dialogue
	dialogue.chars_per_second = 0.0 if seen else TYPING_CPS
	dialogue.display_dialogue("Marta", text, true)
	hint.visible = show_hint
	while last_page and dialogue.can_browse(1):
		dialogue.browse(1)


## Próxima página da fala (ou completa a digitação, como o Espaço no jogo). Falso: a fala acabou.
func next_page() -> bool:
	if not speaking:
		return false
	var dialogue: CanvasLayer = paper.dialogue
	if dialogue._is_typing():
		dialogue._advance_live_page(dialogue.can_browse(1))
	elif dialogue.can_browse(1):
		dialogue.browse(1)
	else:
		return false
	return true


## Página anterior da fala. Falso: já está na primeira.
func previous_page() -> bool:
	if not speaking or not paper.dialogue.can_browse(-1):
		return false
	paper.dialogue.browse(-1)
	return true


## Seta do balão sob o ponto de tela `point`: -1 (anterior), 1 (próxima) ou 0. Mesma conta de
## paper_dialogue.navigation_at, com a imagem do Prólogo (`view`) no lugar do RoomView do jogo.
func arrow_at(point: Vector2, view: Node2D, camera: Camera3D) -> int:
	if not speaking or not is_instance_valid(paper) or not paper.paper.is_visible_in_tree():
		return 0
	var local_point := view.get_global_transform_with_canvas().affine_inverse() * point
	var board: Sprite3D = paper.paper
	var plane := Plane(board.global_basis.z.normalized(), board.global_position)
	var hit: Variant = plane.intersects_ray(
		camera.project_ray_origin(local_point), camera.project_ray_normal(local_point)
	)
	if hit == null:
		return 0
	var local := board.to_local(hit)
	var texel := Vector2(local.x, -local.y) / board.pixel_size + Vector2(paper.viewport.size) * 0.5
	for direction in [-1, 1]:
		var arrow: Label = paper._previous_page if direction == -1 else paper._next_page
		if arrow.get_rect().has_point(texel) and paper.dialogue.can_browse(direction):
			return direction
	return 0


func cancel() -> void:
	speaking = false
	if is_instance_valid(hint):
		hint.hide()
	if is_instance_valid(paper):
		paper.clear()
