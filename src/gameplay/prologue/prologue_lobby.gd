extends RefCounted
## Saguão do prólogo (E3), sem editar a recepção: instancia a base `reception.tscn`, move só o nó
## `Room` para o mundo do prólogo (na identidade, como o exterior espera) e descarta o resto
## (movimento, seleção, câmera de debug). Nenhum recurso compartilhado da cena é alterado:
## só as instâncias (visibilidade, nós novos). Reaproveita o acabamento da mesa do jogo
## (`desk_dressing.gd`: balcão, superfície de trabalho, abajur e monitor) e `desk_models.gd: box`.

const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const Models = preload("res://src/gameplay/reception_25d/scripts/desk_models.gd")
const Dressing = preload("res://src/gameplay/reception_25d/scripts/desk_dressing.gd")
const BASE = preload("res://src/gameplay/reception_25d/scenes/reception.tscn")

# --- escada: da calçada (0,68 m) ao piso do saguão (0), em 4 degraus ---
const STAIR_STEPS := 4
const STAIR_RISER := World.GROUND_Y / STAIR_STEPS  # 0,17 m
const STAIR_TREAD := 0.28
const LANDING_MIN_X := World.FACADE_FRONT_X  # soleira sob a porta
const LANDING_END_X := -7.3  # primeiro degrau (lance de descida) começa aqui
const STAIR_FOOT_X := LANDING_END_X + (STAIR_STEPS - 1) * STAIR_TREAD  # -6,46: pé da escada
const STAIR_WIDTH := World.DOOR_WIDTH + 0.2

# --- mesa e cadeira (coordenadas da sala; mesa conforme o jogo) ---
const CHAIR_X := 0.0
const CHAIR_TUCKED_Z := 2.45
const CHAIR_PULLED_Z := 2.95
const DOCUMENT_Y := Dressing.DESK_TOP  # superfície de trabalho do jogo


## Altura do piso sob a protagonista em `x` (a escada), com a quina suavizada em 0,2 m.
static func floor_height(x: float) -> float:
	var height := World.GROUND_Y
	for i in STAIR_STEPS:
		var edge := LANDING_END_X + i * STAIR_TREAD
		height -= STAIR_RISER * smoothstep(edge - 0.1, edge + 0.1, x)
	return height


## Monta o saguão sob `parent` (que já deve estar na árvore). `exterior` é o nó do exterior.
## Devolve {room, chair, room_environment}.
static func build(parent: Node3D, exterior: Node3D) -> Dictionary:
	var base: Node = BASE.instantiate()
	var room: Node3D = base.get_node("RoomViewport/Room")
	room.get_parent().remove_child(room)
	room.transform = Transform3D.IDENTITY
	base.free()  # leva junto movimento, seleção, UI e a câmera de debug da base

	var room_environment: Environment = (room.get_node("WorldEnvironment") as WorldEnvironment).environment
	room.get_node("WorldEnvironment").free()  # o mundo do prólogo tem o seu
	room.get_node("ReceptionCamera").free()
	room.get_node("VisitorGround").visible = false  # visitante de teste da base
	# Como no jogo (reception_3d.tscn): o túnel de saída fica oculto.
	for part in ["ExitFloor", "ExitBackWall", "ExitLeftWall", "ExitRightWall"]:
		room.get_node("Entrances/EntranceRight/" + part).visible = false
	parent.add_child(room)

	_open_left_wall(room, exterior)
	_build_entry(room)
	_dress_desk(room)
	var chair := _build_chair(room)
	_build_documents(room)
	return {"room": room, "chair": chair, "room_environment": room_environment}


