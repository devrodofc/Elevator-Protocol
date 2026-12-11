extends Node
## Trocas pontuais de iluminação, sem luzes locais nem reconstrução dos agrupamentos.

enum Group { FRONT, WEST, SIDE, DISTANT }

const DARK_WINDOW := preload("res://src/ui/menus/scenes/enterprise_office_window.tscn")
const WARM_WINDOW := preload("res://src/ui/menus/scenes/enterprise_office_window_lit.tscn")
const ATLAS := preload("res://src/ui/menus/assets/urban_horizon_atlas.png")
const MASK := preload("res://src/ui/menus/assets/urban_horizon_window_mask.png")
const GLASS_SHADER := preload("res://src/ui/menus/assets/urban_window_glass.gdshader")
const HORIZON_SHADER := preload("res://src/ui/menus/assets/urban_horizon_windows.gdshader")
const ATLAS_COLUMNS := [4, 5, 4, 3]
# Um vidro já aceso por variante do atlas fica fora do sorteio.
const FIXED_ATLAS_PANES := [1, -1, -1, 5, 3, 0, -1, 7, 6, 2, 15, -1, 9, 4, 1, 11]

@export_group("Enterprise Protocol — frente")
@export var front_interval := Vector2(4, 6)
@export_range(1, 6) var front_count := 3

@export_group("Enterprise Protocol — lateral")
@export var west_interval := Vector2(4, 6)
@export_range(1, 6) var west_count := 3

@export_group("Casas e construções laterais")
@export var side_interval := Vector2(5, 8)
@export_range(1, 6) var side_count := 2

@export_group("Construções distantes")
@export var distant_interval := Vector2(6, 10)
@export_range(1, 6) var distant_count := 3

@export_group("Vidros iluminados")
@export_color_no_alpha var amber := Color("#E0B07D")
@export_color_no_alpha var warm_white := Color("#F0D1A8")
@export_color_no_alpha var interior_highlight := Color("#FCE6C4")
@export_range(0.0, 2.0, 0.01) var near_emission := 0.58
@export_range(0.0, 2.0, 0.01) var side_emission := 0.52
@export_range(0.0, 2.0, 0.01) var horizon_emission := 0.45
@export_range(0.0, 0.35, 0.01) var emission_variation := 0.12
@export_range(0.0, 0.6, 0.01) var interior_gradient := 0.42
@export_range(0.0, 0.3, 0.01) var interior_depth := 0.14

@export_group("Cortinas")
@export_range(0.1, 5.0, 0.05, "suffix:s") var curtain_duration := 0.5
@export var front_curtain_interval := Vector2(3, 5)
@export_range(1, 6) var front_curtain_count := 2
@export var west_curtain_interval := Vector2(3, 5)
@export_range(1, 6) var west_curtain_count := 2
@export var side_curtain_interval := Vector2(6, 10)
@export_range(1, 6) var side_curtain_count := 1
## Pesos para aberta, parcial e fechada, nessa ordem.
@export var curtain_weights := Vector3(0.40, 0.35, 0.25)


class GlassPane:
	var transform: Transform3D
	var tint_seed: float
	var lit: bool
	var slot: int
	var group: int
	var building: Node
	var glazing: MeshInstance3D
	var blind: MeshInstance3D
	var has_curtain := false
	var curtain_batch: MultiMesh
	var curtain_slot: int
	var curtain_height := 0.0
	var curtain_busy := false

	func set_curtain_height(height: float) -> void:
		curtain_height = height
		write_curtain()

	func write_curtain() -> void:
		if curtain_batch != null:
			var side := float(group == Group.SIDE)
			curtain_batch.set_instance_custom_data(
				curtain_slot, Color(tint_seed, side, curtain_height, float(lit))
			)


