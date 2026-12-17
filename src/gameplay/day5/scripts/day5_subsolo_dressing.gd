extends Node3D
## D5-CENA (itens 6 e 7): acabamento do Subsolo gerado por script, sem arte nova nem colisão (tudo
## rente às paredes, ao chão ou ao teto: a rota e a perseguição não mudam). Coordenadas locais ao
## Subsolo, com a geometria alargada de day5.tscn: corredor inicial x −1,75…1,75 (z 0…14),
## corredor escuro z 11…14,5 (x até 14), sala x 14…25,5 × z 6,25…19,25 (pé-direito 3,5 m).
##   Luzes: cada OmniLight3D do Subsolo (menos a da cabine) ganha lâmpada pendurada; mais algumas
##   lâmpadas/lanternas fracas pontuais.
##   Acabamento: rodapés, tubulações no teto, portas fechadas, manchas de umidade e marcas de sangue
##   (manchas radiais vermelho-escuras sobrepostas, sem textura de arquivo).

## Paredes para os rodapés: início, fim (XZ) e a normal para dentro do espaço.
const WALLS: Array[Dictionary] = [
	{"from": Vector2(-1.75, 0.0), "to": Vector2(-1.75, 14.5), "normal": Vector2(1, 0)},
	{"from": Vector2(1.75, 0.0), "to": Vector2(1.75, 11.0), "normal": Vector2(-1, 0)},
	{"from": Vector2(-1.75, 0.0), "to": Vector2(-0.7, 0.0), "normal": Vector2(0, 1)},
	{"from": Vector2(0.7, 0.0), "to": Vector2(1.75, 0.0), "normal": Vector2(0, 1)},
	{"from": Vector2(-1.75, 14.5), "to": Vector2(14.0, 14.5), "normal": Vector2(0, -1)},
	{"from": Vector2(1.75, 11.0), "to": Vector2(14.0, 11.0), "normal": Vector2(0, 1)},
	{"from": Vector2(14.0, 6.25), "to": Vector2(14.0, 11.0), "normal": Vector2(1, 0)},
	{"from": Vector2(14.0, 14.5), "to": Vector2(14.0, 19.25), "normal": Vector2(1, 0)},
	{"from": Vector2(25.5, 6.25), "to": Vector2(25.5, 19.25), "normal": Vector2(-1, 0)},
	{"from": Vector2(14.0, 6.25), "to": Vector2(25.5, 6.25), "normal": Vector2(0, 1)},
	{"from": Vector2(14.0, 19.25), "to": Vector2(25.5, 19.25), "normal": Vector2(0, -1)},
]
## Tubos: de, até (3D), raio.
const PIPES: Array[Dictionary] = [
	{"from": Vector3(1.4, 2.45, 0.3), "to": Vector3(1.4, 2.45, 14.2), "radius": 0.06},
	{"from": Vector3(-1.5, 2.5, 14.2), "to": Vector3(14.0, 2.5, 14.2), "radius": 0.06},
	{"from": Vector3(-1.5, 2.3, 14.3), "to": Vector3(14.0, 2.3, 14.3), "radius": 0.035},
	{"from": Vector3(14.0, 3.25, 18.95), "to": Vector3(25.5, 3.25, 18.95), "radius": 0.07},
	{"from": Vector3(25.25, 0.0, 18.95), "to": Vector3(25.25, 3.25, 18.95), "radius": 0.07},
	{"from": Vector3(14.0, 3.3, 6.55), "to": Vector3(25.5, 3.3, 6.55), "radius": 0.05},
]
## Portas fechadas (decorativas): centro no chão (XZ) e normal para fora da parede.
const DOORS: Array[Dictionary] = [
	{"at": Vector2(-1.75, 6.0), "normal": Vector2(1, 0)},
	{"at": Vector2(7.0, 14.5), "normal": Vector2(0, -1)},
	{"at": Vector2(22.0, 6.25), "normal": Vector2(0, 1)},
]
## Lâmpadas e lanternas fracas extras: posição, cor, energia e alcance.
const EXTRA_LIGHTS: Array[Dictionary] = [
	{"at": Vector3(-1.5, 1.9, 8.5), "color": Color(0.9, 0.7, 0.45), "energy": 0.25, "range": 3.0},
	{"at": Vector3(11.0, 2.0, 14.25), "color": Color(0.8, 0.4, 0.3), "energy": 0.2, "range": 3.0},
	{"at": Vector3(14.3, 2.2, 7.0), "color": Color(0.85, 0.6, 0.45), "energy": 0.25, "range": 3.0},
	{
		"at": Vector3(25.1, 0.35, 6.6),
		"color": Color(0.95, 0.65, 0.35),
		"energy": 0.35,
		"range": 3.5
	},
	{
		"at": Vector3(24.9, 2.4, 18.8),
		"color": Color(0.85, 0.55, 0.45),
		"energy": 0.25,
		"range": 3.0
	},
	# D5-CENA-2: lanterna tênue na parede do fundo, só para a pilha de peças ficar legível.
	{"at": Vector3(25.35, 1.3, 17.0), "color": Color(0.9, 0.6, 0.45), "energy": 0.4, "range": 2.4},
]
## Manchas de umidade: centro (3D), tamanho, normal (para fora da superfície).
const STAINS: Array[Dictionary] = [
	{"at": Vector3(0.6, 0.0, 4.5), "size": Vector2(1.4, 0.9), "normal": Vector3.UP},
	{"at": Vector3(-0.8, 0.0, 12.6), "size": Vector2(1.6, 1.1), "normal": Vector3.UP},
	{"at": Vector3(5.5, 0.0, 12.0), "size": Vector2(1.2, 0.8), "normal": Vector3.UP},
	{"at": Vector3(1.75, 1.6, 7.5), "size": Vector2(0.9, 1.8), "normal": Vector3.LEFT},
	{"at": Vector3(9.5, 1.7, 14.5), "size": Vector2(1.3, 1.5), "normal": Vector3.FORWARD},
	{"at": Vector3(18.0, 2.4, 19.25), "size": Vector2(2.0, 1.6), "normal": Vector3.FORWARD},
]
## Sangue: centro (3D), raio aproximado, normal e quantas manchas sobrepostas.
const BLOOD: Array[Dictionary] = [
	{"at": Vector3(20.6, 0.0, 12.8), "radius": 0.55, "normal": Vector3.UP, "blobs": 6},
	{"at": Vector3(19.1, 0.0, 18.4), "radius": 0.45, "normal": Vector3.UP, "blobs": 5},
	{"at": Vector3(24.7, 0.0, 10.4), "radius": 0.4, "normal": Vector3.UP, "blobs": 4},
	{"at": Vector3(23.4, 0.0, 11.0), "radius": 0.22, "normal": Vector3.UP, "blobs": 3},
	{"at": Vector3(22.3, 0.0, 11.6), "radius": 0.18, "normal": Vector3.UP, "blobs": 3},
	{"at": Vector3(21.4, 0.0, 12.1), "radius": 0.2, "normal": Vector3.UP, "blobs": 3},
	{"at": Vector3(25.5, 1.3, 13.5), "radius": 0.5, "normal": Vector3.LEFT, "blobs": 5},
	{"at": Vector3(16.5, 1.1, 19.25), "radius": 0.35, "normal": Vector3.FORWARD, "blobs": 4},
	{"at": Vector3(13.2, 0.0, 12.4), "radius": 0.25, "normal": Vector3.UP, "blobs": 3},
	{"at": Vector3(14.0, 1.0, 10.6), "radius": 0.2, "normal": Vector3.RIGHT, "blobs": 3},
]
const BLOOD_COLOR := Color(0.3, 0.02, 0.02, 0.9)
const STAIN_COLOR := Color(0.08, 0.07, 0.06, 0.5)

