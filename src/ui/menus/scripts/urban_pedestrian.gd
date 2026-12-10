extends Node3D
## Personagem ambiental com uma malha e articulações rígidas. A frente aponta para -Z.

enum Look { OFFICE, CASUAL, STUDENT, FORMAL, SENIOR, COMMUTER, OFFICE_COAT }

const HIP := 0
const ARM_LEFT := 1
const ARM_RIGHT := 2
const THIGH_LEFT := 3
const THIGH_RIGHT := 4
const SHIN_LEFT := 5
const SHIN_RIGHT := 6
const FOOT_LEFT := 7
const FOOT_RIGHT := 8
const HIP_HEIGHT := 0.86
const ANKLE_HEIGHT := 0.080
const UPPER_LEG := 0.415
const LOWER_LEG := 0.415
const STRIDE := 1.02
const STANCE := 0.58
const SHOE := Color(0.17, 0.17, 0.16)
const BONE_NAMES := [
	"Pelvis", "ArmLeft", "ArmRight", "ThighLeft", "ThighRight", "ShinLeft", "ShinRight",
	"FootLeft", "FootRight",
]
const PARENTS := [-1, HIP, HIP, HIP, HIP, THIGH_LEFT, THIGH_RIGHT, SHIN_LEFT, SHIN_RIGHT]
const REST_OFFSETS := [
	Vector3(0, HIP_HEIGHT, 0),
	Vector3(-0.211, 0.49, 0), Vector3(0.211, 0.49, 0),
	Vector3(-0.097, 0, 0), Vector3(0.097, 0, 0),
	Vector3(0, -UPPER_LEG, 0), Vector3(0, -UPPER_LEG, 0),
	Vector3(0, -LOWER_LEG, 0), Vector3(0, -LOWER_LEG, 0),
]
const RING := [
	Vector2(-0.65, -1), Vector2(0.65, -1), Vector2(1, -0.65), Vector2(1, 0.65),
	Vector2(0.65, 1), Vector2(-0.65, 1), Vector2(-1, 0.65), Vector2(-1, -0.65),
]

static var _meshes: Dictionary[Look, ArrayMesh] = {}
static var _material: StandardMaterial3D
static var _skin: Skin

@export var look: Look = Look.OFFICE

var gait_phase := 0.0
var gait_weight := 0.0

var _skeleton := Skeleton3D.new()
var _body := MeshInstance3D.new()
var _stature := 1.0
var _idle_time := 0.0


func _ready() -> void:
	add_child(_skeleton)
	for bone in BONE_NAMES.size():
		_skeleton.add_bone(BONE_NAMES[bone])
		_skeleton.set_bone_parent(bone, PARENTS[bone])
		_skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, REST_OFFSETS[bone]))
	_skeleton.reset_bone_poses()
	if _skin == null:
		_skin = _skeleton.create_skin_from_rest_transforms()
	_body.skeleton = NodePath("..")
	_skeleton.add_child(_body)
	_body.skin = _skin
	_body.custom_aabb = AABB(Vector3(-0.40, -0.14, -0.58), Vector3(0.80, 2.02, 1.16))
	configure(look, 1.0, 0.0)


static func warm_up(looks: Array[Look]) -> void:
	for style in looks:
		_mesh_for(style)


func configure(style: Look, height_scale: float, phase: float) -> void:
	look = style
	_body.mesh = _mesh_for(style)
	_stature = height_scale
	scale = Vector3.ONE * _stature
	gait_phase = fposmod(phase, 1.0)
	gait_weight = 0.0
	_idle_time = phase * TAU
	animate(0.0, 0.0, 0.0)


func animate(distance: float, speed: float, delta: float, sample_floor := Callable()) -> void:
	# Na fase de apoio, o pé recua a mesma distância que o corpo avança.
	gait_phase = fposmod(gait_phase + distance / (STRIDE * _stature), 1.0)
	gait_weight = move_toward(gait_weight, clampf(speed / 0.72, 0.0, 1.0), 4.5 * delta)
	_idle_time = fposmod(_idle_time + delta * 2.0, TAU)

	var left := foot_target(gait_phase, gait_weight)
	var right := foot_target(fposmod(gait_phase + 0.5, 1.0), gait_weight)
	if sample_floor.is_valid():
		# Cada tornozelo segue seu próprio apoio ao passar por rampas e acessos.
		var axis_x := -transform.basis.z.x
		left.y += (float(sample_floor.call(position.x + left.x * axis_x)) - position.y) / _stature
		right.y += (float(sample_floor.call(position.x + right.x * axis_x)) - position.y) / _stature
	var idle_shift := sin(_idle_time) * (1.0 - gait_weight)
	var hip_y := HIP_HEIGHT + gait_weight * (0.014 - 0.013 * cos(gait_phase * TAU * 2.0))
	var longest := UPPER_LEG + LOWER_LEG - 0.005
	hip_y += idle_shift * 0.002
	hip_y = minf(hip_y, left.y + sqrt(longest * longest - left.x * left.x))
	hip_y = minf(hip_y, right.y + sqrt(longest * longest - right.x * right.x))
	_skeleton.set_bone_pose_position(HIP, Vector3(0, hip_y, 0))
	_pose_leg(THIGH_LEFT, SHIN_LEFT, FOOT_LEFT, left, hip_y)
	_pose_leg(THIGH_RIGHT, SHIN_RIGHT, FOOT_RIGHT, right, hip_y)

	var swing := cos(gait_phase * TAU) * gait_weight * 0.34
	_skeleton.set_bone_pose_rotation(ARM_LEFT, Quaternion.from_euler(
		Vector3(-0.06 - swing, 0, -0.085 + 0.018 * idle_shift)
	))
	_skeleton.set_bone_pose_rotation(ARM_RIGHT, Quaternion.from_euler(
		Vector3(-0.06 + swing, 0, 0.085 + 0.018 * idle_shift)
	))