class GlassBank:
	var mesh: MultiMesh
	var panes: Array[GlassPane] = []

	func insert(pane: GlassPane) -> void:
		pane.slot = panes.size()
		panes.append(pane)
		_write_slot(pane)
		mesh.visible_instance_count = panes.size()

	func erase(pane: GlassPane) -> void:
		var last: GlassPane = panes.pop_back()
		if last != pane:
			last.slot = pane.slot
			panes[pane.slot] = last
			_write_slot(last)
		mesh.visible_instance_count = panes.size()

	func _write_slot(pane: GlassPane) -> void:
		mesh.set_instance_transform(pane.slot, pane.transform)
		if mesh.use_custom_data:
			var side := float(pane.group == Group.SIDE)
			mesh.set_instance_custom_data(pane.slot, Color(pane.tint_seed, side, 0.0, 0.0))


class AtlasBuilding:
	var mesh: MultiMesh
	var slot: int
	var changes := 0
	var is_distant := false

	func toggle(pane: int) -> void:
		changes ^= 1 << pane
		write_state()

	func write_state() -> void:
		# The atlas has at most 25 panes. The last byte has room for the distance flag.
		var high_byte := ((changes >> 24) & 1) | (128 if is_distant else 0)
		mesh.set_instance_custom_data(slot, Color(
			float(changes & 255) / 255.0,
			float((changes >> 8) & 255) / 255.0,
			float((changes >> 16) & 255) / 255.0,
			float(high_byte) / 255.0
		))


var horizon_material := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
# Cada chave tem uma fila independente de candidatos: andar, casa ou prédio do atlas.
var _candidates: Array[Dictionary] = [{}, {}, {}, {}]
var _clocks: Array[Timer] = []
var _curtains: Array[GlassPane] = []
var _curtain_clocks: Dictionary = {}
var _curtain_rng := RandomNumberGenerator.new()


func prepare(city: Node3D, cell_size: float) -> void:
	_prepare_material(horizon_material, HORIZON_SHADER, horizon_emission)
	horizon_material.set_shader_parameter("facade_atlas", ATLAS)
	horizon_material.set_shader_parameter("window_mask", MASK)

	var dark := DARK_WINDOW.instantiate()
	var warm := ShaderMaterial.new()
	_prepare_material(warm, GLASS_SHADER, near_emission)
	warm.set_shader_parameter("interior_depth", interior_depth)
	var fabric := ShaderMaterial.new()
	_prepare_material(fabric, GLASS_SHADER, near_emission)
	fabric.set_shader_parameter("curtain_surface", true)
	var materials: Array[Material] = [
		dark.get_node("Glazing").get_active_material(0),
		warm,
	]
	dark.free()

	var cells: Dictionary = {}
	var offices := city.get_node("EnterpriseProtocol/OfficeFloors")
	_collect_glass(offices, Group.FRONT, city, cell_size, cells)
	_collect_glass(offices, Group.WEST, city, cell_size, cells)
	var neighborhood := city.get_node("Neighborhood")
	_collect_glass(neighborhood.get_node("Residential"), Group.SIDE, city, cell_size, cells)
	_collect_glass(neighborhood.get_node("Commerce"), Group.SIDE, city, cell_size, cells)
	var curtain_quad := QuadMesh.new()
	curtain_quad.size = Vector2.ONE
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	for cell: Array in cells:
		var panes: Array = cells[cell]
		var bounds: AABB = panes[0].transform * unit_box.get_aabb()
		for pane: GlassPane in panes:
			bounds = bounds.merge(pane.transform * unit_box.get_aabb())
		var banks: Array[GlassBank] = []
		for material in materials:
			var bank := GlassBank.new()
			bank.mesh = MultiMesh.new()
			bank.mesh.transform_format = MultiMesh.TRANSFORM_3D
			bank.mesh.use_custom_data = material == warm
			bank.mesh.mesh = unit_box
			bank.mesh.instance_count = panes.size()
			bank.mesh.visible_instance_count = 0
			# Limites constantes evitam recalcular a caixa a cada troca de instância.
			bank.mesh.custom_aabb = bounds
			var batch := MultiMeshInstance3D.new()
			batch.multimesh = bank.mesh
			batch.material_override = material
			batch.cast_shadow = cell[1]
			city.add_child(batch)
			banks.append(bank)
		for pane: GlassPane in panes:
			banks[int(pane.lit)].insert(pane)
			if pane.building != null:
				_add_candidate(pane.group, pane.building, _toggle_glass.bind(pane, banks))
		_prepare_curtains(city, panes, curtain_quad, fabric)


