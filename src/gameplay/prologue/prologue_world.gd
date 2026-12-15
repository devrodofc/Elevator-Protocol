extends RefCounted
## Cenário da rua do prólogo: a cidade com os modelos da tela inicial (prologue_city.gd) do lado de
## fora e o exterior da recepção, SEM edição, para o que se vê pelas janelas do saguão. Coordenadas no espaço do exterior (= Room da recepção, piso do saguão em y = 0).
## A rua corre ao longo de Z (Street em (-16,8, 0,52, -10), girada 90°); a calçada próxima ocupa X de
## -13,0 a -10,65. O térreo da fachada é a própria parede esquerda do saguão (plano x = -7,6);
## aqui ficam o piso junto à parede e a porta. O prédio acima é o do menu.

const City = preload("res://src/gameplay/prologue/prologue_city.gd")
const Cast = preload("res://src/gameplay/prologue/prologue_cast.gd")
const EXTERIOR = preload("res://src/gameplay/reception_25d/scenes/reception_exterior.tscn")
const TREE = preload("res://src/ui/menus/scenes/urban_tree.tscn")
const PAVING = preload("res://src/ui/menus/assets/urban_paving.tres")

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
const PEDESTRIAN_POOL := 22  # perfis genéricos, numa rota de ~550 m
const TRAFFIC_POOL := 9
## Carros e pedestres entram e saem a esta distância de qualquer posição da câmera: 10 m além do
## fim da névoa (City.FOG_END), onde a transmitância é 0.
const SPAWN_DISTANCE := 250.0
const ROUTE_Z_MIN := City.CAMERA_Z_MIN - SPAWN_DISTANCE  # -297
const ROUTE_Z_MAX := City.CAMERA_Z_MAX + SPAWN_DISTANCE  # 254
const STREET_NODE_Z := -10.0  # o nó Street do exterior: z global = -10 - x local
const PEDESTRIAN_SEED := 7

# --- fachada ---
const FACADE_FRONT_X := -7.6  # face externa da parede esquerda do saguão (x -7,6 a -7,4)
const LOBBY_WALL_TOP_Y := 3.6  # topo da parede do saguão; daí para cima é a fachada criada aqui
const FACADE_Z_MIN := -11.0
const FACADE_Z_MAX := 6.0
const DOOR_Z := 2.0  # fora das três janelas do saguão (z -2, -5,3 e -8,6, cada uma com ±1,35)
const DOOR_WIDTH := 2.0
const DOOR_HEIGHT := 2.5
const DOOR_SLIDE := 0.95  # cada folha corre quase a metade da largura
const PAVING_Z_MAX := 14.5

const SKY := Color(0.64, 0.70, 0.76)
## Nuvens da tela inicial: o shader do menu, num material próprio do prólogo. Horizonte e zênite
## ficam no cinza do prólogo; o horizonte é a cor da névoa.
const CLOUDS = preload("res://src/ui/menus/assets/menu_urban_clouds.gdshader")
const CLOUD_COLOR := Color(0.32, 0.36, 0.42)
const CLOUD_INTENSITY := 0.45


static func walk_lane_x() -> float:
	return STREET_ORIGIN_X + WALK_LANE_LOCAL_Z


static func eye_y() -> float:
	return GROUND_Y + EYE_HEIGHT


## Pontas da rota em X local do nó Street, para os controladores do menu.
static func route_local_x() -> Vector2:
	return Vector2(STREET_NODE_Z - ROUTE_Z_MAX, STREET_NODE_Z - ROUTE_Z_MIN)


static func near_sidewalk_x_range() -> Vector2:
	var center := STREET_ORIGIN_X + NEAR_SIDEWALK_LOCAL_Z
	return Vector2(center - NEAR_SIDEWALK_HALF_WIDTH, center + NEAR_SIDEWALK_HALF_WIDTH)


