extends RefCounted
## Cenário da rua do prólogo: exterior urbano da recepção reaproveitado SEM edição, mais a
## fachada, criada aqui. Coordenadas no espaço do exterior (= Room da recepção, piso do saguão em y = 0).
## A rua corre ao longo de Z (Street em (-16,8, 0,52, -10), girada 90°); a calçada próxima ocupa X de
## -13,0 a -10,65. O térreo da fachada é a própria parede esquerda do saguão (plano x = -7,6);
## aqui ficam o piso, a porta, o toldo e os andares de cima.

const Cast = preload("res://src/gameplay/prologue/prologue_cast.gd")
const EXTERIOR = preload("res://src/gameplay/reception_25d/scenes/reception_exterior.tscn")
const WINDOW = preload("res://src/ui/menus/scenes/enterprise_office_window.tscn")
const TREE = preload("res://src/ui/menus/scenes/urban_tree.tscn")
const PAVING = preload("res://src/ui/menus/assets/urban_paving.tres")
const GRAIN = preload("res://src/ui/menus/assets/urban_surface_grain.tres")

## Mesma camada de luz do exterior (a DirectionalLight da rua usa a máscara 2).
const LIGHT_LAYER := 2

# --- alturas e rua (do exterior) ---
const STREET_Y := 0.52
const SIDEWALK_HALF_HEIGHT := 0.16
const GROUND_Y := STREET_Y + SIDEWALK_HALF_HEIGHT  # topo da calçada: 0,68 (o piso do saguão é 0)
const EYE_HEIGHT := 1.55  # olhos abaixo do topo da cabeça das figuras (1,73 m)
const STREET_ORIGIN_X := -16.8
const NEAR_SIDEWALK_LOCAL_Z := 4.97
const NEAR_SIDEWALK_HALF_WIDTH := 1.175
const WALK_LANE_LOCAL_Z := 4.25  # 0,55 m do meio-fio
const PEDESTRIAN_LANE_LOCAL_Z := 5.5  # os pedestres passam 1,25 m ao lado
const STREET_Z_MIN := -78.0  # fim leste do exterior (x local 68)
const STREET_Z_MAX := 13.0  # início (x local -23)
const PEDESTRIAN_POOL := 8  # 4 perfis genéricos, 2 de cada
const PEDESTRIAN_SEED := 7

# --- fachada ---
const FACADE_FRONT_X := -7.6  # face externa da parede esquerda do saguão (x -7,6 a -7,4)
const FACADE_THICKNESS := 0.3
const FACADE_HEIGHT := 7.8
const FACADE_TOP_Y := GROUND_Y + FACADE_HEIGHT
const LOBBY_WALL_TOP_Y := 3.6  # topo da parede do saguão; daí para cima é a fachada criada aqui
const FACADE_Z_MIN := -11.0
const FACADE_Z_MAX := 6.0
const DOOR_Z := 2.0  # fora das três janelas do saguão (z -2, -5,3 e -8,6, cada uma com ±1,35)
const DOOR_WIDTH := 2.0
const DOOR_HEIGHT := 2.5
const DOOR_SLIDE := 0.95  # cada folha corre quase a metade da largura
const AWNING_DEPTH := 1.2
const STREET_END_Z := 14.5  # parede que fecha a rua à frente de quem anda

const WINDOW_ROW_HEIGHTS: Array[float] = [4.3, 6.3]  # centros, acima do solo
const UPPER_WINDOW_Z: Array[float] = [-9.3, -6.2, -3.1, 0.0, 3.1]
## Metade da profundidade da janela do menu (0,24 m): o fundo encosta na face da fachada.
const WINDOW_HALF_DEPTH := 0.12

const SKY := Color(0.64, 0.70, 0.76)


static func walk_lane_x() -> float:
	return STREET_ORIGIN_X + WALK_LANE_LOCAL_Z


static func eye_y() -> float:
	return GROUND_Y + EYE_HEIGHT


