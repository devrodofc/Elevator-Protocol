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

var ground: Node3D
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


## Tempo para digitar `text`, em segundos.
static func typing_seconds(text: String) -> float:
	return text.length() / TYPING_CPS


## Mostra a fala no balão por `seconds` (digitação incluída). Fala longa vira várias páginas, e
## cada uma recebe tempo proporcional ao seu tamanho (como o jogador faria com o Espaço).
func speak(text: String, seconds: float, camera: Camera3D, tree: SceneTree) -> void:
	speaking = true
	paper.present({"nome": "Marta"}, ground, sprite, camera)
	var dialogue: CanvasLayer = paper.dialogue
	dialogue.display_dialogue("Marta", text, true)
	var pages: PackedStringArray = dialogue._pages
	var total := float(maxi(text.length(), 1))
	for i in pages.size():
		var share := seconds * float(maxi(pages[i].length(), 1)) / total
		await tree.create_timer(share).timeout
		if not speaking:
			return
		if i < pages.size() - 1:
			dialogue.browse(1)
	paper.clear()
	speaking = false


func cancel() -> void:
	speaking = false
	if is_instance_valid(paper):
		paper.clear()