## Monta o mundo sob `parent`. Devolve {environment_node, environment, exterior, pedestrians,
## traffic, facade, city, door_panels}.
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
	var route := route_local_x()
	pedestrians.fixed_route = route
	var traffic: Node3D = exterior.get_node("Street/Traffic")
	traffic.west_end_x = route.x
	traffic.east_end_x = route.y
	traffic.max_vehicles = TRAFFIC_POOL
	parent.add_child(exterior)
	var city := City.build(parent, SKY)

	var facade := Node3D.new()
	facade.name = "Facade"
	parent.add_child(facade)
	var panels := _build_facade(facade)
	return {
		"environment_node": environment_node,
		"environment": environment,
		"exterior": exterior,
		"pedestrians": pedestrians,
		"traffic": traffic,
		"city": city,
		"facade": facade,
		"door_panels": panels,
	}


static func _environment() -> Environment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = _sky()
	# O céu é só fundo: sem radiância dele na luz ambiente nem nos reflexos (custo por pixel).
	environment.ambient_light_sky_contribution = 0.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.85, 0.88, 0.93)
	environment.ambient_light_energy = 0.8
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = SKY
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0  # o shader já fecha o horizonte na cor da névoa
	environment.fog_depth_curve = City.FOG_CURVE
	environment.fog_depth_begin = City.FOG_BEGIN
	environment.fog_depth_end = City.FOG_END
	return environment


static func _sky() -> Sky:
	# Mesmo ruído da tela inicial (menu_urban_blockout.tscn).
	var noise := FastNoiseLite.new()
	noise.seed = 19
	noise.frequency = 0.022
	noise.fractal_octaves = 3
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	var material := ShaderMaterial.new()
	material.shader = CLOUDS
	material.set_shader_parameter(&"cloud_noise", texture)
	material.set_shader_parameter(&"zenith_color", SKY)
	material.set_shader_parameter(&"horizon_color", SKY)
	material.set_shader_parameter(&"cloud_color", CLOUD_COLOR)
	material.set_shader_parameter(&"cloud_intensity", CLOUD_INTENSITY)
	var sky := Sky.new()
	sky.sky_material = material
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	return sky


## Fica em cena também na vista pelas janelas: piso junto à parede, rodapé, porta e duas árvores.
## Devolve as duas folhas da porta: [esquerda (z menor), direita].
static func _build_facade(root: Node3D) -> Array[Node3D]:
	var trim := _material(Color(0.31, 0.34, 0.35))
	var frame := _material(Color(0.235, 0.257, 0.248))
	var glass := _material(Color(0.092, 0.143, 0.165))
	glass.metallic = 0.1
	glass.roughness = 0.24
	var span := FACADE_Z_MAX - FACADE_Z_MIN
	var center_z := (FACADE_Z_MIN + FACADE_Z_MAX) * 0.5
	_box(root, "Plinth", Vector3(0.12, 0.4, span),
		Vector3(FACADE_FRONT_X - 0.06, GROUND_Y + 0.2, center_z), trim)

	# Piso entre a calçada (termina em x = -10,65) e a fachada.
	var strip_z_min := FACADE_Z_MIN - 1.0
	var strip_width := -10.5 - FACADE_FRONT_X
	_box(root, "Paving", Vector3(strip_width, SIDEWALK_HALF_HEIGHT * 2.0,
		PAVING_Z_MAX - strip_z_min),
		Vector3(-10.5 - strip_width * 0.5, STREET_Y, (strip_z_min + PAVING_Z_MAX) * 0.5), PAVING)

	var panels := _build_door(root, frame, glass)
	for z in [FACADE_Z_MIN + 1.0, FACADE_Z_MAX - 1.0]:
		var tree: Node3D = TREE.instantiate()
		tree.position = Vector3(-9.2, GROUND_Y, z)
		tree.scale = Vector3.ONE * 0.82
		root.add_child(tree)
		_assign_layer(tree)
	return panels


static func _build_door(
	root: Node3D, frame: Material, glass: Material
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
	return panels


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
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
