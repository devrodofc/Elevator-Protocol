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
## Each panel light also stands in for the old, fixtureless CeilingLight (removed when the panels
## exist): energy and range were raised so the counter and the room keep about the same light.
const PANEL_LIGHT_ENERGY := 2.3
const PANEL_LIGHT_RANGE := 10.0
const PANEL_EMISSION := 0.9
## Bare ceiling lights of the base room that the panels replace (Days 1–5; not the Prologue).
const LEGACY_CEILING_LIGHTS: Array[String] = ["CeilingLight", "RearLight"]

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
## The right wall is all elevator frames (their trims stand 0.25 m proud and hide anything between
## them from the reception camera), so every poster hangs on the back wall's piers.
const BACK := 0.0
const LEFT := PI * 0.5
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
	{"name": "PosterNoIncidents", "at": Vector3(5.85, 1.8, -10.885), "yaw": BACK,
		"size": Vector2(0.7, 0.6), "paper": Color("f1f1e6"),
		"text": "Dias sem acidentes:", "kind": "incidents"},
	{"name": "PosterSmile", "at": Vector3(6.8, 1.75, -10.885), "yaw": BACK,
		"size": Vector2(0.55, 0.7), "paper": Color("fff3a0"),
		"text": "Sorria, você está sendo filmado! :)", "kind": "smile"},
	{"name": "PosterEmployee", "at": Vector3(0.0, 1.75, -10.885), "yaw": BACK,
		"size": Vector2(0.55, 0.7), "paper": Color("c9d6f2"),
		"text": "Funcionário do mês:", "kind": "employee"},
	{"name": "PosterAskMarta", "at": Vector3(-5.65, 1.8, -10.885), "yaw": BACK,
		"size": Vector2(0.5, 0.66), "paper": Color("d7c4f0"),
		"text": "Dúvidas? Pergunte à Srta. Marta. Ela sabe de tudo."},
]
## Poster layout (metres, poster-local, x right / y up). The paper has a margin; a poster with a
## graphic reserves a separate strip at its foot (ART_HEIGHT) so text and graphic never overlap.
## The text size is the largest font that fits its zone with whole words only.
const PIXEL_SIZE := 0.0024
const PAPER_MARGIN := 0.04
const ZONE_GAP := 0.02
const MAX_FONT := 40
const MIN_FONT := 12
const ART_HEIGHT := {"smile": 0.26, "employee": 0.3, "incidents": 0.2}
## Non-breaking space: keeps a closing mark with its word and "Srta."/"Ms." with the name.
const NBSP := "\u00A0"
## Paper glows a little (emission = its own colour) so it reads in the dark without turning neon.
const PAPER_GLOW := 0.35
const INK := Color("1d1b22")
const CORNERS: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
const RED_INK := Color("b3202a")

## Ceiling LED panels and their lights. With them on, the base room's fixtureless CeilingLight is
## removed (the panels replace it).
@export var panels_enabled: bool = true
## Energy of each panel light. Day 5 sets a lower value: its old lights were never dimmed by the
## horror director (no 0.7 factor), so it needs less to stay as dark as before.
@export var panel_energy: float = PANEL_LIGHT_ENERGY
@export var panel_range: float = PANEL_LIGHT_RANGE

var _materials: Dictionary = {}
var _papers: Dictionary = {}


