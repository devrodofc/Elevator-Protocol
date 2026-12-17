extends SceneTree

const MENU := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const TUTORIAL := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const Person := preload("res://src/ui/menus/scripts/urban_pedestrian.gd")
const Look := preload("res://src/ui/menus/scripts/urban_pedestrian_look.gd")
const Pedestrians := preload("res://src/ui/menus/scripts/menu_urban_pedestrians.gd")
const Traffic := preload("res://src/ui/menus/scripts/menu_urban_traffic.gd")
const Door := preload("res://src/gameplay/reception_25d/scripts/automatic_door.gd")
const Session := preload("res://src/gameplay/scripts/reception_session.gd")
const PERSON_SCENE := preload("res://src/ui/menus/scenes/urban_pedestrian.tscn")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	create_timer(100.0).timeout.connect(func(): quit(2))
	call_deferred("_test")


func _test() -> void:
	await _test_menu()
	await _test_reception()
	print("URBAN_EXTERIOR_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _test_menu() -> void:
	change_scene_to_file(MENU)
	await scene_changed
	var menu: Node3D = current_scene
	var walkers: Pedestrians = menu.get_node("Pedestrians")
	var names: Array[String] = []
	for look in walkers.looks:
		names.append(look.resource_path.get_file())
	_check(names == ["male_1.tres", "male_2.tres", "male_3.tres", "woman_1.tres", "woman_2.tres"],
		"the menu pool selects only common NPCs")
	_check(walkers.get_child_count() == walkers.max_pedestrians
		and walkers._sidewalks[0].z == 6.02 and walkers._sidewalks[1].z == -5.58,
		"the menu keeps its pool size and both original sidewalks")
	var ready := true
	for child in walkers.get_children():
		var person := child as Person
		ready = ready and person.visible and person._sprite.texture != null
	_check(ready, "the seeded menu pedestrians have visible art")

	var actor := PERSON_SCENE.instantiate() as Person
	menu.add_child(actor)
	var style: Look = walkers.looks[1]
	var profile := style.animation_profile()
	var eye := menu.get_viewport().get_camera_3d().global_position - actor.global_position
	var facing := atan2(eye.x, eye.z)
	actor.rotation.y = facing
	actor.configure(style, 1.0, 0.0)
	actor.animate(0.0, 0.0)
	_check(actor._sprite.texture == profile.frame(false, 0).texture, "menu front idle")
	actor.animate(0.0, 1.0)
	actor.animate(0.18, 1.0)
	_check(actor._sprite.texture == profile.frame(false, 1).texture, "menu front walk")
	actor.rotation.y = facing + PI
	actor.animate(0.01, 1.0)
	_check(actor._sprite.texture == profile.frame(true, 1).texture, "menu back walk")
	actor.rotation.y = facing + PI * 0.5
	actor.animate(0.01, 1.0)
	_check(actor._sprite.texture == profile.frame(true, 1).texture
		and actor._sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "profile holds its last side")
	actor.rotation.y = facing + PI
	actor.animate(0.1, 0.0)
	_check(actor._sprite.texture == profile.frame(true, 0).texture, "menu back idle")
	for look: Look in walkers.looks:
		_check_menu_look(actor, look, facing)
	actor.queue_free()
	await process_frame


## Every common look stands facing front and walks with its own front and rear frames.
func _check_menu_look(actor: Person, style: Look, facing: float) -> void:
	var look := style.resource_path.get_file().get_basename()
	var profile := style.animation_profile()
	_check(profile != null and profile == style.paper_animation and profile.front_idle
		and profile.front_walk_01 and profile.front_walk_02 and profile.back_idle
		and profile.back_walk_01 and profile.back_walk_02,
		"menu %s has a directional PAPER profile" % look)
	if not profile:
		return
	actor.rotation.y = facing
	actor.configure(style, 1.0, 0.0)
	actor.animate(0.0, 0.0)
	_check(actor._sprite.texture == profile.frame(false, 0).texture, "menu %s front idle" % look)
	for back in [false, true]:
		var side := "back" if back else "front"
		actor.rotation.y = facing + (PI if back else 0.0)
		actor.animate(0.1, 0.0)
		actor.animate(0.0, 1.0)
		var seen: Array[Texture2D] = []
		for step in 8:
			actor.animate(1.0 / 6.0, 1.0)
			if not seen.has(actor._sprite.texture):
				seen.append(actor._sprite.texture)
		var walk := [profile.frame(back, 0).texture, profile.frame(back, 1).texture,
			profile.frame(back, 3).texture]
		_check(seen.size() == 3 and walk[1] != walk[0] and walk[2] != walk[0]
			and seen.has(walk[0]) and seen.has(walk[1]) and seen.has(walk[2]),
			"menu %s walks with its own %s frames" % [look, side])
		actor.animate(0.1, 0.0)
		_check(actor._sprite.texture == profile.frame(back, 0).texture, "menu %s %s idle" % [look, side])


func _test_reception() -> void:
	change_scene_to_file(TUTORIAL)
	await scene_changed
	var game := current_scene
	var room := game.get_node("RoomViewport/Room") as Node3D
	var exterior := room.get_node("StreetExterior") as Node3D
	var street := exterior.get_node("Street") as Node3D
	var traffic: Traffic = street.get_node("Traffic")
	var walkers: Pedestrians = street.get_node("Pedestrians")
	_check(exterior.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"the entire exterior is visual and has no physics bodies or areas")
	var exterior_sun := street.get_node("StreetLight") as DirectionalLight3D
	_check(exterior_sun.light_cull_mask == 2 and not exterior_sun.shadow_enabled,
		"the street light stays on its own layer and does not cast indoor shadows")
	var street_layers_ok := true
	for part: GeometryInstance3D in exterior.find_children("*", "GeometryInstance3D", true, false):
		street_layers_ok = street_layers_ok and part.layers == 2
	_check(street_layers_ok, "static and pooled exterior meshes use the street layer")
	_check(traffic.get_child_count() == traffic.max_vehicles
		and walkers.get_child_count() == walkers.max_pedestrians, "the exterior uses bounded pools")

	var eye := (room.get_node("ReceptionCamera") as Camera3D).global_position
	_check_windows(room, street, eye)
	_check_doorway(room, street, eye)
	var directions := []
	for lane in traffic._lanes:
		directions.append(lane.direction)
	_check(directions.has(-1.0) and directions.has(1.0) and walkers._sidewalks.size() == 2,
		"both the road and the sidewalks carry two-way circulation")
	var car: Node3D = traffic._lanes[0].drivers[0].vehicle
	var walker: Node3D = walkers._sidewalks[0].walkers[0].person
	var car_start := car.position
	var walk_start := walker.position
	for frame in 20:
		await process_frame
	_check(car_start.distance_to(car.position) > 0.3 and walk_start.distance_to(walker.position) > 0.1,
		"cars and pedestrians move before the indoor shift starts")
	_check(game.get("ambient") == null and game.get("waiting_line") == null,
		"street circulation starts independently of the indoor queue and extras")

	_key(KEY_ESCAPE)
	var moved_while_talking := false
	var made_it_to_work := false
	var last_car_position := car.position
	var guest_started_outside := false
	var door_open_for_guest := false
	for frame in 3600:
		if game.marta.paper.visible and car.position.distance_to(last_car_position) > 0.005:
			moved_while_talking = true
		last_car_position = car.position
		var entry: Door = game._door
		if entry.has_passage() and entry._passenger.visible:
			var guest_position := entry._passenger.global_position
			guest_started_outside = guest_started_outside or guest_position.distance_to(
				entry.arrival_point().global_position) <= 0.08
			door_open_for_guest = door_open_for_guest or (entry.state == Door.State.OPEN
				and guest_position.distance_to(entry.spawn_point.global_position) <= 0.1)
		if game.session.state == Session.State.SERVING:
			made_it_to_work = true
			break
		if frame % 8 == 0:
			_key(KEY_SPACE)
		await process_frame
	_check(moved_while_talking, "traffic continues during Marta's dialogue")
	_check(guest_started_outside and door_open_for_guest,
		"a reserved guest walks from the hidden forecourt through the open entrance")
	_check(made_it_to_work and game.get_node("RoomViewport/Room/StreetExterior") == exterior
		and traffic.get_child_count() == traffic.max_vehicles
		and walkers.get_child_count() == walkers.max_pedestrians,
		"the same street and actors persist through the tutorial into Day 1 service")
	game.queue_free()
	await process_frame


func _check_windows(room: Node3D, street: Node3D, eye: Vector3) -> void:
	var windows := room.get_node("WaitingArea/Windows")
	var wall := room.get_node("Structure/WindowWall") as MeshInstance3D
	var original := room.get_node("Structure/LeftWall") as MeshInstance3D
	_check(original.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		and wall.get_aabb().is_equal_approx(original.get_aabb()), "the window wall keeps its outline")
	for window in windows.get_children():
		var pane := window.get_node("Pane") as MeshInstance3D
		var material := pane.material_override as StandardMaterial3D
		var center := wall.to_local(pane.global_position)
		_check(material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
			and material.albedo_color.a < 0.5 and not _crosses_wall(wall, center)
			and _crosses_wall(wall, center - Vector3.UP * 1.2),
			"%s has clear glass and a physical opening in the wall mesh" % window.name)

	var street_target := street.to_global(Vector3(12.0, 1.5, 0.0))
	_check(_through_window(windows, eye, street_target),
		"the road is in sight through a reception pane")
	var traffic: Traffic = street.get_node("Traffic")
	var walkers: Pedestrians = street.get_node("Pedestrians")
	for x: float in [traffic.west_end_x, traffic.east_end_x]:
		for z in [-traffic.lane_offset, traffic.lane_offset]:
			var car_edge := x + (2.8 if x < 0.0 else -2.8)
			_check(not _through_window(windows, eye, street.to_global(Vector3(car_edge, 1.4, z))),
				"the car pool boundary is outside the window apertures")
	for x: float in [walkers.fixed_route.x, walkers.fixed_route.y]:
		for z in [walkers.near_sidewalk_z, walkers.far_sidewalk_z]:
			var walker_edge := x + (0.7 if x < 0.0 else -0.7)
			_check(not _through_window(windows, eye, street.to_global(Vector3(walker_edge, 1.2, z))),
				"the pedestrian pool boundary is outside the window apertures")


func _check_doorway(room: Node3D, street: Node3D, eye: Vector3) -> void:
	var entry := room.get_node("Entrances/EntranceLeft") as Door
	var exit := room.get_node("Entrances/EntranceRight") as Door
	var corner := street.get_parent().get_node("CornerBuilding") as MeshInstance3D
	var wing := street.get_parent().get_node("RearWing") as MeshInstance3D
	var road := street.get_node("Asphalt") as MeshInstance3D
	var extension := street.get_node("AsphaltExtension") as MeshInstance3D
	_check(is_equal_approx(road.position.x + road.get_aabb().end.x,
		extension.position.x + extension.get_aabb().position.x),
		"the street seen from the windows continues into the entrance view")
	var target := street.to_global(Vector3(35.0, 1.4, 1.85))
	var across := (entry.global_position.z - 0.36 - eye.z) / (target.z - eye.z)
	var hit := entry.to_local(eye.lerp(target, across))
	_check(absf(hit.x) < 1.2 and hit.y > 0.0 and hit.y < 2.7
		and not _hits(corner, eye, target) and not _hits(wing, eye, target)
		and not entry.get_node("DoorAssembly/VestibuleBack").visible,
		"a ray through the open entrance reaches the same traffic lane")
	var exterior := street.get_parent()
	var court := exterior.get_node("Forecourt") as MeshInstance3D
	var exit_court := exterior.get_node("ExitCourt") as MeshInstance3D
	var court_back := exterior.get_node("CourtContinuation") as MeshInstance3D
	_check(is_equal_approx(court.to_global(court.get_aabb().end).x,
		exit_court.to_global(exit_court.get_aabb().position).x)
		and is_equal_approx(court.to_global(court.get_aabb().position).z,
			court_back.to_global(court_back.get_aabb().end).z)
		and court.mesh.surface_get_material(0) == exit_court.mesh.surface_get_material(0),
		"both doors share the same continuous paving and material")
	var exit_target: Vector3 = exterior.get_node("CourtWindow03").global_position
	var exit_across := (exit.global_position.z - 0.36 - eye.z) / (exit_target.z - eye.z)
	var exit_hit := exit.to_local(eye.lerp(exit_target, exit_across))
	_check(absf(exit_hit.x) < 1.2 and exit_hit.y > 0.0 and exit_hit.y < 2.7
		and not _hits(exterior.get_node("ExitWing"), eye, exit_target)
		and not exit.get_node("DoorAssembly/VestibuleBack").visible
		and not exit.get_node("ExitBackWall").visible,
		"the open exit looks across the court toward the urban facade")
	var center_pier := room.get_node("Structure/BackPierCenter") as MeshInstance3D
	var right_pier := room.get_node("Structure/BackPierRight") as MeshInstance3D
	var entry_covered := true
	var exit_covered := true
	for side: float in [-1.0, 1.0]:
		for height: float in [0.01, 2.25]:
			var offset := Vector3(side, height, 0.0)
			entry_covered = entry_covered and _hits(
				center_pier, eye, entry.arrival_point().global_position + offset)
			for depth: float in [-1.0, 1.0]:
				exit_covered = exit_covered and _hits(right_pier, eye,
					exit.departure_point().global_position + Vector3(side, height, depth))
	_check(entry_covered and exit_covered and exit.departure_point().position.z < -3.0,
		"the opaque pier covers the exit sprite volume from the eye shared by every desk yaw")

	var traffic := street.get_node("Traffic") as Traffic
	var walkers := street.get_node("Pedestrians") as Pedestrians
	var endpoints := [
		street.to_global(Vector3(traffic.east_end_x - 2.8, 2.0, -traffic.lane_offset - 1.1)),
		street.to_global(Vector3(walkers.fixed_route.y - 0.7, 2.25, walkers.far_sidewalk_z - 0.7)),
	]
	for point: Vector3 in endpoints:
		_check(_hits(corner, eye, point),
			"the corner building covers the extended pool boundary from the desk eye")


func _hits(mesh: MeshInstance3D, from: Vector3, to: Vector3) -> bool:
	return mesh.get_aabb().intersects_segment(mesh.to_local(from), mesh.to_local(to)) != null


func _crosses_wall(wall: MeshInstance3D, point: Vector3) -> bool:
	var faces := wall.mesh.get_faces()
	for index in range(0, faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(
			point + Vector3.RIGHT, Vector3.LEFT, faces[index], faces[index + 1], faces[index + 2]
		) != null:
			return true
	return false


func _through_window(windows: Node, eye: Vector3, target: Vector3) -> bool:
	for window in windows.get_children():
		var pane := window.get_node("Pane") as MeshInstance3D
		var amount := (pane.global_position.x - eye.x) / (target.x - eye.x)
		if pane.get_aabb().has_point(pane.to_local(eye.lerp(target, amount))):
			return true
	return false


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(description)
