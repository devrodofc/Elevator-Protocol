extends Node3D
## Veículo visual reutilizável. A frente aponta em +X e a origem fica no asfalto.

enum Model { HATCHBACK, SEDAN, PICKUP, VAN }

const PARKED_CAR := preload("res://src/ui/menus/scenes/urban_parked_car.tscn")
const WHEEL_RADIUS := 0.325

static var _bodies: Dictionary[Model, ArrayMesh] = {}
static var _paints: Dictionary[Color, StandardMaterial3D] = {}
static var _wheel_mesh: ArrayMesh
static var _detail_material: StandardMaterial3D
static var _headlamp: StandardMaterial3D
static var _tail_lamp: StandardMaterial3D

@export var model: Model = Model.HATCHBACK
@export var color := Color(0.38, 0.425, 0.415)

var half_length: float

var _body := MeshInstance3D.new()
var _wheels := MultiMeshInstance3D.new()
var _wheel_centers := PackedVector3Array()


func _ready() -> void:
	add_child(_body)
	_wheels.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wheels)

	var wheels := MultiMesh.new()
	wheels.transform_format = MultiMesh.TRANSFORM_3D
	wheels.mesh = _shared_wheel()
	wheels.instance_count = 4
	_wheels.multimesh = wheels
	configure(model, color)


func configure(new_model: Model, paint: Color) -> void:
	model = new_model
	color = paint
	_body.mesh = _body_mesh(model)
	_body.set_surface_override_material(0, _paint_material(paint))
	half_length = _body.mesh.get_aabb().size.x * 0.5

	var axle := half_length - (0.72 if model == Model.HATCHBACK else 0.88)
	var track := 0.79 if model in [Model.HATCHBACK, Model.SEDAN] else 0.84
	_wheel_centers = PackedVector3Array([
		Vector3(axle, WHEEL_RADIUS, -track),
		Vector3(axle, WHEEL_RADIUS, track),
		Vector3(-axle, WHEEL_RADIUS, -track),
		Vector3(-axle, WHEEL_RADIUS, track),
	])
	_wheels.multimesh.custom_aabb = AABB(
		Vector3(-half_length, 0, -1.0), Vector3(2.0 * half_length, 2.0 * WHEEL_RADIUS, 2.0)
	)
	roll_wheels(0.0)


static func warm_up(models: Array[Model], palette: PackedColorArray) -> float:
	var longest_half := 0.0
	for kind in models:
		longest_half = maxf(longest_half, _body_mesh(kind).get_aabb().size.x * 0.5)
	for paint in palette:
		_paint_material(paint)
	return longest_half


func roll_wheels(distance: float) -> void:
	var spin := Basis(Vector3.BACK, -fposmod(distance / WHEEL_RADIUS, TAU))
	for index in _wheel_centers.size():
		_wheels.multimesh.set_instance_transform(
			index, Transform3D(spin, _wheel_centers[index])
		)


static func _shared_wheel() -> ArrayMesh:
	if _wheel_mesh != null:
		return _wheel_mesh

	# Reaproveita os pneus e cubos low-poly do sedã estacionado.
	var parked := PARKED_CAR.instantiate()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tire := parked.get_node("FrontLeftWheel") as MeshInstance3D
	var hub := parked.get_node("FrontRightHub") as MeshInstance3D
	var cylinder_rotation := Basis(Vector3.RIGHT, PI * 0.5)
	_append_colored_mesh(surface, tire.mesh, Transform3D(cylinder_rotation, Vector3.ZERO))
	for side: float in [-1.0, 1.0]:
		var offset := Vector3(0, 0, side * (hub.position.z - absf(tire.position.z)))
		_append_colored_mesh(surface, hub.mesh, Transform3D(cylinder_rotation, offset))
	parked.free()

	# O detalhe deslocado no cubo torna a rotação legível dos dois lados.
	for side: float in [-1.0, 1.0]:
		surface.set_normal(Vector3.BACK * side)
		_box(surface, Vector3(0.08, 0.035, side * 0.139),
			Vector3(0.091, 0.048, 0.009), Color(0.22, 0.235, 0.23))
	surface.index()
	surface.set_material(_details())
	_wheel_mesh = surface.commit()
	return _wheel_mesh


