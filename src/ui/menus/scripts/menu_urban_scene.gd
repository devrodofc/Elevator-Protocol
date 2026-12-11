extends Node3D

const CELL_SIZE := 20.0

@onready var _clouds: ShaderMaterial = $Environment.environment.sky.sky_material


func _ready() -> void:
	var cloud_clock := Timer.new()
	cloud_clock.wait_time = 0.25
	cloud_clock.timeout.connect(_advance_clouds)
	add_child(cloud_clock)
	cloud_clock.start()
	_advance_clouds()
	_batch_geometry()


func _advance_clouds() -> void:
	# The radiance map can finish between updates, while the visible drift stays subpixel.
	if (
		_clouds.get_shader_parameter("cloud_speed") == 0.0
		or _clouds.get_shader_parameter("cloud_intensity") == 0.0
	):
		return
	var seconds := Time.get_ticks_msec() / 1000.0
	_clouds.set_shader_parameter("cloud_time", fmod(seconds, 3600.0))


func _batch_geometry() -> void:
	var unit_box := BoxMesh.new()
	unit_box.size = Vector3.ONE
	var batches: Dictionary = {}
	var to_menu := global_transform.affine_inverse()
	for section in [$Street, $EnterpriseProtocol, $Neighborhood, $ForegroundPlaza]:
		for child in section.find_children("*", "MeshInstance3D", true, false):
			var source := child as MeshInstance3D
			var mesh := source.mesh
			if not source.is_visible_in_tree() or mesh == null or mesh.get_surface_count() != 1:
				continue
			var material := source.get_active_material(0) as StandardMaterial3D
			if material == null or material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue

			var bounds := source.global_transform * mesh.get_aabb()
			if bounds.get_longest_axis_size() > CELL_SIZE:
				continue
			var transform_in_menu := to_menu * source.global_transform
			if transform_in_menu.basis.determinant() <= 0.0:
				continue
			var box := mesh as BoxMesh
			if (
				box != null
				and not box.add_uv2
				and box.subdivide_width == 0
				and box.subdivide_height == 0
				and box.subdivide_depth == 0
			):
				# A unit box preserves the face UVs of these unsubdivided boxes.
				transform_in_menu.basis = transform_in_menu.basis.scaled_local(box.size)
				mesh = unit_box

			# Restrict each batch to one part of the street so the renderer can still cull it.
			var cell := Vector3i(((to_menu * bounds.get_center()) / CELL_SIZE).floor())
			var key := [cell, mesh, material, source.cast_shadow]
			if not batches.has(key):
				batches[key] = []
			batches[key].append([source, transform_in_menu])

	for key in batches:
		var entries: Array = batches[key]
		if entries.size() < 2:
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = key[1]
		multimesh.instance_count = entries.size()
		for index in entries.size():
			multimesh.set_instance_transform(index, entries[index][1])
			entries[index][0].hide()
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = multimesh
		batch.material_override = key[2]
		batch.cast_shadow = key[3]
		add_child(batch)
