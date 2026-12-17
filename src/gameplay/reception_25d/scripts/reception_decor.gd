extends Node3D
## Purely cosmetic dressing of the 3D reception (days 1–4): ceiling panels, the waiting set (sofa,
## coffee table and two chairs), potted plants and wall posters. Never touches the queue, routes or
## dialogue. Every item lives under a stable group node (Lights, Seating, Plants, Posters) so it can
## be reverted or reskinned by replacing one builder. Coordinates are local to RoomViewport/Room.
##
## The sittable spots are the scene's SittingPoint01–04 markers (moved in reception_3d.tscn onto the
## sofa and chairs below). NPCs face their Approach marker while seated, so each piece faces it.

const FONT := preload("res://assets/fonts/pixeloid_sans_bold.ttf")

## Ceiling LED panels, parallel to the door→desk (Z) axis. The light under each one joins the
## horror director's lights (flicker/blackout) and has no shadow.
const PANELS := [
	{"name": "PanelLeft", "at": Vector3(-1.6, 3.575, -4.0)},
	{"name": "PanelRight", "at": Vector3(1.6, 3.575, -4.0)},
]
const PANEL_SIZE := Vector3(0.24, 0.05, 1.2)
const PANEL_LIGHT_COLOR := Color(0.86, 0.92, 1.0)
const PANEL_LIGHT_ENERGY := 0.7
const PANEL_LIGHT_RANGE := 6.5
const PANEL_EMISSION := 0.9

## Waiting set along the left wall, between Marta's two peripheral spots (horror_director.gd).
const SOFA_AT := Vector3(-6.95, 0.0, -6.45)
const SOFA_SIZE := Vector3(0.8, 0.0, 2.8) # depth (x), length (z)
const TABLE_AT := Vector3(-6.325, 0.0, -6.45)
const TABLE_SIZE := Vector3(0.35, 0.42, 0.3) # x, height, z
## Chairs: position and yaw (radians, facing = local +Z), matching SittingPoint01/04.
const CHAIRS := [
	{"name": "ChairSouth", "at": Vector3(-5.45, 0.0, -4.25), "yaw": 1.4494},
	{"name": "ChairNorth", "at": Vector3(-5.45, 0.0, -8.65), "yaw": 1.4255},
]

## Potted plants in corners and against walls, outside every NPC route (see the keep-out test).
const PLANTS := [
	{"name": "PlantBackLeftCorner", "at": Vector3(-7.0, 0.0, -10.5), "height": 1.25},
	{"name": "PlantBesideLeftDoor", "at": Vector3(-5.4, 0.0, -10.55), "height": 1.05},
	{"name": "PlantLeftPier", "at": Vector3(-7.1, 0.0, -3.15), "height": 1.4},
	{"name": "PlantFrontLeft", "at": Vector3(-7.05, 0.0, -0.3), "height": 1.1},
	{"name": "PlantFrontRight", "at": Vector3(6.95, 0.0, 1.6), "height": 1.2},
]

## Paper posters. "at" is the centre on the wall face, "yaw" turns the paper to face the room.
## Texts are translation keys (strings.csv); Label3D translates them at runtime.
const BACK := 0.0
const LEFT := PI * 0.5
const RIGHT := -PI * 0.5
const POSTERS := [
	{"name": "PosterBusinessIdea", "at": Vector3(-1.3, 1.75, -10.885), "yaw": BACK,
		"size": Vector2(0.9, 0.62), "paper": Color("e9c46a"),
		"text": "Ideia de negócio? É aqui na Enterprise Protocol!"},
	{"name": "PosterFamily", "at": Vector3(1.3, 1.75, -10.885), "yaw": BACK,
		"size": Vector2(0.8, 0.56), "paper": Color("f4a6a6"),
		"text": "Nossa família cresce todo mês!"},
	{"name": "PosterHiring", "at": Vector3(-6.8, 1.8, -10.885), "yaw": BACK,
		"size": Vector2(0.62, 0.7), "paper": Color("9fd3c7"),
		"text": "Vagas abertas. Sempre."},
	{"name": "PosterNoIncidents", "at": Vector3(6.2, 1.8, -10.885), "yaw": BACK,
		"size": Vector2(0.7, 0.6), "paper": Color("f1f1e6"),
		"text": "Dias sem acidentes:", "kind": "incidents"},
	{"name": "PosterSmile", "at": Vector3(7.385, 1.7, -3.5), "yaw": RIGHT,
		"size": Vector2(0.5, 0.66), "paper": Color("fff3a0"),
		"text": "Sorria, você está sendo filmado! :)", "kind": "smile"},
	{"name": "PosterEmployee", "at": Vector3(7.385, 1.7, -6.9), "yaw": RIGHT,
		"size": Vector2(0.5, 0.66), "paper": Color("c9d6f2"),
		"text": "Funcionário do mês:", "kind": "employee"},
	{"name": "PosterAskMarta", "at": Vector3(-5.65, 1.8, -10.885), "yaw": BACK,
		"size": Vector2(0.5, 0.66), "paper": Color("d7c4f0"),
		"text": "Dúvidas? Pergunte à Srta. Marta. Ela sabe de tudo."},
]
const INK := Color("1d1b22")
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const RED_INK := Color("b3202a")