static func _append_colored_mesh(surface: SurfaceTool, mesh: Mesh, pose: Transform3D) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var material := mesh.surface_get_material(0) as StandardMaterial3D
	surface.set_color(material.albedo_color.srgb_to_linear())
	for index in indices:
		surface.set_normal(pose.basis * normals[index])
		surface.add_vertex(pose * vertices[index])


static func _body_mesh(kind: Model) -> ArrayMesh:
	if not _bodies.has(kind):
		_bodies[kind] = _build_body(kind)
	return _bodies[kind]


static func _paint_material(paint: Color) -> StandardMaterial3D:
	if not _paints.has(paint):
		_paints[paint] = _material(paint)
	return _paints[paint]


static func _details() -> StandardMaterial3D:
	if _detail_material == null:
		_detail_material = _material(Color.WHITE, true)
	return _detail_material


static func _build_body(kind: Model) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var paint := SurfaceTool.new()
	var detail := SurfaceTool.new()
	for surface in [paint, detail]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_smooth_group(-1)

	var length := 4.35
	var width := 1.77
	var belt := 0.92
	# Cada seção tem X, altura inferior, altura superior e semilargura.
	var cab: Array[Vector4] = []
	match kind:
		Model.HATCHBACK:
			length = 3.86
			width = 1.72
			cab = [
				Vector4(-1.63, belt, belt, 0.77), Vector4(-1.36, belt, 1.42, 0.71),
				Vector4(0.19, belt, 1.42, 0.69), Vector4(0.96, belt, belt, 0.73),
			]
		Model.SEDAN:
			cab = [
				Vector4(-1.39, belt, belt, 0.76), Vector4(-0.81, belt, 1.35, 0.7),
				Vector4(0.18, belt, 1.35, 0.69), Vector4(1.0, belt, belt, 0.75),
			]
		Model.PICKUP:
			length = 4.92
			width = 1.89
			belt = 1.02
			cab = [
				Vector4(-0.58, belt, belt, 0.82), Vector4(-0.49, belt, 1.64, 0.77),
				Vector4(0.62, belt, 1.64, 0.74), Vector4(1.29, belt, belt, 0.81),
			]
		Model.VAN:
			length = 4.74
			width = 1.88
			belt = 1.09
			cab = [
				Vector4(0.48, belt, 1.85, 0.83), Vector4(1.38, belt, 1.85, 0.81),
				Vector4(2.14, belt, belt, 0.82),
			]

	var half := length * 0.5
	var side := width * 0.5
	_profile(paint, [
		Vector4(-half, 0.49, belt - 0.09, side - 0.1),
		Vector4(-half + 0.25, 0.41, belt, side),
		Vector4(half - 0.28, 0.41, belt, side),
		Vector4(half, 0.47, belt - 0.12, side - 0.1),
	], Color.WHITE)
	_profile(detail, cab, Color(0.141, 0.202, 0.222))
	var roof_start := cab[0] if kind == Model.VAN else cab[1]
	var roof_end := cab[-2]
	_box(paint, Vector3((roof_start.x + roof_end.x) * 0.5, roof_end.z + 0.023, 0),
		Vector3(roof_end.x - roof_start.x + 0.13, 0.075, roof_end.w * 2.0), Color.WHITE)

	var trim := Color(0.258, 0.279, 0.274)
	match kind:
		Model.PICKUP:
			_box(detail, Vector3(-1.46, belt + 0.008, 0), Vector3(1.65, 0.03, 1.49), trim)
			for edge: float in [-1.0, 1.0]:
				_box(paint, Vector3(-1.46, belt + 0.10, edge * 0.83),
					Vector3(1.72, 0.22, 0.18), Color.WHITE)
			_box(paint, Vector3(-2.34, belt + 0.10, 0), Vector3(0.17, 0.22, 1.75), Color.WHITE)
		Model.VAN:
			_profile(paint, [
				Vector4(-2.31, 0.77, 1.82, 0.83), Vector4(-2.19, 0.73, 1.94, 0.92),
				Vector4(0.92, 0.73, 1.94, 0.92), Vector4(1.0, 0.93, 1.88, 0.84),
			], Color.WHITE)
			_box(detail, Vector3(-2.315, 1.36, 0), Vector3(0.012, 0.93, 0.025), trim)

	for edge: float in [-1.0, 1.0]:
		_box(detail, Vector3(edge * (half - 0.035), 0.49, 0),
			Vector3(0.10, 0.15, width - 0.17), trim)
		_box(detail, Vector3(edge * (half + 0.006), 0.61, 0),
			Vector3(0.014, 0.10, 0.29), Color(0.55, 0.55, 0.494))
		_box(paint, Vector3(cab[-1].x - 0.23, belt + 0.11, edge * (side - 0.024)),
			Vector3(0.18, 0.095, 0.16), Color.WHITE)
		_box(detail, Vector3(0.04, belt - 0.09, edge * side),
			Vector3(0.21, 0.042, 0.024), trim)

	_commit(paint, mesh, _paint_material(Color.WHITE))
	_commit(detail, mesh, _details())
	if _headlamp == null:
		_headlamp = _lamp_material(Color(0.79, 0.75, 0.62), Color(0.74, 0.67, 0.46))
		_tail_lamp = _lamp_material(Color(0.52, 0.20, 0.17), Color(0.65, 0.10, 0.07))
	_add_lamps(mesh, Vector3(half + 0.008, belt - 0.24, side - 0.25), _headlamp)
	_add_lamps(mesh, Vector3(-half - 0.008, belt - 0.22, side - 0.25), _tail_lamp)
	return mesh