## Nós gerados, para testes e ajustes.
var bulbs: Array[MeshInstance3D] = []
var extra_lights: Array[OmniLight3D] = []
var blood_marks: Array[Node3D] = []

var _materials: Dictionary = {}
var _spot: GradientTexture2D


func _ready() -> void:
	_spot = _radial_spot()
	for node in get_parent().get_children():
		var light := node as OmniLight3D
		if light and light.name != "CabinLight":
			_hang_bulb(light.position, light.light_color)
	for entry in EXTRA_LIGHTS:
		_add_light(entry)
	for wall in WALLS:
		_baseboard(wall)
	for pipe in PIPES:
		_pipe(pipe["from"], pipe["to"], pipe["radius"])
	for door in DOORS:
		_door(door["at"], door["normal"])
	for stain in STAINS:
		_decal(&"Mancha", stain["at"], stain["size"], stain["normal"], STAIN_COLOR, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in BLOOD.size():
		_blood(BLOOD[i], rng, i)


func _material(key: String, color: Color, extra: Dictionary = {}) -> StandardMaterial3D:
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = extra.get("roughness", 1.0)
	material.metallic = extra.get("metallic", 0.0)
	if extra.has("emission"):
		material.emission_enabled = true
		material.emission = extra["emission"]
		material.emission_energy_multiplier = 2.0
	if extra.has("texture"):
		material.albedo_texture = extra["texture"]
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = material
	return material


func _mesh_at(mesh: Mesh, at: Vector3, node_name: StringName) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance, true)
	return instance