## Ceiling LED panels and their lights. The Day 5 reception turns them off to keep its dark mood.
@export var panels_enabled: bool = true

var _materials: Dictionary = {}


func _ready() -> void:
	if panels_enabled:
		_build_lights(get_node("Lights"))
	_build_seating(get_node("Seating"))
	_build_plants(get_node("Plants"))
	_build_posters(get_node("Posters"))


## Lights the horror director should drive (flicker, blackout). Each has meta "diffuser"
## (the panel's emissive material) and "diffuser_energy".
func panel_lights() -> Array[Light3D]:
	var found: Array[Light3D] = []
	for node in get_node("Lights").find_children("*", "Light3D", true, false):
		found.append(node as Light3D)
	return found


# --- lights -----------------------------------------------------------------------------------

func _build_lights(group: Node3D) -> void:
	for entry: Dictionary in PANELS:
		var panel := Node3D.new()
		panel.name = entry["name"]
		panel.position = entry["at"]
		group.add_child(panel)
		_box(panel, "Housing", Vector3(PANEL_SIZE.x + 0.04, 0.035, PANEL_SIZE.z + 0.04),
			Vector3(0, 0.0075, 0), Color("e9ecee"))
		var diffuser := StandardMaterial3D.new()
		diffuser.albedo_color = Color(0.93, 0.96, 1.0)
		diffuser.emission_enabled = true
		diffuser.emission = PANEL_LIGHT_COLOR
		diffuser.emission_energy_multiplier = PANEL_EMISSION
		diffuser.roughness = 1.0
		var lens := _box(panel, "Diffuser", Vector3(PANEL_SIZE.x, 0.02, PANEL_SIZE.z),
			Vector3(0, -0.02, 0), Color.WHITE)
		lens.material_override = diffuser
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var light := OmniLight3D.new()
		light.name = "Light"
		light.position = Vector3(0, -0.25, 0)
		light.light_color = PANEL_LIGHT_COLOR
		light.light_energy = PANEL_LIGHT_ENERGY
		light.omni_range = PANEL_LIGHT_RANGE
		light.shadow_enabled = false
		light.set_meta("diffuser", diffuser)
		light.set_meta("diffuser_energy", PANEL_EMISSION)
		panel.add_child(light)


# --- seating ----------------------------------------------------------------------------------