## Recorta a parede esquerda como o exterior faz para as janelas (mesmo método), e acrescenta o vão
## da porta: o saguão fica como no jogo e ganha só a entrada.
static func _open_left_wall(room: Node3D, exterior: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "OpeningsTemp"
	room.add_child(holder)
	for window in room.get_node("WaitingArea/Windows").get_children():
		_add_opening(holder, window.get_node("Pane") as MeshInstance3D)
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(0.4, World.GROUND_Y + World.DOOR_HEIGHT, World.DOOR_WIDTH)
	var door := MeshInstance3D.new()
	door.name = "Pane"  # o recorte procura um nó "Pane" em cada abertura
	door.mesh = door_mesh
	var door_holder := Node3D.new()
	door_holder.add_child(door)
	holder.add_child(door_holder)
	door.global_position = Vector3(-7.5, door_mesh.size.y * 0.5, World.DOOR_Z)
	exterior._open_window_wall(room.get_node("Structure/LeftWall"), holder)
	holder.free()


static func _add_opening(holder: Node3D, source: MeshInstance3D) -> void:
	var fake := Node3D.new()
	var pane := MeshInstance3D.new()
	pane.name = "Pane"
	pane.mesh = source.mesh
	fake.add_child(pane)
	holder.add_child(fake)
	pane.global_transform = source.global_transform


## Soleira sob a porta e escada de 4 degraus (3 lances de piso + o piso), em blocos sólidos.
static func _build_entry(room: Node3D) -> void:
	var entry := Node3D.new()
	entry.name = "EntryStairs"
	room.add_child(entry)
	var tone := Color(0.20, 0.22, 0.24)
	var landing := LANDING_END_X - LANDING_MIN_X
	Models.box(entry, Vector3(landing, World.GROUND_Y, STAIR_WIDTH),
		Vector3(LANDING_MIN_X + landing * 0.5, World.GROUND_Y * 0.5, World.DOOR_Z), tone)
	for k in range(1, STAIR_STEPS):
		var top := World.GROUND_Y - STAIR_RISER * k
		var x0 := LANDING_END_X + (k - 1) * STAIR_TREAD
		Models.box(entry, Vector3(STAIR_TREAD, top, STAIR_WIDTH),
			Vector3(x0 + STAIR_TREAD * 0.5, top * 0.5, World.DOOR_Z), tone.lightened(0.05 * k))


## Balcão, superfície de trabalho, abajur e monitor: o mesmo acabamento que o jogo aplica.
static func _dress_desk(room: Node3D) -> void:
	var dressing := Dressing.new()
	dressing._dress_counter(room)
	dressing._build_lamp(room)
	dressing._build_monitor(room)
	dressing.set_monitor("08:00")
	dressing.free()


## Cadeira de balcão por primitivas, escondida sob a superfície de trabalho (puxada na hora de sentar).
static func _build_chair(room: Node3D) -> Node3D:
	var chair := Node3D.new()
	chair.name = "DeskChair"
	chair.position = Vector3(CHAIR_X, 0.0, CHAIR_TUCKED_Z)
	room.add_child(chair)
	var tone := Color(0.16, 0.17, 0.19)
	Models.box(chair, Vector3(0.5, 0.06, 0.5), Vector3(0.0, 0.46, 0.0), tone)  # assento
	Models.box(chair, Vector3(0.5, 0.5, 0.05), Vector3(0.0, 0.76, 0.225), tone)  # encosto
	Models.box(chair, Vector3(0.06, 0.43, 0.06), Vector3(0.0, 0.215, 0.0), Color(0.3, 0.3, 0.32))
	Models.box(chair, Vector3(0.5, 0.04, 0.5), Vector3(0.0, 0.02, 0.0), Color(0.3, 0.3, 0.32))
	return chair


## Papéis sobre a superfície de trabalho, diante da cadeira (folhas A4: 0,21 × 0,297 m).
static func _build_documents(room: Node3D) -> void:
	var papers := Node3D.new()
	papers.name = "Documents"
	room.get_node("ReceptionDesk").add_child(papers)
	Models.box(papers, Vector3(0.23, 0.008, 0.31), Vector3(0.0, DOCUMENT_Y + 0.004, 1.85),
		Color(0.74, 0.62, 0.40)).rotation.y = deg_to_rad(4.0)  # pasta
	var sheets := [
		[Vector3(-0.06, 0.0095, 1.84), 7.0],
		[Vector3(0.07, 0.0125, 1.87), -5.0],
		[Vector3(0.0, 0.0155, 1.83), 2.0],
	]
	for sheet: Array in sheets:
		var node := Models.box(papers, Vector3(0.21, 0.003, 0.297),
			Vector3(sheet[0].x, DOCUMENT_Y + sheet[0].y, sheet[0].z), Color(0.93, 0.92, 0.88))
		node.rotation.y = deg_to_rad(sheet[1])
	Models.box(papers, Vector3(0.14, 0.008, 0.008),
		Vector3(0.20, DOCUMENT_Y + 0.004, 1.9), Color(0.1, 0.12, 0.35)).rotation.y = deg_to_rad(30.0)