func _prepare_curtains(city: Node3D, panes: Array, quad: QuadMesh, fabric: ShaderMaterial) -> void:
	var covered: Array[GlassPane] = []
	for pane: GlassPane in panes:
		if pane.has_curtain:
			covered.append(pane)
	if covered.is_empty():
		return
	var batch := MultiMeshInstance3D.new()
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = quad
	mesh.instance_count = covered.size()
	batch.multimesh = mesh
	batch.material_override = fabric
	batch.cast_shadow = covered[0].glazing.cast_shadow
	city.add_child(batch)
	var bounds := AABB()
	for i in covered.size():
		var pane := covered[i]
		var curtain_transform := _curtain_transform(pane, city.global_transform.affine_inverse())
		var pane_bounds := curtain_transform * quad.get_aabb()
		bounds = pane_bounds if i == 0 else bounds.merge(pane_bounds)
		mesh.set_instance_transform(i, curtain_transform)
		pane.curtain_batch = mesh
		pane.curtain_slot = i
		pane.set_curtain_height(0.5 if pane.blind != null else 0.0)
		_curtains.append(pane)
		if pane.blind != null:
			pane.blind.hide()
	mesh.custom_aabb = bounds.grow(0.005)


static func _curtain_transform(pane: GlassPane, to_city: Transform3D) -> Transform3D:
	# Match the glass opening, even if the original blind was smaller.
	var transform_to_city := pane.transform
	var front := pane.transform.basis.z.normalized()
	var depth := pane.transform.basis.z.length() * 0.5
	var tint := pane.glazing.get_parent().get_node("UpperGlassTint") as MeshInstance3D
	var tint_transform := to_city * tint.global_transform
	for i in 8:
		var corner := tint_transform * tint.mesh.get_aabb().get_endpoint(i)
		depth = maxf(depth, (corner - pane.transform.origin).dot(front))
	# Place the cloth ahead of the glass and tint, behind the structural frame.
	transform_to_city.origin += front * (depth + 0.002)
	transform_to_city.basis.z = front
	return transform_to_city


func _prepare_material(material: ShaderMaterial, shader: Shader, strength: float) -> void:
	material.shader = shader
	material.set_shader_parameter("amber", amber)
	material.set_shader_parameter("warm_white", warm_white)
	material.set_shader_parameter("interior_highlight", interior_highlight)
	material.set_shader_parameter("emission_strength", strength)
	material.set_shader_parameter("side_emission", side_emission)
	material.set_shader_parameter("variation", emission_variation)
	material.set_shader_parameter("gradient_strength", interior_gradient)