static func foot_target(phase: float, weight: float) -> Vector2:
	var half_step := STRIDE * STANCE * 0.5
	if phase < STANCE:
		return Vector2(half_step - phase * STRIDE, ANKLE_HEIGHT)
	var swing := (phase - STANCE) / (1.0 - STANCE)
	# Velocidade horizontal contínua nas trocas de pisada.
	var forward := lerpf(-half_step, half_step, smoothstep(0.0, 1.0, swing))
	forward -= STRIDE * (1.0 - STANCE) * swing * (1.0 - swing) * (1.0 - 2.0 * swing)
	var lift := sin(PI * swing)
	return Vector2(forward, ANKLE_HEIGHT + 0.16 * lift * lift * weight)


func _pose_leg(thigh: int, shin: int, foot: int, target: Vector2, hip_y: float) -> void:
	var down := hip_y - target.y
	var reach_squared := target.length_squared() - target.y * target.y + down * down
	var bend := acos(clampf(
		(reach_squared - UPPER_LEG * UPPER_LEG - LOWER_LEG * LOWER_LEG) /
		(2.0 * UPPER_LEG * LOWER_LEG), -1.0, 1.0
	))
	var hip_angle := atan2(target.x, down) + atan2(
		LOWER_LEG * sin(bend), UPPER_LEG + LOWER_LEG * cos(bend)
	)
	_skeleton.set_bone_pose_rotation(thigh, Quaternion(Vector3.RIGHT, hip_angle))
	_skeleton.set_bone_pose_rotation(shin, Quaternion(Vector3.RIGHT, -bend))
	_skeleton.set_bone_pose_rotation(foot, Quaternion(Vector3.RIGHT, bend - hip_angle))


static func _mesh_for(style: Look) -> ArrayMesh:
	if not _meshes.has(style):
		_meshes[style] = _build_mesh(style)
	return _meshes[style]


