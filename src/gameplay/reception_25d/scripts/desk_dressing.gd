extends Node
## Furnishes the counter and adds the tutorial highlight to its interactive objects.

const ART := "res://src/gameplay/hud/assets/"
const FONT = preload("res://assets/fonts/pixeloid_sans.ttf")
## Counter height in the game (the experimental room uses 1.15 m): lower, so the visitors' chibi
## bodies show above it and the player looks down at the work surface.
const DESK_TOP: float = 0.93
## Monitor layers along its local z, 3.5 mm apart: glass face at 0.130, then the camera image, then the text.
const MONITOR_FEED_Z: float = 0.1335
const MONITOR_TEXT_Z: float = 0.137
const MONITOR_GLASS_SIZE := Vector2(0.504, 0.3)
const MONITOR_GLASS_CENTER := Vector2(0.0, 0.31)

var presentation: Node2D
var desk: Node
var lamp: SpotLight3D
var lamp_bulb: MeshInstance3D
var monitor_label: Label3D
var monitor_sub: Label3D
var monitor_screen: MeshInstance3D
var _textures: Dictionary = {}
## [color, emission] -> material shared by every _box of that look.
var _box_materials: Dictionary = {}
## Interactable -> {kind, mats: Array[StandardMaterial3D]}
var _skins: Dictionary = {}
var _highlight: String = ""
var _highlight_t: float = 0.0


func dress(owner_scene: Node2D, service: Node) -> void:
	presentation = owner_scene
	desk = service
	var room: Node3D = presentation.get_node("RoomViewport/Room")
	var anchors: Node3D = room.get_node("ReceptionDesk/ServiceObjects")
	_dress_counter(room)
	_skins[desk.clipboard] = {"kind": "clipboard", "mats": desk.clipboard._materials}
	_skins[desk.book] = {"kind": "book", "mats": desk.book._materials}
	desk.status.hide()
	_build_lamp(room)
	_build_monitor(room)


## `unique` keeps the material out of the shared cache, for surfaces recolored at runtime.
func _box(
	parent: Node3D, size: Vector3, at: Vector3, color: Color, emission: float = 0.0,
	unique: bool = false
) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	if unique:
		node.material_override = _new_box_material(color, emission)
	else:
		var key: Array = [color, emission]
		if not _box_materials.has(key):
			_box_materials[key] = _new_box_material(color, emission)
		node.material_override = _box_materials[key]
	parent.add_child(node)
	return node


