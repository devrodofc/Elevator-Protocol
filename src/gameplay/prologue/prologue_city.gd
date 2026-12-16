extends RefCounted
## Cidade do prólogo, montada com os modelos da tela inicial SEM editá-los: as cenas do menu são
## instanciadas fora da árvore, as malhas de cada modelo são fundidas por material e só o resultado
## entra em cena. A rua corre em Z; o lado +X é o da calçada da protagonista (casas e prédio) e o
## lado -X é o da pracinha.

const NEIGHBORHOOD := "res://src/ui/menus/scenes/urban_neighborhood.tscn"
const ENTERPRISE := "res://src/ui/menus/scenes/enterprise_protocol_facade.tscn"
const PLAZA := "res://src/ui/menus/scenes/urban_foreground_plaza.tscn"
const TREE := "res://src/ui/menus/scenes/urban_tree.tscn"
const LAMP := "res://src/ui/menus/scenes/urban_street_light.tscn"
const ASPHALT = preload("res://src/ui/menus/assets/urban_asphalt.tres")
const PAVING = preload("res://src/ui/menus/assets/urban_paving.tres")

const LIGHT_LAYER := 2
const GROUND_Y := 0.68  # topo da calçada (prologue_world.gd: GROUND_Y)
const STREET_X := -16.8
const ROAD_TOP := 0.572
const ROAD_HALF_WIDTH := 3.795
const SIDEWALK_OFFSET := 4.97
const SIDEWALK_HALF_WIDTH := 1.175
const Z_MIN := -360.0
const Z_MAX := 320.0

## Extremos em Z percorridos pela câmera do lado de fora e no saguão, com folga.
const CAMERA_Z_MIN := -47.0
const CAMERA_Z_MAX := 4.0

# --- névoa (metros até a câmera) ---
const FOG_BEGIN := 50.0
const FOG_END := 240.0
const FOG_CURVE := 1.6
## O nível de cada lote é fixado na construção, pela menor distância dele ao trajeto da câmera. Não
## há visibility_range: nada troca, esmaece ou some à frente de quem anda.
const LOD_FULL_MAX := 55.0
const LOD_SIMPLE_MAX := 170.0
## Um nó só é ocultado quando o AABB inteiro ficou esta distância atrás da câmera, em Z. A folga
## cobre o campo de visão lateral quando ela vira para a porta.
const BEHIND_MARGIN := 25.0

const NEAR_FRONT_X := -10.5  # testada dos lotes do lado +X
const FAR_FRONT_X := -23.0  # testada dos lotes do lado -X
const LOT_GAP := 0.3

