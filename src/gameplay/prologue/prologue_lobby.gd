extends RefCounted
## Saguão do prólogo (E3), sem editar a recepção: instancia a base `reception.tscn`, move só o nó
## `Room` para o mundo do prólogo (na identidade, como o exterior espera) e descarta o resto
## (movimento, seleção, câmera de debug). Nenhum recurso compartilhado da cena é alterado:
## só as instâncias (visibilidade, nós novos). A mesa é a do tutorial (prologue_desk.gd) e o clima
## é o do Dia 1 do jogo (horror_director.gd: _setup_environment, lido e chamado, sem edição).

const World = preload("res://src/gameplay/prologue/prologue_world.gd")
const Models = preload("res://src/gameplay/reception_25d/scripts/desk_models.gd")
const Desk = preload("res://src/gameplay/prologue/prologue_desk.gd")
const DIRECTOR_SCRIPT := "res://src/gameplay/reception_25d/scripts/horror_director.gd"
const BASE = preload("res://src/gameplay/reception_25d/scenes/reception.tscn")
## A mesma decoração dos Dias 1–5 (plafons, sofá, mesa, cadeiras, plantas e pôsteres).
const DECOR = preload("res://src/gameplay/reception_25d/scenes/reception_decor.tscn")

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
## Luzes que o diretor do jogo mantém sem sombra (horror_director.gd: _setup_lights). O CeilingLight
## e o RearLight já não existem com os plafons do Decor; o código aceita as duas formas.
const SHADOWLESS_LIGHTS: Array[String] = ["CeilingLight", "RearLight"]


## Altura do piso sob a protagonista em `x` (a escada), com a quina suavizada em 0,2 m.
static func floor_height(x: float) -> float:
	var height := World.GROUND_Y
	for i in STAIR_STEPS:
		var edge := LANDING_END_X + i * STAIR_TREAD
		height -= STAIR_RISER * smoothstep(edge - 0.1, edge + 0.1, x)
	return height


## Monta o saguão sob `parent` (que já deve estar na árvore). `exterior` é o nó do exterior (passa
## a filho do Room, como no jogo) e `owner` guarda os auxiliares da mesa.
## Devolve {room, chair, room_environment, desk}.
static func build(parent: Node3D, exterior: Node3D, owner: Node) -> Dictionary:
	var base: Node = BASE.instantiate()
	var room: Node3D = base.get_node("RoomViewport/Room")
	room.get_parent().remove_child(room)
	room.transform = Transform3D.IDENTITY
	base.free()  # leva junto movimento, seleção, UI e a câmera de debug da base

	room.get_node("ReceptionCamera").free()
	room.get_node("VisitorGround").visible = false  # visitante de teste da base
	# Como no jogo (reception_3d.tscn): o túnel de saída fica oculto.
	for part in ["ExitFloor", "ExitBackWall", "ExitLeftWall", "ExitRightWall"]:
		room.get_node("Entrances/EntranceRight/" + part).visible = false
	# Como no jogo (reception_3d.tscn): a decoração entra no Room; seus plafons tomam o lugar das
	# luzes nuas CeilingLight e RearLight, removidas pelo próprio Decor ao entrar na árvore.
	room.add_child(DECOR.instantiate())
	parent.add_child(room)
	exterior.reparent(room, false)  # no jogo, o exterior é filho do Room

	_open_left_wall(room, exterior)
	_build_entry(room)
	var desk := Desk.build(room, owner)
	var chair := _build_chair(room)
	var room_environment := _apply_game_look(room)
	return {
		"room": room, "chair": chair, "room_environment": room_environment, "desk": desk,
	}


## O clima do Dia 1 no jogo: o mesmo método do diretor (ambiente, névoa, brilho, tonemap e vidros
## das janelas), mais as luzes sem sombra. Devolve o Environment resultante e libera o nó da base.
static func _apply_game_look(room: Node3D) -> Environment:
	var script := load(DIRECTOR_SCRIPT) as GDScript
	var director: Node = script.new()
	director.room = room
	director.day = 1
	director.look = script.DAY_LOOK[0]
	director._setup_environment()
	director.free()
	var holder := room.get_node("WorldEnvironment") as WorldEnvironment
	var environment := holder.environment
	holder.free()  # o mundo do prólogo tem o seu ambiente
	for light_name in SHADOWLESS_LIGHTS:
		var light := room.get_node_or_null(light_name) as Light3D
		if light:
			light.shadow_enabled = false
	for light: Light3D in room.get_node("Decor").panel_lights():
		light.shadow_enabled = false
	return environment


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