func _collect_glass(
	section: Node, group: int, city: Node3D, cell_size: float, cells: Dictionary
) -> void:
	var to_city := city.global_transform.affine_inverse()
	var buildings: Dictionary = {}
	for source: MeshInstance3D in section.find_children("Glazing", "MeshInstance3D", true, false):
		var window := source.get_parent()
		if window.scene_file_path not in [DARK_WINDOW.resource_path, WARM_WINDOW.resource_path]:
			continue
		if group == Group.FRONT and not window.name.begins_with("FrontWindow"):
			continue
		if group == Group.WEST and not window.name.begins_with("WestWindow"):
			continue
		var box := source.mesh as BoxMesh
		if box == null or not source.is_visible_in_tree():
			continue
		var pane := GlassPane.new()
		pane.group = group
		pane.lit = source.get_active_material(0).emission_enabled
		pane.glazing = source
		pane.blind = window.get_node_or_null("InteriorBlind") as MeshInstance3D
		pane.transform = to_city * source.global_transform
		# Fixa a variação ao vidro, mesmo quando ele troca de posição no agrupamento.
		pane.tint_seed = float(posmod(hash(pane.transform.origin), 256)) / 255.0
		pane.transform.basis = pane.transform.basis.scaled_local(box.size)
		var cell := [Vector3i((pane.transform.origin / cell_size).floor()), source.cast_shadow]
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(pane)
		var building := window.get_parent()
		if not buildings.has(building):
			buildings[building] = []
		buildings[building].append(pane)
		source.hide()

	# Uma referência acesa e outra apagada por andar ou construção.
	var office_has_curtains := false
	if group == Group.FRONT or group == Group.WEST:
		office_has_curtains = section.find_child("InteriorBlind", true, false) != null
	for building: Node in buildings:
		var panes: Array = buildings[building]
		var has_curtains := (
			office_has_curtains or building.find_child("InteriorBlind", true, false) != null
		)
		var fixed_lit: GlassPane
		var fixed_dark: GlassPane
		for pane: GlassPane in panes:
			pane.has_curtain = has_curtains
			if pane.lit and fixed_lit == null:
				fixed_lit = pane
			elif not pane.lit and fixed_dark == null:
				fixed_dark = pane
		if panes.size() >= 2:
			if fixed_lit == null:
				fixed_lit = panes[1]
				fixed_lit.lit = true
			if fixed_dark == null:
				fixed_dark = panes[1]
				fixed_dark.lit = false
			for pane: GlassPane in panes:
				if pane != fixed_lit and pane != fixed_dark:
					pane.building = building


static func _toggle_glass(pane: GlassPane, banks: Array[GlassBank]) -> void:
	banks[int(pane.lit)].erase(pane)
	pane.lit = not pane.lit
	banks[int(pane.lit)].insert(pane)
	pane.write_curtain()


func register_atlas(source: MeshInstance3D, mesh: MultiMesh, slot: int) -> void:
	var tile := source.mesh.resource_path.get_slice("::", 1).split("_")
	assert(tile.size() == 3 and tile[0] == "HorizonFacade")
	var row := int(tile[1])
	var column := int(tile[2])
	var building := AtlasBuilding.new()
	building.mesh = mesh
	building.slot = slot
	var owner_building := source.get_parent()
	var group := (
		Group.DISTANT if owner_building.get_parent().name == &"SimplifiedSkyline" else Group.SIDE
	)
	building.is_distant = group == Group.DISTANT
	var fixed_lit: int = FIXED_ATLAS_PANES[row * 4 + column]
	if fixed_lit < 0:
		fixed_lit = 0
		building.toggle(fixed_lit)
	else:
		building.write_state()
	# O índice 0 só vem aceso nos mosaicos 1/1; nesses casos, use o índice 1.
	var fixed_dark := 1 if fixed_lit == 0 else 0
	for pane in (row + 2) * ATLAS_COLUMNS[column]:
		if pane != fixed_lit and pane != fixed_dark:
			_add_candidate(group, owner_building, _toggle_atlas.bind(building, pane))


static func _toggle_atlas(building: AtlasBuilding, pane: int) -> void:
	building.toggle(pane)


func _add_candidate(group: int, building: Node, toggle: Callable) -> void:
	var buckets := _candidates[group]
	if not buckets.has(building):
		buckets[building] = []
	buckets[building].append(toggle)