# --- prédio da empresa ---
const BUILDING_Z := -2.5  # centrado na parede do saguão
const BUILDING_FRONT_LOCAL_Z := 6.0
const ENTRY_SHIFT := 4.5  # centra marquise, pilares e letreiro na porta (z = 2,0)
## A marquise recua 0,8 m para a protagonista continuar parando antes dela (x = -10).
const CANOPY_SETBACK := 0.8
const CANOPY_FRONT_X := -7.6 + BUILDING_FRONT_LOCAL_Z - (9.12 - CANOPY_SETBACK)  # -9,92
const ENTRY_PARTS: Array[String] = [
	"Canopy", "WestCanopyFixture", "EastCanopyFixture",
	"WestEntryPier", "EastEntryPier", "WestPierFoot", "EastPierFoot",
]
## Peças que no menu se apoiam no patamar elevado (RaisedLanding, topo 1,135), omitido aqui. As
## esticadas descem até a calçada mantendo o topo; os plintos descem inteiros.
const STRETCHED_TO_GROUND: Array[String] = [
	"FrontCornerWestPier", "RearCornerWestPier", "WestGroundWall", "ServiceSidePanel",
	"AccessSidePanel", "WestEntryPier", "EastEntryPier",
]
const LOWERED_TO_GROUND: Array[String] = ["WestPlinth", "WestPierFoot", "EastPierFoot"]
## Nichos das duas portas laterais do saguão (global), com 1 cm de folga. A lateral do prédio do
## menu passa por eles: é recortada daqui, ou a parede aparece por dentro das portas.
const SIDE_DOOR_VOLUMES: Array[AABB] = [
	AABB(Vector3(-5.01, 0.0, -11.72), Vector3(2.82, 2.96, 1.32)),
	AABB(Vector3(2.19, 0.0, -11.72), Vector3(2.82, 2.96, 1.32)),
]
## Interior do saguão (global). Nenhuma malha do prédio pode encostar nele.
const LOBBY_VOLUME := AABB(Vector3(-7.39, 0.0, -10.9), Vector3(14.89, 3.55, 16.8))
const LOBBY_WALL_TOP := 3.6
## Recorte do terreno, em planta: paredes do saguão e cabines dos elevadores (até x = 10,95), com
## folga. O topo do terreno (0,512) está acima do piso do saguão (0): sem o recorte, cobre o piso.
const GROUND_HOLE_MIN := Vector2(-7.6, -11.75)
const GROUND_HOLE_MAX := Vector2(11.0, 6.15)
## A face inferior do teto do saguão está em 3,60 (laje de 3,60 a 3,80). O miolo do prédio começa
## dentro da laje: começando em 3,60 ficaria coplanar com o teto (z-fighting visto de dentro).
const CORE_BOTTOM := 3.7
const PLAZA_Z := -14.0
## O poste que cairia em z = 1 ficava no caminho da calçada até a porta.
const LAMP_DOOR_Z := -8.0

const HOUSES: Array[String] = [
	"Residential/SobradoDaEsquina", "Residential/CasaComGaragem",
	"Residential/CasaDaVaranda", "Residential/CasaCal",
	"Residential/CasaPatio", "Residential/CasaDaTravessa",
]
const SHOPS: Array[String] = ["Commerce/PadariaSantaRosa", "Commerce/MercadoDoPatio"]


static func fog_transmittance(distance: float) -> float:
	return 1.0 - pow(clampf((distance - FOG_BEGIN) / (FOG_END - FOG_BEGIN), 0.0, 1.0), FOG_CURVE)


## Culling da cidade: só oculta o que já ficou para trás.
static func cull_behind(city: Node3D, camera_z: float) -> void:
	for child in city.get_children():
		if child.has_meta(&"z_max"):
			(child as Node3D).visible = float(child.get_meta(&"z_max")) > camera_z - BEHIND_MARGIN


## Menor distância em Z entre `z` e qualquer posição da câmera.
static func distance_to_camera_path(z: float) -> float:
	return maxf(maxf(CAMERA_Z_MIN - z, z - CAMERA_Z_MAX), 0.0)


static func build(parent: Node3D, sky: Color) -> Node3D:
	var city := Node3D.new()
	city.name = "City"
	parent.add_child(city)
	_build_ground(city)

	var lod := _lod_materials(sky)
	var models := {}
	var neighborhood: Node3D = (load(NEIGHBORHOOD) as PackedScene).instantiate()
	for path in HOUSES + SHOPS:
		models[path] = _bake(neighborhood.get_node(path))
	neighborhood.free()

	var far_blocks: Array[Transform3D] = []
	var houses := HOUSES.duplicate()
	# Lado +X: casas antes do prédio, comércio e casas depois dele.
	_row(city, models, houses, NEAR_FRONT_X, -1.0, -12.3, Z_MIN, lod, far_blocks)
	_row(city, models, SHOPS + houses, NEAR_FRONT_X, 1.0, 8.4, Z_MAX, lod, far_blocks)
	# Lado -X: a pracinha no meio, casas para os dois lados.
	var plaza_root: Node3D = (load(PLAZA) as PackedScene).instantiate()
	var plaza := _bake(plaza_root)
	plaza_root.free()
	var plaza_box: AABB = plaza.get_aabb()
	var half_plaza: float = plaza_box.size.x * 0.5
	var plaza_basis := Basis(Vector3.UP, -PI * 0.5)
	var placed: AABB = Transform3D(plaza_basis, Vector3.ZERO) * plaza_box
	var plaza_node := _mesh_node(city, "Plaza", plaza, Transform3D(plaza_basis, Vector3(
		FAR_FRONT_X - placed.end.x, GROUND_Y - placed.position.y,
		PLAZA_Z - placed.get_center().z
	)))
	var mixed := houses.duplicate()
	mixed.reverse()
	_row(city, models, mixed, FAR_FRONT_X, -1.0, PLAZA_Z - half_plaza - 1.0, Z_MIN, lod, far_blocks)
	_row(city, models, mixed, FAR_FRONT_X, 1.0, PLAZA_Z + half_plaza + 1.0, Z_MAX, lod, far_blocks)

	if not far_blocks.is_empty():
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = lod["silhouette_mesh"]
		multi.instance_count = far_blocks.size()
		for i in far_blocks.size():
			multi.set_instance_transform(i, far_blocks[i])
		var node := MultiMeshInstance3D.new()
		node.name = "FarSilhouettes"
		node.multimesh = multi
		node.layers = LIGHT_LAYER
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(node)

	_build_furniture(city)
	_build_company(city)
	return city


