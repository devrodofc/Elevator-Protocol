extends RefCounted
## Look da tela inicial no exterior do prólogo: luz-chave, luz ambiente, janelas acesas e
## pós-processamento. Os valores são cópias de menu_urban_blockout.tscn e urban_window_lights.gd
## (prologue_test.gd confere os da cena). Névoa e nuvens continuam as de prologue_world.gd.
## `apply(amount)` recebe o mesmo peso da entrada no saguão: 0 é o menu, 1 é o jogo, sem resíduo.
## O menu não usa glow, SSAO, SSIL nem tonemap. A sombra da luz-chave dele fica desligada aqui por
## custo: cerca de +4 ms/quadro na Radeon 610M (+3 ms com um split a 45 m).

const POST_SHADER = preload("res://src/gameplay/prologue/prologue_post.gdshader")
const LIGHT_LAYER := 2

const AMBIENT_COLOR := Color(0.77, 0.83, 0.9)
const AMBIENT_ENERGY := 0.51
const KEY_COLOR := Color(1, 0.94, 0.86)
const KEY_ENERGY := 0.87
## Orientação da OvercastKey do menu, girada com o prédio da empresa (-90° em Y na cidade).
const KEY_ROTATION_DEG := Vector3(-38.0, -127.0, 0.0)

## urban_window_lights.gd: amber, warm_white, near_emission e side_emission. Por material de origem.
const WINDOW_AMBER := Color("#E0B07D")
const WINDOW_WARM_WHITE := Color("#F0D1A8")
const WINDOW_EMISSION := {"WarmThickGlass": 0.58, "WarmGlass": 0.52}

var key: DirectionalLight3D
var post: ShaderMaterial

var _view: CanvasItem
var _room_post: ShaderMaterial
var _street_light: DirectionalLight3D
var _street_light_energy: float


func _init(
	parent: Node3D, city: Node3D, exterior: Node3D, view: CanvasItem, room_post: ShaderMaterial
) -> void:
	_view = view
	_room_post = room_post
	post = ShaderMaterial.new()
	post.shader = POST_SHADER
	post.set_shader_parameter(&"room_vignette", room_post.get_shader_parameter(&"vignette"))
	post.set_shader_parameter(&"room_grain", room_post.get_shader_parameter(&"grain"))
	# A luz do exterior da recepção volta, com a energia original, à medida que se entra.
	_street_light = exterior.get_node("Street/StreetLight")
	_street_light_energy = _street_light.light_energy

	key = DirectionalLight3D.new()
	key.name = "MenuKey"
	key.rotation_degrees = KEY_ROTATION_DEG
	key.light_color = KEY_COLOR
	key.light_energy = KEY_ENERGY
	key.light_cull_mask = LIGHT_LAYER
	key.shadow_enabled = false
	parent.add_child(key)
	_dress_city(city)


func apply(amount: float) -> void:
	var street := 1.0 - clampf(amount, 0.0, 1.0)
	key.visible = street > 0.0
	key.light_energy = KEY_ENERGY * street
	_street_light.visible = street < 1.0
	_street_light.light_energy = _street_light_energy * (1.0 - street)
	if street > 0.0:
		post.set_shader_parameter(&"street", street)
		_view.material = post
	else:
		_view.material = _room_post


## Troca o material das janelas acesas por uma cópia com a cor e a emissão do menu. Os materiais de origem não são alterados.
static func _dress_city(city: Node3D) -> void:
	var copies := {}
	for part: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
		var mesh := part.mesh as ArrayMesh
		if mesh == null:
			continue
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface) as StandardMaterial3D
			if material == null or not WINDOW_EMISSION.has(material.resource_name):
				continue
			if not copies.has(material):
				var copy := material.duplicate() as StandardMaterial3D
				var glow := WINDOW_AMBER.lerp(WINDOW_WARM_WHITE, 0.5)
				copy.albedo_color = glow * 0.45
				copy.emission = glow
				copy.emission_energy_multiplier = WINDOW_EMISSION[material.resource_name]
				copies[material] = copy
			mesh.surface_set_material(surface, copies[material])