static func _add_lamps(mesh: ArrayMesh, position: Vector3, material: Material) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	for side: float in [-1.0, 1.0]:
		var center := Vector3(position.x, position.y, side * position.z)
		_box(surface, center, Vector3(0.045, 0.115, 0.32), Color.WHITE)
	_commit(surface, mesh, material)


static func _lamp_material(albedo: Color, emission: Color) -> StandardMaterial3D:
	var material := _material(albedo)
	material.emission_enabled = true
	material.emission = emission
	material.emission_energy_multiplier = 0.16
	return material


static func _material(albedo: Color, vertex_color: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = 0.88
	material.vertex_color_use_as_albedo = vertex_color
	return material


static func _commit(surface: SurfaceTool, mesh: ArrayMesh, material: Material) -> void:
	surface.generate_normals()
	surface.index()
	surface.set_material(material)
	surface.commit(mesh)


static func _box(surface: SurfaceTool, center: Vector3, size: Vector3, tint: Color) -> void:
	var half := size * 0.5
	_profile(surface, [
		Vector4(center.x - half.x, center.y - half.y, center.y + half.y, half.z),
		Vector4(center.x + half.x, center.y - half.y, center.y + half.y, half.z),
	], tint, center.z)


static func _profile(
	surface: SurfaceTool, sections: Array[Vector4], tint: Color, z_offset: float = 0.0
) -> void:
	surface.set_color(tint.srgb_to_linear())
	var previous := PackedVector3Array()
	for section in sections:
		var corners := PackedVector3Array([
			Vector3(section.x, section.y, z_offset - section.w),
			Vector3(section.x, section.y, z_offset + section.w),
			Vector3(section.x, section.z, z_offset + section.w),
			Vector3(section.x, section.z, z_offset - section.w),
		])
		if previous.is_empty():
			_quad(surface, corners[3], corners[2], corners[1], corners[0])
		else:
			for edge in 4:
				var next := (edge + 1) % 4
				_quad(surface, previous[edge], previous[next], corners[next], corners[edge])
		previous = corners
	_quad(surface, previous[0], previous[1], previous[2], previous[3])


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if a != b and b != c and c != a:
		surface.add_vertex(a)
		surface.add_vertex(b)
		surface.add_vertex(c)
	if a != c and c != d and d != a:
		surface.add_vertex(a)
		surface.add_vertex(c)
		surface.add_vertex(d)