## Preenche um trecho de calçada com lotes, de `from_z` até `to_z`, no sentido `step`.
static func _row(
	city: Node3D, models: Dictionary, paths: Array, front_x: float, step: float,
	from_z: float, to_z: float, lod: Dictionary, far_blocks: Array[Transform3D]
) -> void:
	var toward_street := -1.0 if front_x == NEAR_FRONT_X else 1.0
	var basis := Basis(Vector3.UP, toward_street * PI * 0.5)
	var z := from_z
	var index := 0
	while (to_z - z) * step > 0.0:
		var path: String = paths[index % paths.size()]
		var mesh: ArrayMesh = models[path]
		var box: AABB = Transform3D(basis, Vector3.ZERO) * mesh.get_aabb()
		var width := box.size.z
		var center_z := z + step * width * 0.5
		var front := box.position.x if front_x == NEAR_FRONT_X else box.end.x
		var pose := Transform3D(basis, Vector3(
			front_x - front, GROUND_Y - box.position.y, center_z - box.get_center().z
		))
		var bounds := pose * mesh.get_aabb()
		var nearest := maxf(distance_to_camera_path(center_z) - width * 0.5, 0.0)
		var height := bounds.size.y
		var label := path.get_file() + "_%d" % city.get_child_count()
		var body := Transform3D(
			Basis.from_scale(Vector3(bounds.size.x * 0.6, height, width * 0.85)),
			Vector3(bounds.get_center().x, GROUND_Y + height * 0.5, center_z)
		)
		if nearest < LOD_FULL_MAX:
			_mesh_node(city, label, mesh, pose)
		elif nearest < LOD_SIMPLE_MAX:
			_mesh_node(city, label + "_Simple", lod["simple_mesh"], body)
		else:
			far_blocks.append(body)
		z += step * (width + LOT_GAP)
		index += 1


static func _lod_materials(sky: Color) -> Dictionary:
	# Cubo unitário em três superfícies: paredes, telhado e faixa de janelas.
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var simple := ArrayMesh.new()
	var parts := [
		[Color(0.64, 0.62, 0.57), [Transform3D.IDENTITY]],
		[Color(0.33, 0.29, 0.27), [Transform3D(
			Basis.from_scale(Vector3(1.06, 0.1, 1.04)), Vector3(0, 0.53, 0)
		)]],
		[Color(0.16, 0.21, 0.24), [Transform3D(
			Basis.from_scale(Vector3(1.02, 0.22, 0.78)), Vector3(0, 0.08, 0)
		)]],
	]
	for part: Array in parts:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pose: Transform3D in part[1]:
			surface.append_from(unit, 0, pose)
		var material := StandardMaterial3D.new()
		material.albedo_color = part[0]
		material.roughness = 0.9
		surface.set_material(material)
		surface.commit(simple)
	var silhouette := BoxMesh.new()
	silhouette.size = Vector3.ONE
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.albedo_color = sky.darkened(0.18)
	silhouette.material = flat
	return {"simple_mesh": simple, "silhouette_mesh": silhouette}