static func near_sidewalk_x_range() -> Vector2:
	var center := STREET_ORIGIN_X + NEAR_SIDEWALK_LOCAL_Z
	return Vector2(center - NEAR_SIDEWALK_HALF_WIDTH, center + NEAR_SIDEWALK_HALF_WIDTH)


## Monta o mundo sob `parent`. Devolve {environment_node, environment, exterior, pedestrians,
## traffic, facade, door_panels}.
static func build(parent: Node3D) -> Dictionary:
	var environment_node := WorldEnvironment.new()
	environment_node.name = "WorldEnvironment"
	var environment := _environment()
	environment_node.environment = environment
	parent.add_child(environment_node)

	var exterior: Node3D = EXTERIOR.instantiate()
	exterior.name = "StreetExterior"
	var pedestrians: Node3D = exterior.get_node("Street/Pedestrians")
	# Configurados antes de entrar na árvore: o controlador monta o pool no _ready.
	pedestrians.looks.assign(Cast.looks())
	pedestrians.near_sidewalk_z = PEDESTRIAN_LANE_LOCAL_Z
	pedestrians.max_pedestrians = PEDESTRIAN_POOL
	pedestrians.random_seed = PEDESTRIAN_SEED
	parent.add_child(exterior)

	var facade := Node3D.new()
	facade.name = "Facade"
	parent.add_child(facade)
	var panels := _build_facade(facade)
	return {
		"environment_node": environment_node,
		"environment": environment,
		"exterior": exterior,
		"pedestrians": pedestrians,
		"traffic": exterior.get_node("Street/Traffic"),
		"facade": facade,
		"door_panels": panels,
	}


static func _environment() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.88, 0.93)
	environment.ambient_light_energy = 0.8
	environment.fog_enabled = true
	environment.fog_light_color = SKY
	environment.fog_density = 0.008
	return environment


## Devolve as duas folhas da porta: [esquerda (z menor), direita].
static func _build_facade(root: Node3D) -> Array[Node3D]:
	var wall := _material(Color(0.68, 0.66, 0.60), true)
	var trim := _material(Color(0.31, 0.34, 0.35), false)
	var frame := _material(Color(0.235, 0.257, 0.248), false)
	var glass := _material(Color(0.092, 0.143, 0.165), false)
	glass.metallic = 0.1
	glass.roughness = 0.24
	var span := FACADE_Z_MAX - FACADE_Z_MIN
	var center_z := (FACADE_Z_MIN + FACADE_Z_MAX) * 0.5
	var slab_x := FACADE_FRONT_X + FACADE_THICKNESS * 0.5

	# Andares de cima, sobre a parede do saguão.
	var upper := FACADE_TOP_Y - LOBBY_WALL_TOP_Y
	_box(root, "UpperWall", Vector3(FACADE_THICKNESS, upper, span),
		Vector3(slab_x, LOBBY_WALL_TOP_Y + upper * 0.5, center_z), wall)
	_box(root, "Plinth", Vector3(0.12, 0.4, span),
		Vector3(FACADE_FRONT_X - 0.06, GROUND_Y + 0.2, center_z), trim)
	_box(root, "Cornice", Vector3(0.5, 0.25, span + 0.2),
		Vector3(FACADE_FRONT_X + 0.05, FACADE_TOP_Y + 0.12, center_z), trim)
	# Vizinhos que fecham a rua à frente, para quem anda no sentido +Z.
	var east_span := STREET_END_Z - FACADE_Z_MAX
	_box(root, "NeighborEast", Vector3(FACADE_THICKNESS, FACADE_HEIGHT, east_span),
		Vector3(slab_x, GROUND_Y + FACADE_HEIGHT * 0.5, FACADE_Z_MAX + east_span * 0.5), wall)
	_box(root, "NeighborWest", Vector3(3.0, FACADE_HEIGHT, STREET_END_Z + 6.0),
		Vector3(-24.45, GROUND_Y + FACADE_HEIGHT * 0.5, (STREET_END_Z - 6.0) * 0.5), wall)
	_box(root, "StreetEnd", Vector3(22.0, FACADE_HEIGHT + 1.2, 0.6),
		Vector3(-18.5, GROUND_Y + (FACADE_HEIGHT + 1.2) * 0.5, STREET_END_Z + 0.3), wall)

	# Piso entre a calçada (termina em x = -10,65) e a fachada.
	var strip_z_min := FACADE_Z_MIN - 1.0
	var strip_width := -10.5 - FACADE_FRONT_X
	_box(root, "Paving", Vector3(strip_width, SIDEWALK_HALF_HEIGHT * 2.0,
		STREET_END_Z - strip_z_min),
		Vector3(-10.5 - strip_width * 0.5, STREET_Y, (strip_z_min + STREET_END_Z) * 0.5), PAVING)

	var panels := _build_door(root, frame, glass, trim)
	for row in WINDOW_ROW_HEIGHTS:
		for z in UPPER_WINDOW_Z:
			_window(root, z, row)
	for z in [FACADE_Z_MIN + 1.0, FACADE_Z_MAX - 1.0]:
		var tree: Node3D = TREE.instantiate()
		tree.position = Vector3(-9.2, GROUND_Y, z)
		tree.scale = Vector3.ONE * 0.82
		root.add_child(tree)
		_assign_layer(tree)
	return panels