## Lâmpada pendurada do teto por um fio, no ponto da luz.
func _hang_bulb(at: Vector3, color: Color) -> void:
	var bulb := SphereMesh.new()
	bulb.radius = 0.06
	bulb.height = 0.12
	var glow := Color(color.r, color.g * 0.95, color.b * 0.85)
	bulb.material = _material("bulb_%s" % color.to_html(), glow, {"emission": glow})
	bulbs.append(_mesh_at(bulb, at, &"Lampada"))
	var ceiling: float = 3.5 if at.x > 14.0 else 2.7
	var length: float = maxf(ceiling - at.y - 0.06, 0.02)
	var cord := BoxMesh.new()
	cord.size = Vector3(0.012, length, 0.012)
	cord.material = _material("cord", Color(0.05, 0.05, 0.05))
	_mesh_at(cord, at + Vector3.UP * (0.06 + length * 0.5), &"Fio")


func _add_light(entry: Dictionary) -> void:
	var light := OmniLight3D.new()
	light.name = "LuzFraca"
	light.position = entry["at"]
	light.light_color = entry["color"]
	light.light_energy = entry["energy"]
	light.omni_range = entry["range"]
	light.omni_attenuation = 1.6
	add_child(light, true)
	extra_lights.append(light)
	var bulb := SphereMesh.new()
	bulb.radius = 0.05
	bulb.height = 0.1
	bulb.material = _material(
		"lantern_%s" % entry["color"].to_html(), entry["color"], {"emission": entry["color"]}
	)
	bulbs.append(_mesh_at(bulb, entry["at"], &"Lanterna"))


func _baseboard(wall: Dictionary) -> void:
	var from: Vector2 = wall["from"]
	var to: Vector2 = wall["to"]
	var normal: Vector2 = wall["normal"]
	var board := BoxMesh.new()
	var along_x: bool = absf(to.x - from.x) > absf(to.y - from.y)
	var length: float = from.distance_to(to)
	board.size = Vector3(length, 0.12, 0.03) if along_x else Vector3(0.03, 0.12, length)
	board.material = _material("baseboard", Color(0.16, 0.15, 0.14), {"roughness": 0.8})
	var mid: Vector2 = (from + to) * 0.5 + normal * 0.015
	_mesh_at(board, Vector3(mid.x, 0.06, mid.y), &"Rodape")