static func _mesh_node(
	parent: Node3D, node_name: String, mesh: Mesh, pose: Transform3D
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.transform = pose
	node.layers = LIGHT_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta(&"z_max", (pose * mesh.get_aabb()).end.z)
	parent.add_child(node)
	return node


## Funde todas as malhas sob `root` numa ArrayMesh com uma superfície por material, no espaço local
## de `root`. `keep` recebe (caminho relativo, AABB local) e decide se a malha entra.
static func _bake(
	root: Node3D, keep := Callable(), shift := Callable(), fit := Callable(),
	holes: Array[AABB] = []
) -> ArrayMesh:
	var tools: Dictionary = {}
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.visible:
			continue
		var pose := part.transform
		var node: Node = part.get_parent()
		while node != root:
			if node is Node3D:
				pose = (node as Node3D).transform * pose
			node = node.get_parent()
		var path := String(root.get_path_to(part))
		if shift.is_valid():
			pose.origin += shift.call(path)
		if keep.is_valid() and not keep.call(path, pose * part.mesh.get_aabb()):
			continue
		if fit.is_valid():
			pose = (fit.call(path, pose * part.mesh.get_aabb()) as Transform3D) * pose
		for piece: Array in _carve(part.mesh, pose, holes):
			var mesh: Mesh = piece[0]
			for surface_index in mesh.get_surface_count():
				var material := part.get_active_material(surface_index)
				if not tools.has(material):
					var tool := SurfaceTool.new()
					tool.begin(Mesh.PRIMITIVE_TRIANGLES)
					tools[material] = tool
				(tools[material] as SurfaceTool).append_from(mesh, surface_index, piece[1])
	var result := ArrayMesh.new()
	for material: Material in tools:
		var tool: SurfaceTool = tools[material]
		tool.set_material(material)
		tool.commit(result)
	return result


## [[malha, pose]] da peça sem os `holes` (no mesmo espaço de `pose`). Uma caixa que encosta num
## recorte vira as caixas que sobram em volta dele; o resto passa como está.
static func _carve(mesh: Mesh, pose: Transform3D, holes: Array[AABB]) -> Array:
	var whole: AABB = pose * mesh.get_aabb()
	if not mesh is BoxMesh or not holes.any(func(hole: AABB) -> bool: return whole.intersects(hole)):
		return [[mesh, pose]]
	var boxes: Array[AABB] = [whole]
	for hole in holes:
		var rest: Array[AABB] = []
		for box in boxes:
			if not box.intersects(hole):
				rest.append(box)
				continue
			var core := box.intersection(hole)
			var left := box
			for axis in 3:
				if core.position[axis] - left.position[axis] > 0.001:
					var below := left
					below.size[axis] = core.position[axis] - left.position[axis]
					rest.append(below)
				if left.end[axis] - core.end[axis] > 0.001:
					var above := left
					above.position[axis] = core.end[axis]
					above.size[axis] = left.end[axis] - core.end[axis]
					rest.append(above)
				left.position[axis] = core.position[axis]
				left.size[axis] = core.size[axis]
		boxes = rest
	var pieces: Array = []
	for box in boxes:
		var part := BoxMesh.new()
		part.size = box.size
		pieces.append([part, Transform3D(Basis.IDENTITY, box.get_center())])
	return pieces


static func _build_company(city: Node3D) -> void:
	var root: Node3D = (load(ENTERPRISE) as PackedScene).instantiate()
	var basis := Basis(Vector3.UP, -PI * 0.5)
	var origin := Vector3(-7.6 + BUILDING_FRONT_LOCAL_Z, GROUND_Y, BUILDING_Z)
	var pose := Transform3D(basis, origin)
	var shift := func(path: String) -> Vector3:
		if not path.begins_with("MainEntrance/"):
			return Vector3.ZERO
		var part := path.get_slice("/", 1)
		var canopy := part.contains("Canopy")
		return Vector3(ENTRY_SHIFT, 0, -CANOPY_SETBACK if canopy else 0.0)
	var keep := func(path: String, box: AABB) -> bool:
		if path.begins_with("MainEntrance/"):
			var part := path.get_slice("/", 1)
			for prefix in ENTRY_PARTS:
				if part.begins_with(prefix):
					return true
			return false
		return not (pose * box).intersects(LOBBY_VOLUME)
	# O y local 0 do modelo é o topo da calçada (a origem está em GROUND_Y).
	var fit := func(path: String, box: AABB) -> Transform3D:
		var part := path.get_slice("/", 1)
		if LOWERED_TO_GROUND.has(part):
			return Transform3D(Basis.IDENTITY, Vector3(0, -box.position.y, 0))
		if STRETCHED_TO_GROUND.has(part):
			var factor := box.end.y / box.size.y
			return Transform3D(
				Basis.from_scale(Vector3(1, factor, 1)), Vector3(0, box.end.y * (1.0 - factor), 0)
			)
		return Transform3D.IDENTITY
	var holes: Array[AABB] = []
	for volume in SIDE_DOOR_VOLUMES:
		holes.append(pose.affine_inverse() * volume)
	var mesh := _bake(root, keep, shift, fit, holes)
	var building := _mesh_node(city, "Company", mesh, pose)

	# Miolo recriado só acima do saguão, e a faixa entre a parede dele e as primeiras janelas.
	var core := root.get_node("Structure/OfficeCore") as MeshInstance3D
	var material := core.get_active_material(0)
	var bottom := CORE_BOTTOM
	var top := GROUND_Y + 20.23
	_box(city, "CompanyCore", Vector3(11.56, top - bottom, 18.18),
		Vector3(origin.x + 0.21, (bottom + top) * 0.5, BUILDING_Z + 0.31), material)
	_box(city, "CompanySpandrel", Vector3(0.45, 1.15, 18.18),
		Vector3(-7.38, bottom + 0.575, BUILDING_Z + 0.31), material)
	# Fecha a fachada entre a parede e a faixa, por fora da laje (que começa em x = -7,5).
	_box(city, "CompanyLip", Vector3(0.1, CORE_BOTTOM - LOBBY_WALL_TOP, 18.18),
		Vector3(-7.555, (LOBBY_WALL_TOP + CORE_BOTTOM) * 0.5, BUILDING_Z + 0.31), material)

	var sign_source := root.get_node_or_null("MainEntrance/CompanySign") as Node3D
	if sign_source:
		var sign_node: Node3D = sign_source.duplicate()
		var local := sign_source.transform
		local.origin.x += ENTRY_SHIFT
		sign_node.transform = pose * local
		city.add_child(sign_node)
		var parts: Array[Node] = sign_node.find_children("*", "GeometryInstance3D", true, false)
		if sign_node is GeometryInstance3D:
			parts.append(sign_node)
		for part: GeometryInstance3D in parts:
			part.layers = LIGHT_LAYER
	root.free()


static func _build_ground(city: Node3D) -> void:
	var length := Z_MAX - Z_MIN
	var center_z := (Z_MIN + Z_MAX) * 0.5
	var earth := StandardMaterial3D.new()
	earth.albedo_color = Color(0.40, 0.42, 0.38)
	earth.roughness = 0.95
	# Em quatro peças, em volta do saguão.
	var west := STREET_X - 80.0
	var east := STREET_X + 80.0
	var hole_min := GROUND_HOLE_MIN
	var hole_max := GROUND_HOLE_MAX
	for part: Array in [
		["GroundWest", west, hole_min.x, Z_MIN, Z_MAX],
		["GroundEast", hole_max.x, east, Z_MIN, Z_MAX],
		["GroundSouth", hole_min.x, hole_max.x, Z_MIN, hole_min.y],
		["GroundNorth", hole_min.x, hole_max.x, hole_max.y, Z_MAX],
	]:
		_box(city, part[0], Vector3(part[2] - part[1], 0.2, part[4] - part[3]),
			Vector3((part[1] + part[2]) * 0.5, ROAD_TOP - 0.16, (part[3] + part[4]) * 0.5), earth)
	_box(city, "Asphalt", Vector3(ROAD_HALF_WIDTH * 2.0, 0.12, length),
		Vector3(STREET_X, ROAD_TOP - 0.06, center_z), ASPHALT)
	for side: float in [-1.0, 1.0]:
		_box(city, "Sidewalk", Vector3(SIDEWALK_HALF_WIDTH * 2.0, 0.32, length),
			Vector3(STREET_X + side * SIDEWALK_OFFSET, GROUND_Y - 0.16, center_z), PAVING)
	# Faixas entre as calçadas e as testadas.
	# Piso sob a lateral do prédio, entre o "Paving" da fachada e o canto dos fundos.
	# Diante das portas laterais, o piso para atrás dos nichos (z = -11,72).
	for part: Array in [
		["CompanyApronWest", -7.6, -5.01, -11.0], ["CompanyApronDoorLeft", -5.01, -2.19, -11.72],
		["CompanyApronMiddle", -2.19, 2.19, -11.0], ["CompanyApronDoorRight", 2.19, 4.4, -11.72],
	]:
		_box(city, part[0], Vector3(part[2] - part[1], 0.32, part[3] + 12.0),
			Vector3((part[1] + part[2]) * 0.5, GROUND_Y - 0.16, (part[3] - 12.0) * 0.5), PAVING)
	# Interrompidas diante da fachada, onde o piso é o "Paving" de prologue_world.gd.
	for part: Array in [["NearPavingSouth", Z_MIN, -12.0], ["NearPavingNorth", 14.5, Z_MAX]]:
		_box(city, part[0], Vector3(2.9, 0.32, part[2] - part[1]),
			Vector3(-9.1, GROUND_Y - 0.162, (part[1] + part[2]) * 0.5), PAVING)
	var dash := BoxMesh.new()
	dash.size = Vector3(0.14, 0.02, 2.4)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.78, 0.78, 0.72)
	dash.material = paint
	var dashes := MultiMesh.new()
	dashes.transform_format = MultiMesh.TRANSFORM_3D
	dashes.mesh = dash
	dashes.instance_count = int(length / 7.0)
	for i in dashes.instance_count:
		dashes.set_instance_transform(i, Transform3D(Basis.IDENTITY,
			Vector3(STREET_X, ROAD_TOP + 0.01, Z_MIN + 3.5 + i * 7.0)))
	var node := MultiMeshInstance3D.new()
	node.name = "Dashes"
	node.multimesh = dashes
	node.layers = LIGHT_LAYER
	city.add_child(node)


static func _build_furniture(city: Node3D) -> void:
	# [cena, x, passo, fase, giro]. Postes na borda interna da calçada, fora da faixa dos pedestres;
	# árvores junto ao meio-fio, com a copa fora das casas e o tronco fora da outra faixa.
	for entry: Array in [[TREE, -20.86, 13.0, 6.0, PI * 0.5], [LAMP, -10.66, 26.0, 0.0, 0.0]]:
		var root: Node3D = (load(entry[0]) as PackedScene).instantiate()
		var mesh := _bake(root)
		root.free()
		var z: float = CAMERA_Z_MIN - 30.0 + float(entry[3])
		while z < CAMERA_Z_MAX + 40.0:
			var node := _mesh_node(city, "Furniture", mesh,
				Transform3D(Basis(Vector3.UP, entry[4]), Vector3(
					entry[1], GROUND_Y, LAMP_DOOR_Z if entry[0] == LAMP and is_equal_approx(z, 1.0) else z
				)))
			z += float(entry[2])


static func _box(
	parent: Node3D, box_name: String, size: Vector3, at: Vector3, material: Material
) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	_mesh_node(parent, box_name, mesh, Transform3D(Basis.IDENTITY, at))
