extends Node3D
## O exterior compartilha a câmera da recepção e tem sua própria camada de luz.

const STREET_LIGHT_LAYER := 2


func _ready() -> void:
	for part: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		part.layers = STREET_LIGHT_LAYER
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wall := get_node_or_null("../Structure/LeftWall") as MeshInstance3D
	var windows := get_node_or_null("../WaitingArea/Windows")
	if wall and windows:
		_open_window_wall(wall, windows)


func _open_window_wall(wall: MeshInstance3D, windows: Node) -> void:
	var bounds := wall.get_aabb()
	var openings: Array[AABB] = []
	var to_wall := wall.global_transform.affine_inverse()
	for window in windows.get_children():
		var pane := window.get_node("Pane") as MeshInstance3D
		openings.append(to_wall * pane.global_transform * pane.get_aabb())
	if openings.is_empty():
		return
	openings.sort_custom(func(a: AABB, b: AABB) -> bool: return a.position.z < b.position.z)

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var front := bounds.position.z
	for opening in openings:
		_wall_panel(surface, unit, bounds, bounds.position.y, bounds.end.y, front, opening.position.z)
		_wall_panel(surface, unit, bounds, bounds.position.y, opening.position.y,
			opening.position.z, opening.end.z)
		_wall_panel(surface, unit, bounds, opening.end.y, bounds.end.y,
			opening.position.z, opening.end.z)
		front = opening.end.z
	_wall_panel(surface, unit, bounds, bounds.position.y, bounds.end.y, front, bounds.end.z)
	surface.set_material(wall.get_active_material(0))

	var cutout := MeshInstance3D.new()
	cutout.name = "WindowWall"
	cutout.mesh = surface.commit()
	cutout.transform = wall.transform
	cutout.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wall.get_parent().add_child(cutout)
	# Keep the same shadow occlusion for the indoor lights as the original wall.
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _wall_panel(
	surface: SurfaceTool, unit: BoxMesh, wall: AABB, bottom: float, top: float,
	front: float, rear: float
) -> void:
	var center := Vector3(wall.get_center().x, (bottom + top) * 0.5, (front + rear) * 0.5)
	var size := Vector3(wall.size.x, top - bottom, rear - front)
	surface.append_from(unit, 0, Transform3D(Basis.from_scale(size), center))