func _pipe(from: Vector3, to: Vector3, radius: float) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius
	tube.bottom_radius = radius
	tube.height = from.distance_to(to)
	tube.radial_segments = 8
	tube.material = _material("pipe", Color(0.3, 0.26, 0.22), {"metallic": 0.5, "roughness": 0.7})
	var instance := _mesh_at(tube, (from + to) * 0.5, &"Cano")
	instance.basis = _turn(Vector3.UP, (to - from).normalized())


func _door(at: Vector2, normal: Vector2) -> void:
	var across_x: bool = absf(normal.y) > 0.5
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 2.1, 0.05) if across_x else Vector3(0.05, 2.1, 1.0)
	slab.material = _material("door", Color(0.2, 0.22, 0.21), {"roughness": 0.9})
	var base := Vector3(at.x, 1.05, at.y) + Vector3(normal.x, 0.0, normal.y) * 0.025
	_mesh_at(slab, base, &"Porta")
	var frame := BoxMesh.new()
	frame.size = Vector3(1.2, 2.25, 0.03) if across_x else Vector3(0.03, 2.25, 1.2)
	frame.material = _material("frame", Color(0.12, 0.12, 0.11))
	_mesh_at(
		frame, Vector3(at.x, 1.125, at.y) + Vector3(normal.x, 0.0, normal.y) * 0.01, &"Batente"
	)
	var handle := BoxMesh.new()
	handle.size = Vector3(0.12, 0.03, 0.05)
	handle.material = _material("handle", Color(0.45, 0.43, 0.4), {"metallic": 0.7})
	var side := Vector3(-normal.y, 0.0, normal.x) * 0.38
	var out := Vector3(normal.x, 0.0, normal.y) * 0.04
	_mesh_at(handle, base + side + out + Vector3.DOWN * 0.05, &"Macaneta")


## Quadrado com a mancha radial (transparente nas bordas), rente à superfície de normal `normal`.
func _decal(
	node_name: StringName, at: Vector3, size: Vector2, normal: Vector3, color: Color, layer: int
) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = _material("spot_%s" % color.to_html(), color, {"texture": _spot})
	var instance := _mesh_at(quad, at + normal * (0.004 + layer * 0.0007), node_name)
	# O QuadMesh olha para +Z: gira +Z até a normal.
	instance.basis = _turn(Vector3.BACK, normal)
	return instance


## Rotação que leva `from` a `to` (vetores unitários), inclusive os opostos.
func _turn(from: Vector3, to: Vector3) -> Basis:
	if from.dot(to) > 0.9999:
		return Basis.IDENTITY
	if from.dot(to) < -0.9999:
		return Basis(Vector3.UP if absf(from.y) < 0.9 else Vector3.RIGHT, PI)
	return Basis(Quaternion(from, to))


func _blood(entry: Dictionary, rng: RandomNumberGenerator, index: int) -> void:
	var mark := Node3D.new()
	mark.name = "Sangue%02d" % (index + 1)
	add_child(mark)
	blood_marks.append(mark)
	var normal: Vector3 = entry["normal"]
	var tangent: Vector3 = normal.cross(Vector3.FORWARD if absf(normal.y) > 0.5 else Vector3.UP)
	var bitangent: Vector3 = normal.cross(tangent)
	var radius: float = entry["radius"]
	for blob in int(entry["blobs"]):
		var offset: Vector3 = (
			tangent * rng.randf_range(-radius, radius) * 0.6
			+ bitangent * rng.randf_range(-radius, radius) * 0.6
		)
		var size: float = radius * rng.randf_range(0.6, 1.3)
		var spot := _decal(
			&"Mancha",
			entry["at"] + offset,
			Vector2(size, size * rng.randf_range(0.6, 1.0)),
			normal,
			BLOOD_COLOR,
			blob + 1
		)
		spot.rotate_object_local(Vector3.BACK, rng.randf() * TAU)
		spot.reparent(mark)


## Mancha redonda que se apaga nas bordas (GradientTexture2D radial, sem arquivo).
func _radial_spot() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.55, Color(1, 1, 1, 0.85))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	return texture