func _new_box_material(color: Color, emission: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat


func _atlas(path: String, rect: Rect2) -> Texture2D:
	var key := path + str(rect)
	if _textures.has(key):
		return _textures[key]
	var image: Image = (load(ART + path) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var region := image.get_region(Rect2i(rect))
	region.generate_mipmaps()
	var texture := ImageTexture.create_from_image(region)
	_textures[key] = texture
	return texture


## Tutorial: pulses one object red ("book", "clipboard", "panel"); "" clears.
func highlight(kind: String) -> void:
	_highlight = kind
	_highlight_t = 0.0


func _process(delta: float) -> void:
	_highlight_t += delta
	var pulse := 0.5 + 0.5 * sin(_highlight_t * 6.0)
	desk.panel_highlight = 0.25 + 0.6 * pulse if _highlight == "panel" else 0.0
	for body in _skins:
		if not is_instance_valid(body):
			continue
		var skin: Dictionary = _skins[body]
		var highlighted: bool = _highlight == skin["kind"]
		var glow := 0.55 if body.hovered or body.selected else 0.0
		if highlighted:
			glow = maxf(glow, 0.25 + 0.6 * pulse)
		var energy := 0.35 + glow * 0.25
		if skin["kind"] == "clipboard" and highlighted:
			energy = glow * 0.25
		for mat: StandardMaterial3D in skin["mats"]:
			_set_emission(mat, Color(1.0, 0.25, 0.2) if highlighted else mat.albedo_color, energy)


## Writes only what differs. Compares against the material itself, because the interactable's hover
## writes to these too; the energy is stored as a 32-bit float, hence is_equal_approx.
func _set_emission(mat: StandardMaterial3D, color: Color, energy: float) -> void:
	if not mat.emission_enabled:
		mat.emission_enabled = true
	if mat.emission != color:
		mat.emission = color
	if not is_equal_approx(mat.emission_energy_multiplier, energy):
		mat.emission_energy_multiplier = energy


func _dress_counter(room: Node3D) -> void:
	# Only the inside of the HUD desk picture: its outline would repeat as stripes on the counter.
	var wood := _atlas("main_hud/mesa.png", Rect2(260, 90, 2100, 480))
	var top: MeshInstance3D = room.get_node("ReceptionDesk/Countertop")
	top.position.y = DESK_TOP - 0.075
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = wood
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.35, 0.35, 0.35)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.roughness = 0.55
	top.material_override = mat
	var body: MeshInstance3D = room.get_node("ReceptionDesk/Desk")
	body.scale.y = (DESK_TOP - 0.15) / 1.0
	body.position.y = (DESK_TOP - 0.15) * 0.5
	var dark := mat.duplicate() as StandardMaterial3D
	dark.albedo_color = Color(0.42, 0.3, 0.24)
	body.material_override = dark
	# Receptionist's work surface, from the counter to the player: fills the lower part of the view.
	var work := MeshInstance3D.new()
	var work_mesh := BoxMesh.new()
	work_mesh.size = Vector3(4.4, 0.15, 1.5)
	work.mesh = work_mesh
	work.position = Vector3(0, DESK_TOP - 0.075, 1.9)
	work.material_override = mat
	room.get_node("ReceptionDesk").add_child(work)
	# Front edge of the counter: a darker strip where the visitor side begins.
	_box(room.get_node("ReceptionDesk"), Vector3(4.4, 0.012, 0.05), Vector3(0, DESK_TOP + 0.006, 0.08), Color("4a2e1d"))


func _build_lamp(room: Node3D) -> void:
	var desk_node: Node3D = room.get_node("ReceptionDesk")
	# Banker's lamp at the back-left corner of the work surface, shade over the papers.
	var base := Vector3(-1.7, DESK_TOP + 0.005, 0.75)
	var lamp_root := Node3D.new()
	lamp_root.position = base
	lamp_root.rotation.y = deg_to_rad(-25)
	desk_node.add_child(lamp_root)
	_box(lamp_root, Vector3(0.2, 0.03, 0.16), Vector3(0, 0.015, 0), Color("2a2622"))
	_box(lamp_root, Vector3(0.025, 0.34, 0.025), Vector3(0, 0.2, 0), Color("b59a5a"))
	_box(lamp_root, Vector3(0.42, 0.09, 0.15), Vector3(0.12, 0.4, 0.05), Color("1f4d34"))
	lamp_bulb = _box(lamp_root, Vector3(0.36, 0.015, 0.1), Vector3(0.12, 0.35, 0.05), Color(1.0, 0.86, 0.6), 3.0)
	lamp = SpotLight3D.new()
	lamp.name = "DeskLamp"
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 0.75
	lamp.spot_range = 3.6
	lamp.spot_attenuation = 1.3
	lamp.spot_angle = 76.0
	lamp.spot_angle_attenuation = 0.6
	lamp.shadow_enabled = true
	lamp.shadow_bias = 0.06
	lamp.shadow_normal_bias = 1.0
	# Tilted from straight down towards the papers on the player's right.
	lamp.position = Vector3(-1.45, DESK_TOP + 0.85, 0.7)
	lamp.rotation = Vector3(deg_to_rad(-72), deg_to_rad(-70), 0)
	desk_node.add_child(lamp)
	# Soft fill from behind the player so the visitor's face reads.
	var fill := OmniLight3D.new()
	fill.name = "FaceFill"
	fill.light_color = Color(0.85, 0.88, 1.0)
	fill.light_energy = 0.55
	fill.omni_range = 6.0
	fill.position = Vector3(0.4, 2.1, 1.0)
	desk_node.add_child(fill)


## A small CRT-like monitor at the left corner: shift clock and system messages (the director writes).
func _build_monitor(room: Node3D) -> void:
	var anchor: Node3D = room.get_node("ReceptionDesk/ServiceObjects/MonitorRest")
	var holder := Node3D.new()
	anchor.add_child(holder)
	_box(holder, Vector3(0.12, 0.08, 0.12), Vector3(0, 0.04, 0), Color("22282b"))
	_box(holder, Vector3(0.6, 0.38, 0.32), Vector3(0, 0.3, -0.04), Color("30383c"))
	monitor_screen = _box(
		holder, Vector3(MONITOR_GLASS_SIZE.x, MONITOR_GLASS_SIZE.y, 0.01),
		Vector3(MONITOR_GLASS_CENTER.x, MONITOR_GLASS_CENTER.y, 0.125), Color(0.05, 0.16, 0.1), 0.8, true
	)
	monitor_label = _screen_label(holder, Vector3(0, 0.37, MONITOR_TEXT_Z), 30)
	monitor_sub = _screen_label(holder, Vector3(0, 0.25, MONITOR_TEXT_Z), 16)


func _screen_label(holder: Node3D, at: Vector3, size: int) -> Label3D:
	var label := Label3D.new()
	label.font = FONT
	label.font_size = size
	label.pixel_size = 0.0026
	label.modulate = Color(0.45, 1.0, 0.6)
	label.outline_size = 0
	label.shaded = false
	label.position = at
	label.width = 176
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	holder.add_child(label)
	return label


func set_monitor(text: String, sub: String = "", color: Color = Color(0.45, 1.0, 0.6)) -> void:
	if monitor_label == null:
		return
	_fit_monitor_text(monitor_label, tr(text), 30)
	_fit_monitor_text(monitor_sub, tr(sub).replace(" · ", "\n"), 16)
	monitor_label.modulate = color
	monitor_sub.modulate = color
	var screen := monitor_screen.material_override as StandardMaterial3D
	# Called every frame with the shift clock, almost always with the same color.
	var emission := color.darkened(0.82)
	if screen.emission != emission:
		screen.emission = emission
	var albedo := color.darkened(0.85)
	if screen.albedo_color != albedo:
		screen.albedo_color = albedo


## Fit complete lines, never split words or alter the source font resource.
func _fit_monitor_text(label: Label3D, text: String, maximum: int) -> void:
	label.text = text
	for size in range(maximum, 0, -1):
		var fits := true
		for line in text.split("\n"):
			if label.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > label.width:
				fits = false
		if fits:
			label.font_size = size
			return
