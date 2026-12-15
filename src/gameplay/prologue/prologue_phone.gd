extends Node3D
## Celular na mão (primitivas), filho da câmera. `raise_amount` 0 = abaixado/fora de vista, 1 = lido.
## Medidas reais: corpo 7,2 × 15 × 0,9 cm.

const BODY_SIZE := Vector3(0.072, 0.150, 0.009)
const SCREEN_SIZE := Vector2(0.066, 0.140)
const MAP_SIZE := Vector2i(44, 94)

## Posição no espaço da câmera. A 0,36 m de distância, com fov vertical 70°, o quadro 16:9
## cobre ±0,252 m na vertical e ±0,448 m na horizontal; o celular fica no canto inferior direito.
const HELD_POSITION := Vector3(0.27, -0.075, -0.36)
const HELD_TILT_DEG := -30.0
const LOWERED_POSITION := Vector3(0.30, -0.40, -0.30)
const LOWERED_TILT_DEG := -10.0

var raise_amount: float = 0.0:
	set(value):
		raise_amount = clampf(value, 0.0, 1.0)
		_apply_pose()


func _ready() -> void:
	_build()
	_apply_pose()


func _apply_pose() -> void:
	position = LOWERED_POSITION.lerp(HELD_POSITION, raise_amount)
	rotation.x = deg_to_rad(lerpf(LOWERED_TILT_DEG, HELD_TILT_DEG, raise_amount))
	visible = raise_amount > 0.01


func _build() -> void:
	_add_box("Body", BODY_SIZE, Vector3.ZERO, Color(0.07, 0.07, 0.08), 0.35)
	var screen := MeshInstance3D.new()
	screen.name = "Screen"
	var quad := QuadMesh.new()
	quad.size = SCREEN_SIZE
	screen.mesh = quad
	screen.position = Vector3(0.0, 0.0, BODY_SIZE.z * 0.5 + 0.0004)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = _map_texture()
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	screen.material_override = material
	_own(screen)
	add_child(screen)
	# Mão: palma e polegar, e a manga do casaco saindo do quadro.
	var skin := Color(0.85, 0.68, 0.56)
	_add_box("Palm", Vector3(0.078, 0.060, 0.030), Vector3(0.0, -0.095, -0.020), skin, 0.8)
	_add_box("Thumb", Vector3(0.020, 0.052, 0.018), Vector3(0.036, -0.052, 0.006), skin, 0.8)
	_add_box("Sleeve", Vector3(0.085, 0.220, 0.075), Vector3(0.0, -0.24, -0.040),
		Color(0.16, 0.18, 0.24), 0.9)


func _add_box(box_name: String, size: Vector3, at: Vector3, color: Color, rough: float) -> void:
	var node := MeshInstance3D.new()
	node.name = box_name
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = at
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	node.material_override = material
	_own(node)
	add_child(node)


## O cenário do prólogo usa a camada de luz 2 (a mesma do exterior da recepção).
func _own(node: GeometryInstance3D) -> void:
	node.layers = 2
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Mapa estilizado: ruas, quarteirões, rota azul, marcador vermelho e barras no lugar do texto.
func _map_texture() -> ImageTexture:
	var image := Image.create(MAP_SIZE.x, MAP_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.80, 0.85, 0.78))
	var street := Color(0.96, 0.96, 0.93)
	var block := Color(0.70, 0.78, 0.68)
	for y in range(14, 70, 14):
		image.fill_rect(Rect2i(0, y, MAP_SIZE.x, 4), street)
	for x in range(8, MAP_SIZE.x, 16):
		image.fill_rect(Rect2i(x, 12, 4, 60), street)
	image.fill_rect(Rect2i(14, 20, 8, 6), block)
	image.fill_rect(Rect2i(30, 34, 10, 8), block)
	var route := Color(0.20, 0.45, 0.90)
	image.fill_rect(Rect2i(9, 56, 2, 14), route)
	image.fill_rect(Rect2i(9, 56, 22, 2), route)
	image.fill_rect(Rect2i(29, 30, 2, 28), route)
	image.fill_rect(Rect2i(29, 30, 12, 2), route)
	image.fill_rect(Rect2i(39, 24, 5, 5), Color(0.88, 0.16, 0.14))
	image.fill_rect(Rect2i(0, 0, MAP_SIZE.x, 11), Color(0.16, 0.24, 0.42))
	image.fill_rect(Rect2i(4, 4, 26, 3), Color(0.92, 0.94, 0.98))
	image.fill_rect(Rect2i(0, 76, MAP_SIZE.x, 18), Color(0.97, 0.97, 0.97))
	image.fill_rect(Rect2i(4, 80, 30, 3), Color(0.25, 0.25, 0.28))
	image.fill_rect(Rect2i(4, 86, 18, 3), Color(0.55, 0.55, 0.58))
	return ImageTexture.create_from_image(image)