func _build_seating(group: Node3D) -> void:
	var fabric := Color("5b3f4a")
	var cushion := Color("6e4d59")
	var leg := Color("2a2624")
	var sofa := Node3D.new()
	sofa.name = "Sofa"
	sofa.position = SOFA_AT
	sofa.rotation.y = LEFT # faces +X (into the room)
	group.add_child(sofa)
	# Local frame: +Z = front, X = along the length.
	var length := SOFA_SIZE.z
	var depth := SOFA_SIZE.x
	_box(sofa, "Base", Vector3(length, 0.28, depth), Vector3(0, 0.2, 0), fabric)
	_box(sofa, "Back", Vector3(length, 0.5, 0.18), Vector3(0, 0.6, -depth * 0.5 + 0.09), fabric)
	_box(sofa, "ArmLeft", Vector3(0.14, 0.26, depth), Vector3(-length * 0.5 + 0.07, 0.47, 0), fabric)
	_box(sofa, "ArmRight", Vector3(0.14, 0.26, depth), Vector3(length * 0.5 - 0.07, 0.47, 0), fabric)
	var cushion_width := (length - 0.28) / 3.0
	for i in 3:
		var x := -length * 0.5 + 0.14 + cushion_width * (i + 0.5)
		_box(sofa, "Cushion%d" % (i + 1), Vector3(cushion_width - 0.03, 0.1, depth - 0.24),
			Vector3(x, 0.39, 0.07), cushion)
	for i in CORNERS.size():
		var corner: Vector2 = CORNERS[i]
		_box(sofa, "Leg%d" % (i + 1), Vector3(0.05, 0.06, 0.05),
			Vector3(corner.x * (length * 0.5 - 0.08), 0.03, corner.y * (depth * 0.5 - 0.08)), leg)

	var table := Node3D.new()
	table.name = "CoffeeTable"
	table.position = TABLE_AT
	group.add_child(table)
	_box(table, "Top", Vector3(TABLE_SIZE.x, 0.04, TABLE_SIZE.z), Vector3(0, TABLE_SIZE.y - 0.02, 0),
		Color("8a5a3b"))
	for i in CORNERS.size():
		var corner: Vector2 = CORNERS[i]
		_box(table, "Leg%d" % (i + 1), Vector3(0.035, TABLE_SIZE.y - 0.04, 0.035),
			Vector3(corner.x * (TABLE_SIZE.x * 0.5 - 0.04), (TABLE_SIZE.y - 0.04) * 0.5,
				corner.y * (TABLE_SIZE.z * 0.5 - 0.04)), leg)
	var table_plant := _plant(table, "TablePlant", 0.3, 0.07)
	table_plant.position.y = TABLE_SIZE.y

	for entry: Dictionary in CHAIRS:
		var chair := Node3D.new()
		chair.name = entry["name"]
		chair.position = entry["at"]
		chair.rotation.y = entry["yaw"]
		group.add_child(chair)
		_box(chair, "Seat", Vector3(0.6, 0.12, 0.56), Vector3(0, 0.44, 0), fabric)
		_box(chair, "SeatCushion", Vector3(0.54, 0.06, 0.48), Vector3(0, 0.53, 0.02), cushion)
		_box(chair, "Back", Vector3(0.6, 0.5, 0.1), Vector3(0, 0.75, -0.25), fabric)
		_box(chair, "ArmLeft", Vector3(0.08, 0.18, 0.5), Vector3(-0.29, 0.59, 0), fabric)
		_box(chair, "ArmRight", Vector3(0.08, 0.18, 0.5), Vector3(0.29, 0.59, 0), fabric)
		for i in CORNERS.size():
			var corner: Vector2 = CORNERS[i]
			_box(chair, "Leg%d" % (i + 1), Vector3(0.04, 0.38, 0.04),
				Vector3(corner.x * 0.25, 0.19, corner.y * 0.23), leg)


# --- plants -----------------------------------------------------------------------------------

func _build_plants(group: Node3D) -> void:
	for entry: Dictionary in PLANTS:
		var plant := _plant(group, entry["name"], entry["height"], 0.2)
		plant.position = entry["at"]


## Pot + stem + stacked leaf clumps. Returns the root (origin at the pot's base).
func _plant(parent: Node3D, plant_name: String, height: float, pot_radius: float) -> Node3D:
	var root := Node3D.new()
	root.name = plant_name
	parent.add_child(root)
	var pot_height := clampf(height * 0.32, 0.1, 0.42)
	var pot := CylinderMesh.new()
	pot.top_radius = pot_radius
	pot.bottom_radius = pot_radius * 0.78
	pot.height = pot_height
	pot.radial_segments = 10
	pot.rings = 1
	var pot_node := _mesh(root, "Pot", pot, Vector3(0, pot_height * 0.5, 0), Color("9c5a3c"))
	pot_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(root, "Soil", Vector3(pot_radius * 1.4, 0.02, pot_radius * 1.4),
		Vector3(0, pot_height - 0.01, 0), Color("2e2218"))
	var foliage_height := height - pot_height
	_box(root, "Stem", Vector3(0.03, foliage_height * 0.7, 0.03),
		Vector3(0, pot_height + foliage_height * 0.35, 0), Color("4a3a22"))
	var greens := [Color("2f6b3a"), Color("3d7f45"), Color("285c33")]
	var clumps := 3 if height > 0.6 else 1
	for i in clumps:
		var leaves := SphereMesh.new()
		var spread := pot_radius * (2.1 - i * 0.35)
		leaves.radius = spread
		leaves.height = spread * 1.3
		leaves.radial_segments = 8
		leaves.rings = 4
		var y := pot_height + foliage_height * (0.45 + 0.25 * i)
		if clumps == 1:
			y = pot_height + foliage_height * 0.55
		var green: Color = greens[i % greens.size()]
		var clump := _mesh(root, "Leaves%d" % (i + 1), leaves, Vector3(0, y, 0), green)
		clump.rotation.y = i * 0.9
		clump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


# --- posters ----------------------------------------------------------------------------------