static func _build_mesh(style: Look) -> ArrayMesh:
	var top := Color(0.33, 0.39, 0.43)
	var pants := Color(0.29, 0.30, 0.31)
	var face := Color(0.62, 0.45, 0.36)
	var hair := Color(0.21, 0.17, 0.14)
	var accent := Color(0.67, 0.65, 0.58)
	match style:
		Look.CASUAL:
			top = Color(0.41, 0.45, 0.34)
			pants = Color(0.38, 0.40, 0.43)
			face = Color(0.48, 0.33, 0.25)
			hair = Color(0.19, 0.16, 0.15)
		Look.STUDENT:
			top = Color(0.48, 0.33, 0.31)
			pants = Color(0.31, 0.36, 0.41)
			face = Color(0.72, 0.55, 0.43)
			hair = Color(0.25, 0.18, 0.14)
			accent = Color(0.44, 0.48, 0.42)
		Look.FORMAL:
			top = Color(0.29, 0.31, 0.34)
			pants = Color(0.26, 0.27, 0.29)
			face = Color(0.54, 0.38, 0.31)
			hair = Color(0.16, 0.14, 0.13)
		Look.SENIOR:
			top = Color(0.55, 0.53, 0.42)
			pants = Color(0.42, 0.39, 0.34)
			face = Color(0.68, 0.51, 0.42)
			hair = Color(0.55, 0.54, 0.50)
			accent = Color(0.45, 0.35, 0.33)
		Look.COMMUTER:
			top = Color(0.36, 0.44, 0.45)
			pants = Color(0.44, 0.40, 0.37)
			face = Color(0.45, 0.30, 0.24)
			hair = Color(0.16, 0.14, 0.14)
			accent = Color(0.30, 0.32, 0.34)
		Look.OFFICE_COAT:
			top = Color(0.56, 0.48, 0.39)
			pants = Color(0.31, 0.30, 0.32)
			face = Color(0.69, 0.51, 0.40)
			hair = Color(0.32, 0.22, 0.17)
			accent = Color(0.48, 0.33, 0.34)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var coat := style in [Look.FORMAL, Look.SENIOR, Look.OFFICE_COAT]
	_part(surface, HIP, Vector3(0, 1.125, 0), Vector3(0.39, 0.53, 0.25), top, 0.78)
	_part(surface, HIP, Vector3(0, 0.909, 0), Vector3(0.35, 0.17, 0.23),
		top if coat else pants, 0.95)
	_part(surface, HIP, Vector3(0, 1.413, -0.012), Vector3(0.126, 0.14, 0.14), face)
	_part(surface, HIP, Vector3(0, 1.575, -0.02), Vector3(0.216, 0.275, 0.196), face, 0.76)
	_part(surface, HIP, Vector3(0, 1.683, -0.013), Vector3(0.228, 0.115, 0.214), hair)
	_part(surface, HIP, Vector3(0, 1.603, 0.073), Vector3(0.218, 0.17, 0.10), hair)

	if style in [Look.OFFICE, Look.FORMAL, Look.OFFICE_COAT]:
		_part(surface, HIP, Vector3(0, 1.295, -0.118), Vector3(0.132, 0.17, 0.033), accent, 0.42)
		_part(surface, HIP, Vector3(0, 1.244, -0.139), Vector3(0.042, 0.17, 0.026),
			pants if style == Look.OFFICE_COAT else Color(0.42, 0.33, 0.31))
	if style in [Look.STUDENT, Look.COMMUTER]:
		_part(surface, HIP, Vector3(0, 1.202, 0.171), Vector3(0.305, 0.395, 0.195), accent)
		_part(surface, HIP, Vector3(0, 1.139, 0.265), Vector3(0.25, 0.15, 0.047),
			accent.darkened(0.16))
		for side: float in [-1.0, 1.0]:
			_part(surface, HIP, Vector3(side * 0.124, 1.238, -0.125),
				Vector3(0.038, 0.26, 0.022), accent.darkened(0.12))
	if style == Look.FORMAL or style == Look.OFFICE_COAT:
		_part(surface, HIP, Vector3(0.042, 1.477, 0.09), Vector3(0.12, 0.24, 0.12), hair)
	if style == Look.SENIOR:
		_part(surface, HIP, Vector3(0, 1.37, -0.015), Vector3(0.195, 0.075, 0.177), accent)
	if style == Look.CASUAL:
		_part(surface, HIP, Vector3(0, 1.656, -0.11), Vector3(0.206, 0.033, 0.178), top)

	for side in 2:
		var x := -0.097 if side == 0 else 0.097
		var arm_x := -0.211 if side == 0 else 0.211
		var sleeve := 0.28 if style == Look.CASUAL else 0.445
		_part(surface, ARM_LEFT + side, Vector3(arm_x, 1.358 - sleeve * 0.5, 0),
			Vector3(0.116, sleeve, 0.139), top, 0.80)
		_part(surface, ARM_LEFT + side, Vector3(arm_x, 1.035 - sleeve * 0.5, -0.013),
			Vector3(0.086, 0.61 - sleeve, 0.094), face, 0.84)
		_part(surface, THIGH_LEFT + side, Vector3(x, HIP_HEIGHT - UPPER_LEG * 0.5, 0),
			Vector3(0.173, UPPER_LEG + 0.055, 0.193), pants, 0.73)
		_part(surface, SHIN_LEFT + side, Vector3(x, HIP_HEIGHT - UPPER_LEG - LOWER_LEG * 0.5, 0),
			Vector3(0.136, LOWER_LEG + 0.04, 0.145), pants, 0.74)
		_part(surface, FOOT_LEFT + side,
			Vector3(x, HIP_HEIGHT - UPPER_LEG - LOWER_LEG - 0.027, -0.065),
			Vector3(0.136, 0.106, 0.25), SHOE if coat else SHOE.lightened(0.12))
	if style == Look.FORMAL:
		_part(surface, ARM_RIGHT, Vector3(0.252, 0.765, 0.015),
			Vector3(0.12, 0.22, 0.305), Color(0.30, 0.26, 0.22))

	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.94
	surface.generate_normals()
	surface.index()
	surface.set_material(_material)
	return surface.commit()


static func _part(
	surface: SurfaceTool, bone: int, center: Vector3, size: Vector3,
	tint: Color, taper: float = 0.9
) -> void:
	surface.set_bones(PackedInt32Array([bone, 0, 0, 0]))
	surface.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
	surface.set_color(tint.srgb_to_linear())
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for point: Vector2 in RING:
		var radial := Vector3(point.x * size.x, 0, point.y * size.z) * 0.5
		var vertical := Vector3(0, size.y * 0.5, 0)
		low.append(center + radial * taper - vertical)
		high.append(center + radial + vertical)
	for i in RING.size():
		var j := (i + 1) % RING.size()
		_triangle(surface, low[i], low[j], high[j])
		_triangle(surface, low[i], high[j], high[i])
	for i in range(1, RING.size() - 1):
		_triangle(surface, high[0], high[i], high[i + 1])
		_triangle(surface, low[0], low[i + 1], low[i])


static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	surface.add_vertex(a)
	surface.add_vertex(b)
	surface.add_vertex(c)