func start() -> void:
	_rng.randomize()
	for group in _candidates.size():
		var clock := Timer.new()
		clock.one_shot = true
		clock.timeout.connect(_on_event.bind(group))
		add_child(clock)
		_clocks.append(clock)
		_schedule(group)

	_curtain_rng.randomize()
	for group in [Group.FRONT, Group.WEST, Group.SIDE]:
		if not _curtains.any(func(pane: GlassPane) -> bool: return pane.group == group):
			continue
		var clock := Timer.new()
		clock.one_shot = true
		clock.timeout.connect(_on_curtain_event.bind(group))
		add_child(clock)
		_curtain_clocks[group] = clock
		_schedule_curtain(group)


func _schedule_curtain(group: int) -> void:
	var intervals := [front_curtain_interval, west_curtain_interval, side_curtain_interval]
	var interval: Vector2 = intervals[group]
	var low := maxf(0.1, minf(interval.x, interval.y))
	var high := maxf(low, maxf(interval.x, interval.y))
	_curtain_clocks[group].start(_curtain_rng.randf_range(low, high))


func _animate_curtain(pane: GlassPane, target: float, delay := 0.0) -> Tween:
	if pane.curtain_busy:
		return null
	# A reserva inclui o atraso antes do início, evitando dois movimentos para o mesmo vidro.
	pane.curtain_busy = true
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var movement := tween.tween_method(
		pane.set_curtain_height, pane.curtain_height, target, curtain_duration
	)
	movement.set_delay(delay)
	tween.finished.connect(_release_curtain.bind(pane))
	return tween


static func _release_curtain(pane: GlassPane) -> void:
	pane.curtain_busy = false


func _on_curtain_event(group: int) -> void:
	var available: Array[GlassPane] = []
	for pane in _curtains:
		if pane.group == group and not pane.curtain_busy:
			available.append(pane)
	var count: int = [front_curtain_count, west_curtain_count, side_curtain_count][group]
	var started := 0
	var delay := 0.0
	while started < count and not available.is_empty():
		var pane := available.pop_at(_choose_curtain(available)) as GlassPane
		var target := _choose_curtain_height(pane.curtain_height)
		if target < 0.0:
			continue
		_animate_curtain(pane, target, delay)
		started += 1
		delay += _curtain_rng.randf_range(0.0, 0.4)
	_schedule_curtain(group)


func _choose_curtain(available: Array[GlassPane]) -> int:
	# Uma janela acesa tem três vezes o peso de uma apagada.
	var total := 0
	for pane in available:
		total += 3 if pane.lit else 1
	var roll := _curtain_rng.randi_range(1, total)
	for i in available.size():
		roll -= 3 if available[i].lit else 1
		if roll <= 0:
			return i
	return 0


func _choose_curtain_height(current: float) -> float:
	var heights := [0.0, 0.5, 1.0]
	var weights := curtain_weights.max(Vector3.ZERO)
	for i in heights.size():
		if absf(current - heights[i]) < 0.01:
			weights[i] = 0.0
	var total := weights.x + weights.y + weights.z
	if total <= 0.0:
		return -1.0
	var roll := _curtain_rng.randf() * total
	for i in heights.size():
		if weights[i] <= 0.0:
			continue
		if roll <= weights[i]:
			return heights[i]
		roll -= weights[i]
	return -1.0


func _schedule(group: int) -> void:
	var interval: Vector2 = [front_interval, west_interval, side_interval, distant_interval][group]
	var low := maxf(1.0, minf(interval.x, interval.y))
	_clocks[group].start(_rng.randf_range(low, maxf(low, maxf(interval.x, interval.y))))


func _on_event(group: int) -> void:
	var buckets := _candidates[group]
	var buildings := buckets.keys()
	var count: int = [front_count, west_count, side_count, distant_count][group]
	var changes := mini(buildings.size(), count)
	# Sem repetição de andar ou prédio no mesmo evento.
	for change in changes:
		var index := _rng.randi_range(change, buildings.size() - 1)
		var building: Node = buildings[index]
		buildings[index] = buildings[change]
		var options: Array = buckets[building]
		var toggle: Callable = options[_rng.randi_range(0, options.size() - 1)]
		toggle.call()
	_schedule(group)