static func _build_door(
	root: Node3D, frame: Material, glass: Material, trim: Material
) -> Array[Node3D]:
	var door_x := FACADE_FRONT_X - 0.04
	var half := DOOR_WIDTH * 0.5
	var panels: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "DoorLeafLeft" if side < 0.0 else "DoorLeafRight"
		leaf.position = Vector3(door_x, GROUND_Y + DOOR_HEIGHT * 0.5, DOOR_Z + side * half * 0.5)
		root.add_child(leaf)
		_box(leaf, "Glass", Vector3(0.04, DOOR_HEIGHT, half - 0.02), Vector3.ZERO, glass)
		_box(leaf, "Handle", Vector3(0.05, 0.5, 0.04), Vector3(-0.03, -0.1, -side * 0.12), frame)
		panels.append(leaf)
	var posts_x := door_x - 0.03
	for side in [-1.0, 1.0]:
		_box(root, "DoorPost", Vector3(0.10, DOOR_HEIGHT + 0.1, 0.10),
			Vector3(posts_x, GROUND_Y + DOOR_HEIGHT * 0.5, DOOR_Z + side * (half + 0.05)), frame)
	_box(root, "DoorLintel", Vector3(0.10, 0.10, DOOR_WIDTH + 0.2),
		Vector3(posts_x, GROUND_Y + DOOR_HEIGHT + 0.1, DOOR_Z), frame)
	_box(root, "Awning", Vector3(AWNING_DEPTH, 0.12, DOOR_WIDTH + 1.4),
		Vector3(FACADE_FRONT_X - AWNING_DEPTH * 0.5, GROUND_Y + 3.0, DOOR_Z), trim)
	return panels


## As janelas do menu olham para +Z local; giradas -90° em Y passam a olhar para -X (a rua).
static func _window(root: Node3D, z: float, height: float) -> void:
	var window: Node3D = WINDOW.instantiate()
	window.position = Vector3(FACADE_FRONT_X - WINDOW_HALF_DEPTH, GROUND_Y + height, z)
	window.rotation.y = deg_to_rad(-90.0)
	root.add_child(window)
	_assign_layer(window)


static func _material(color: Color, grain: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	if grain:
		material.albedo_texture = GRAIN
		material.uv1_triplanar = true
		material.uv1_world_triplanar = true
		material.uv1_scale = Vector3.ONE * 0.37
	return material


static func _box(
	parent: Node3D, box_name: String, size: Vector3, at: Vector3, material: Material
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	node.mesh = mesh
	node.position = at
	node.layers = LIGHT_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _assign_layer(root: Node) -> void:
	for part: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		part.layers = LIGHT_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