func _ready() -> void:
	if panels_enabled:
		_build_lights(get_node("Lights"))
		_remove_legacy_ceiling_lights()
	_build_seating(get_node("Seating"))
	_build_plants(get_node("Plants"))
	_build_posters(get_node("Posters"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refit_posters()


## Lights the horror director should drive (flicker, blackout). Each has meta "diffuser"
## (the panel's emissive material) and "diffuser_energy".
func panel_lights() -> Array[Light3D]:
	var found: Array[Light3D] = []
	for node in get_node("Lights").find_children("*", "Light3D", true, false):
		found.append(node as Light3D)
	return found


# --- lights -----------------------------------------------------------------------------------

## The base scene (reception.tscn, also the Prologue lobby) has two bare OmniLight3Ds high in the
## middle of the ceiling, with no fixture: CeilingLight and RearLight (the latter lit up first in the
## opening, a flare above the room's centre line). Scenes with the panels drop both; queue_free keeps the Prologue,
## which does not use Decor, as it was. The horror director skips nodes queued for deletion.
func _remove_legacy_ceiling_lights() -> void:
	for legacy_name in LEGACY_CEILING_LIGHTS:
		var legacy := get_parent().get_node_or_null(legacy_name)
		if legacy:
			legacy.queue_free()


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
		light.light_energy = panel_energy
		light.omni_range = panel_range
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
		var kind: String = entry.get("kind", "")
		var zones := poster_zones(size, kind)
		var paper := _mesh(poster, "Paper", _paper_box(size), Vector3.ZERO, entry["paper"])
		paper.material_override = _paper_material(entry["paper"])
		paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Tape at the top corners.
		for side: float in [-1.0, 1.0]:
			var tape := _box(poster, "TapeLeft" if side < 0.0 else "TapeRight", Vector3(0.08, 0.03, 0.008),
				Vector3(side * (size.x * 0.5 - 0.05), size.y * 0.5 - 0.02, 0.002), Color("e6e0c8"))
			tape.rotation.z = side * -0.5
		var text_zone: Rect2 = zones["text"]
		var label := _label(poster, "Text", entry["text"], Vector3(text_zone.get_center().x,
			text_zone.get_center().y, 0.006), text_zone.size, INK)
		label.set_meta("key", entry["text"])
		label.set_meta("zone", text_zone)
		var art: Rect2 = zones["art"]
		match kind:
			"incidents":
				_incidents_counter(poster, art)
			"smile":
				_smiley(poster, art)
			"employee":
				_redacted_employee(poster, art)
	refit_posters()


## Text zone and graphic zone ("art", empty when the poster has none) in poster-local metres.
func poster_zones(size: Vector2, kind: String) -> Dictionary:
	var inner := Rect2(
		-size * 0.5 + Vector2.ONE * PAPER_MARGIN, size - Vector2.ONE * 2.0 * PAPER_MARGIN
	)
	var art_height: float = ART_HEIGHT.get(kind, 0.0)
	if art_height == 0.0:
		return {"text": inner, "art": Rect2()}
	var art := Rect2(inner.position, Vector2(inner.size.x, art_height))
	var text := Rect2(inner.position + Vector2(0.0, art_height + ZONE_GAP),
		Vector2(inner.size.x, inner.size.y - art_height - ZONE_GAP))
	return {"text": text, "art": art}


## Re-translate every poster text and pick the largest font that fits its zone (runs on locale
## change: the English texts are longer in some posters).
func refit_posters() -> void:
	for poster in get_node("Posters").get_children():
		var label := poster.get_node_or_null("Text") as Label3D
		if label == null:
			continue
		var zone: Rect2 = label.get_meta("zone")
		label.text = poster_display_text(label.get_meta("key"))
		label.font_size = fit_font_size(label.text, zone.size)
		label.width = zone.size.x / PIXEL_SIZE


## Translated text with non-breaking spaces before closing marks and after "Srta."/"Ms.".
func poster_display_text(key: String) -> String:
	var text := tr(key)
	var tail := RegEx.create_from_string("\\s+([^\\s\\p{L}\\p{N}]+)$")
	text = tail.sub(text, NBSP + "$1")
	var title := RegEx.create_from_string("\\b(Srta\\.|Ms\\.)\\s+")
	return title.sub(text, "$1" + NBSP, true)


func fit_font_size(text: String, area: Vector2) -> int:
	for font_size in range(MAX_FONT, MIN_FONT, -1):
		if poster_text_fits(text, font_size, area):
			return font_size
	return MIN_FONT


## Whole words only (no word wider than the zone), total height inside the zone, and no line
## made only of punctuation.
func poster_text_fits(text: String, font_size: int, area: Vector2) -> bool:
	for word in text.split(" ", false):
		if FONT.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * PIXEL_SIZE > area.x:
			return false
	var paragraph := TextParagraph.new()
	paragraph.width = area.x / PIXEL_SIZE
	paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY
	paragraph.add_string(text, FONT, font_size)
	if paragraph.get_size().y * PIXEL_SIZE > area.y:
		return false
	for line in paragraph.get_line_count():
		var span := paragraph.get_line_range(line)
		var content := text.substr(span.x, span.y - span.x).strip_edges()
		if content.length() > 0 and RegEx.create_from_string("^[^\\p{L}\\p{N}]+$").search(content):
			return false
	return true


func _label(parent: Node3D, label_name: String, key: String, at: Vector3, area: Vector2,
		color: Color, font_size: int = 40) -> Label3D:
	var label := Label3D.new()
	label.name = label_name
	label.text = key
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # refit_posters() translates
	label.font = FONT
	label.font_size = font_size
	label.pixel_size = PIXEL_SIZE
	label.modulate = color
	label.outline_size = 0
	label.shaded = false # ink stays dark ink whatever the room light
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.width = area.x / PIXEL_SIZE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = at
	parent.add_child(label)
	return label


## Printed number struck through in red and "0" rewritten by hand, inside the graphic strip.
func _incidents_counter(poster: Node3D, art: Rect2) -> void:
	var center := art.get_center()
	var old := _label(poster, "OldCount", "", Vector3(center.x - 0.12, center.y, 0.006),
		Vector2(0.3, art.size.y), INK, 52)
	old.text = "37"
	var strike := _box(poster, "Strike", Vector3(0.2, 0.02, 0.004),
		Vector3(center.x - 0.12, center.y, 0.01), RED_INK)
	strike.rotation.z = 0.35
	var zero := _label(poster, "NewCount", "", Vector3(center.x + 0.14, center.y - 0.01, 0.012),
		Vector2(0.2, art.size.y), RED_INK, 56)
	zero.text = "0"
	zero.rotation.z = -0.12


## Paper smiley face drawn with flat shapes, centred in the graphic strip.
func _smiley(poster: Node3D, art: Rect2) -> void:
	var radius := minf(0.12, minf(art.size.x, art.size.y) * 0.5)
	var scale := radius / 0.12
	var face := CylinderMesh.new()
	face.top_radius = radius
	face.bottom_radius = radius
	face.height = 0.004
	face.radial_segments = 16
	face.rings = 1
	var middle := art.get_center()
	var center := Vector3(middle.x, middle.y, 0.006)
	var disc := _mesh(poster, "Face", face, center, Color("f2b632"))
	disc.rotation.x = PI * 0.5
	for side: float in [-1.0, 1.0]:
		_box(poster, "EyeLeft" if side < 0.0 else "EyeRight", Vector3(0.025, 0.04, 0.004) * scale,
			center + Vector3(side * 0.045, 0.035, 0.004) * scale, INK)
	_box(poster, "MouthBottom", Vector3(0.1, 0.02, 0.004) * scale,
		center + Vector3(0, -0.055, 0.004) * scale, INK)
	for side: float in [-1.0, 1.0]:
		var corner := _box(poster, "MouthLeft" if side < 0.0 else "MouthRight",
			Vector3(0.04, 0.02, 0.004) * scale, center + Vector3(side * 0.06, -0.04, 0.004) * scale, INK)
		corner.rotation.z = side * 0.7


## Blank photo frame above a black bar that takes the place of the name (its own row).
func _redacted_employee(poster: Node3D, art: Rect2) -> void:
	var bar_height := 0.06
	var bar_width := minf(0.34, art.size.x)
	_box(poster, "NameBar", Vector3(bar_width, bar_height, 0.004),
		Vector3(art.get_center().x, art.position.y + bar_height * 0.5, 0.006), INK)
	var photo_zone_y := art.position.y + bar_height + ZONE_GAP
	var photo_height := art.end.y - photo_zone_y
	var photo := Vector2(minf(0.2, photo_height), photo_height)
	_box(poster, "Photo", Vector3(photo.x, photo.y, 0.004),
		Vector3(art.get_center().x, photo_zone_y + photo_height * 0.5, 0.006), Color("8c8f96"))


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


func _paper_box(size: Vector2) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, 0.006)
	return mesh


func _paper_material(color: Color) -> StandardMaterial3D:
	if not _papers.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = PAPER_GLOW
		_papers[color] = mat
	return _papers[color]


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 1.0
		_materials[color] = mat
	return _materials[color]