func _build_posters(group: Node3D) -> void:
	for entry: Dictionary in POSTERS:
		var poster := Node3D.new()
		poster.name = entry["name"]
		poster.position = entry["at"]
		poster.rotation.y = entry["yaw"]
		group.add_child(poster)
		var size: Vector2 = entry["size"]
		var paper := _box(poster, "Paper", Vector3(size.x, size.y, 0.006), Vector3.ZERO, entry["paper"])
		paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Tape at the top corners.
		for side: float in [-1.0, 1.0]:
			var tape := _box(poster, "TapeLeft" if side < 0.0 else "TapeRight", Vector3(0.08, 0.03, 0.008),
				Vector3(side * (size.x * 0.5 - 0.05), size.y * 0.5 - 0.02, 0.002), Color("e6e0c8"))
			tape.rotation.z = side * -0.5
		var kind: String = entry.get("kind", "")
		var text_area := Vector2(size.x - 0.1, size.y * (0.5 if kind != "" else 0.85))
		var text_center := Vector3(0, size.y * (0.2 if kind != "" else 0.0), 0.006)
		_label(poster, "Text", entry["text"], text_center, text_area, INK)
		match kind:
			"incidents":
				_incidents_counter(poster, size)
			"smile":
				_smiley(poster, size)
			"employee":
				_redacted_employee(poster, size)


func _label(parent: Node3D, label_name: String, key: String, at: Vector3, area: Vector2,
		color: Color, font_size: int = 40) -> Label3D:
	var label := Label3D.new()
	label.name = label_name
	label.text = key # translated by Label3D (auto translate) with strings.csv
	label.font = FONT
	label.font_size = font_size
	label.pixel_size = 0.0024
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.width = area.x / label.pixel_size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = at
	parent.add_child(label)
	return label


## Printed number struck through in red and "0" rewritten by hand.
func _incidents_counter(poster: Node3D, size: Vector2) -> void:
	var y := -size.y * 0.2
	var old := _label(poster, "OldCount", "", Vector3(-0.12, y, 0.006), Vector2(0.3, 0.2), INK, 96)
	old.text = "37"
	old.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var strike := _box(poster, "Strike", Vector3(0.24, 0.025, 0.004), Vector3(-0.12, y, 0.01), RED_INK)
	strike.rotation.z = 0.35
	var zero := _label(poster, "NewCount", "", Vector3(0.17, y - 0.02, 0.012), Vector2(0.2, 0.2),
		RED_INK, 110)
	zero.text = "0"
	zero.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	zero.rotation.z = -0.12


## Paper smiley face drawn with flat shapes.
func _smiley(poster: Node3D, size: Vector2) -> void:
	var face := CylinderMesh.new()
	face.top_radius = 0.12
	face.bottom_radius = 0.12
	face.height = 0.004
	face.radial_segments = 16
	face.rings = 1
	var center := Vector3(0, -size.y * 0.2, 0.006)
	var disc := _mesh(poster, "Face", face, center, Color("f2b632"))
	disc.rotation.x = PI * 0.5
	for side: float in [-1.0, 1.0]:
		_box(poster, "EyeLeft" if side < 0.0 else "EyeRight", Vector3(0.025, 0.04, 0.004),
			center + Vector3(side * 0.045, 0.035, 0.004), INK)
	_box(poster, "MouthBottom", Vector3(0.1, 0.02, 0.004), center + Vector3(0, -0.055, 0.004), INK)
	for side: float in [-1.0, 1.0]:
		var corner := _box(poster, "MouthLeft" if side < 0.0 else "MouthRight",
			Vector3(0.04, 0.02, 0.004),
			center + Vector3(side * 0.06, -0.04, 0.004), INK)
		corner.rotation.z = side * 0.7


## Blank photo frame and a black bar where the name should be.
func _redacted_employee(poster: Node3D, size: Vector2) -> void:
	_box(poster, "Photo", Vector3(0.2, 0.22, 0.004), Vector3(0, -size.y * 0.12, 0.006),
		Color("8c8f96"))
	_box(poster, "NameBar", Vector3(0.32, 0.05, 0.004), Vector3(0, -size.y * 0.37, 0.006), INK)


# --- helpers ----------------------------------------------------------------------------------

func _box(
		parent: Node3D, node_name: String, size: Vector3, at: Vector3, color: Color
) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, node_name, mesh, at, color)


func _mesh(
		parent: Node3D, node_name: String, mesh: Mesh, at: Vector3, color: Color
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh
	node.position = at
	node.material_override = _material(color)
	parent.add_child(node)
	return node


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		_materials[color] = mat
	return _materials[color]
