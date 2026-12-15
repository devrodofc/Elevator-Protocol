extends Node
## Elevator camera + ALARM mechanic of the 3D game (presentation only: the session already counted the visit).
## After a visitor boards cabin 1, the desk monitor shows a live feed from a camera inside the cabin while the
## floor indicator climbs. Some rides are taken over: the cabin turns back and goes DOWN to the basement on its
## own, the light turns red and someone appears behind the passenger. Pressing ALARM before it reaches S stops
## it (saved); otherwise the passenger is taken. Rides the rules send to the basement can also be stopped.
## The physical result and the narrative outcome share the same visit snapshot.

## Physical outcome and dispatched floor for the existing visuals.
signal ride_ended(outcome: String, passenger: String, floor_code: int)
## Visit snapshot with physical and narrative outcomes. A cancellation has no effective floor.
signal ride_resolved(result: Dictionary)
signal anomaly_started

const FONT_BOLD = preload("res://assets/fonts/pixeloid_sans_bold.ttf")
const CABIN_NAME := "Elevator01"
const Cabin = preload("res://src/gameplay/reception_25d/scripts/elevator_door.gd")
const Director = preload("res://src/gameplay/reception_25d/scripts/horror_director.gd")

var presentation: Node2D
var director: Node
var room: Node3D
var cabin: Cabin
var feed: SubViewport
var feed_camera: Camera3D
var screen: MeshInstance3D
var title: Label3D
var floor_label: Label3D
var riding: bool = false
## True while the alarm can still save the passenger.
var alarm_open: bool = false
## Viagem roteirizada (ex.: Lucas): o alarme não interrompe nem abre janela de resgate.
var alarm_locked: bool = false
var active_ride: Dictionary:
	get:
		var snapshot := _ride.duplicate()
		snapshot.make_read_only()
		return snapshot
var _mat: StandardMaterial3D
var _static_tex: ImageTexture
var _rider_holder: Node3D
var _lurker_holder: Node3D
var _cabin_light: OmniLight3D
var _light_color: Color
var _light_energy: float
var _alarm_hit: bool = false
var _version: int = 0
var _cabin_operation: int = 0
var _occupant_id: String = ""
var _ride: Dictionary = {}
var _started_visits: Dictionary = {}
var _ride_outcome: String = ""
## Seu Tião: goes down to clean, and comes back out of the feed alive.
var _cleaner: bool = false
var _floor: int = 0
var _static_time: float = 0.0
var _t: float = 0.0


func setup(owner_scene: Node2D, horror: Node, monitor_holder: Node3D) -> void:
	presentation = owner_scene
	director = horror
	room = presentation.get_node("RoomViewport/Room")
	cabin = room.get_node("Elevators/" + CABIN_NAME)
	_cabin_light = cabin.get_node_or_null("Cabin/Light") as OmniLight3D
	if _cabin_light:
		_light_color = _cabin_light.light_color
		_light_energy = _cabin_light.light_energy
	feed = SubViewport.new()
	feed.name = "ElevatorFeed"
	feed.size = Vector2i(320, 240)
	feed.world_3d = (presentation.get_node("RoomViewport") as SubViewport).find_world_3d()
	feed.render_target_update_mode = SubViewport.UPDATE_DISABLED
	feed.msaa_3d = Viewport.MSAA_DISABLED
	add_child(feed)
	feed_camera = Camera3D.new()
	feed_camera.fov = 78.0
	feed_camera.far = 12.0
	feed.add_child(feed_camera)
	feed_camera.current = true
	_place_camera()
	_static_tex = _make_static()
	# Screen quad in front of the monitor's glass.
	screen = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.44, 0.32)
	screen.mesh = quad
	screen.position = Vector3(0, 0.31, 0.131)
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_texture = feed.get_texture()
	_mat.albedo_color = Color(0.78, 1.0, 0.85)
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override = _mat
	monitor_holder.add_child(screen)
	title = _label(monitor_holder, Vector3(-0.1, 0.44, 0.133), 18, "CAM ELEV 01  ● REC")
	floor_label = _label(monitor_holder, Vector3(0.16, 0.19, 0.133), 34, "T")
	_rider_holder = Node3D.new()
	_rider_holder.name = "Rider"
	room.add_child(_rider_holder)
	_lurker_holder = Node3D.new()
	_lurker_holder.name = "Lurker"
	room.add_child(_lurker_holder)
	_show_feed(false)


func _label(parent: Node3D, at: Vector3, size: int, text: String) -> Label3D:
	var label := Label3D.new()
	label.font = FONT_BOLD
	label.font_size = size
	label.pixel_size = 0.0016
	label.outline_size = 6
	label.outline_modulate = Color(0, 0, 0, 0.8)
	label.modulate = Color(0.85, 1.0, 0.85)
	label.shaded = false
	label.text = text
	label.position = at
	parent.add_child(label)
	return label


func _place_camera() -> void:
	# Upper corner by the door, looking at the back of the cabin where the passenger stands.
	var eye: Vector3 = cabin.to_global(Vector3(0.95, 2.35, -0.8))
	var look: Vector3 = cabin.to_global(Vector3(-0.15, 1.05, -2.4))
	feed_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(look, Vector3.UP)


func _make_static() -> ImageTexture:
	var image := Image.create(96, 72, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	for y in 72:
		for x in 96:
			var v := rng.randf()
			image.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(image)


func _show_feed(value: bool) -> void:
	screen.visible = value
	title.visible = value
	floor_label.visible = value
	feed.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	var dressing = presentation.dressing
	if dressing and dressing.monitor_label:
		dressing.monitor_label.visible = not value
		dressing.monitor_sub.visible = not value


func _figure(holder: Node3D, texture: Texture2D, local: Vector3, tint: Color = Color.WHITE) -> Sprite3D:
	for child in holder.get_children():
		child.queue_free()
	holder.position = room.to_local(cabin.to_global(local))
	holder.position.y = 0.0
	var sprite: Sprite3D = director._sprite_copy(texture)
	sprite.modulate = tint
	holder.add_child(sprite)
	holder.show()
	return sprite


## Starts the ride of the visitor who just boarded (the cabin door is closed behind him).
func start_ride(
	floor_code: int, texture: Texture2D, passenger: String, takeover: bool,
	cleaner: bool = false, locked: bool = false, visit: Dictionary = {}, operation: int = 0
) -> void:
	var visit_id: String = visit.get("visit_id", "")
	if riding or has_started_visit(visit_id):
		return
	var occupant_id := visit_id if not visit_id.is_empty() else "monitor"
	if operation == 0:
		operation = cabin.reserve([occupant_id])
	var aboard := occupant_id in cabin.occupants or cabin.board(operation, occupant_id)
	if not aboard or not cabin.begin_travel(operation):
		cabin.release(operation)
		return
	_cabin_operation = operation
	_occupant_id = occupant_id
	if not visit_id.is_empty():
		_started_visits[visit_id] = true
	_version += 1
	var version := _version
	riding = true
	_alarm_hit = false
	alarm_open = false
	alarm_locked = locked
	takeover = takeover and not locked and floor_code > 0
	_ride = visit.duplicate()
	_ride.merge({
		"passenger": passenger, "texture": texture, "cabin": cabin.name,
		"dispatched_floor": floor_code,
	}, true)
	if floor_code == -1:
		_ride_outcome = "cleaner" if cleaner else "basement"
	else:
		_ride_outcome = "taken" if takeover else "arrived"
	_floor = floor_code
	_cleaner = cleaner
	_static_time = 0.0
	_place_camera()
	_figure(_rider_holder, texture, Vector3(0.0, 0.0, -2.1))
	_lurker_holder.hide()
	_show_feed(true)
	_set_floor(0)
	title.text = "CAM ELEV 01  ● REC"
	await _wait(0.6)
	if version != _version:
		return
	if floor_code == -1:
		await _descend(version, false)
		return
	var turn_at := 1 if floor_code > 1 else 0
	var current := 0
	while current < floor_code:
		if takeover and current == turn_at:
			await _descend(version, true)
			if version != _version:
				return
			if not _alarm_hit:
				return
			# Saved: back on track after the emergency stop.
			current = 0
			title.text = "PARADA DE EMERGÊNCIA · retomando"
			_set_floor(0)
			await _wait(1.0)
			if version != _version:
				return
			takeover = false
			continue
		await _wait(0.55)
		if version != _version:
			return
		current += 1
		_set_floor(current)
	await _wait(0.5)
	if version != _version:
		return
	Audio.play_sfx(Audio.CHEGOU_ELEVADOR, -14.0, 1.1)
	_rider_holder.hide()
	await _wait(0.9)
	if version == _version:
		_end()


## Going down to S. sabotage: the cabin turned on its own (red light, someone behind the passenger).
func _descend(version: int, sabotage: bool) -> void:
	alarm_open = not alarm_locked
	if sabotage:
		anomaly_started.emit()
		title.text = "!! DESCENDO SOZINHO !!"
		_red_light(true)
		# Roteiro v4.1: no figure behind the passenger (no ghosts of Marta or of the missing).
		director.ambience.crackle(0.8)
		director.event_heart = 0.8
	else:
		title.text = "▼ SUBSOLO"
	var floors: Array[int] = [_shown_floor()]
	while floors.back() > -1:
		floors.append(floors.back() - 1)
	for i in range(1, floors.size()):
		await _wait(0.95 if sabotage else 0.8)
		if version != _version or _alarm_hit:
			return
		_set_floor(floors[i])
	# Last chance at S before the doors open below.
	await _wait(0.7)
	if version != _version or _alarm_hit:
		return
	alarm_open = false
	if _cleaner:
		# The doors open on the red light; he steps out with his bucket. Nobody is waiting for him.
		_red_light(true)
		title.text = "S · LIMPEZA"
		await _wait(1.4)
		if version != _version:
			return
		_rider_holder.hide()
		await _wait(0.8)
		if version == _version:
			_end()
		return
	await _taken(version)


func _shown_floor() -> int:
	var text := floor_label.text
	return -1 if text == "S" else (0 if text == "T" else int(text))


func _taken(version: int) -> void:
	_red_light(true)
	# She is there when the doors open downstairs.
	var marta_texture: Texture2D = Director.MARTA_BLOODY if director.day >= 2 else Director.MARTA_SPRITE
	# Scripted rides (Lucas, day 1): nobody waits below; Marta only goes down after him.
	if not alarm_locked:
		_figure(_lurker_holder, marta_texture, Vector3(0.35, 0.0, -1.5), Color(1.0, 0.85, 0.85))
	director.ambience.thump(0.7)
	await _wait(0.55)
	if version != _version:
		return
	_static_time = 0.9
	director.ambience.static_burst(0.9)
	await _wait(0.9)
	if version != _version:
		return
	_rider_holder.hide()
	_lurker_holder.hide()
	_red_light(false)
	director.event_heart = 0.0
	if _ride.get("event") == "lucas_d1":
		director.basement_reached()
	_end()


## ALARM pressed. Returns true when it stopped a descending cabin.
## The passenger exits the feed before the ride's final UI delay is over.
func has_passenger() -> bool:
	return riding and is_instance_valid(_rider_holder) and _rider_holder.visible


func press_alarm() -> bool:
	if not riding or not alarm_open or alarm_locked:
		return false
	_alarm_hit = true
	alarm_open = false
	_ride_outcome = "saved_basement" if _floor == -1 else "saved"
	_red_light(false)
	_lurker_holder.hide()
	director.event_heart = 0.0
	director.ambience.thump(0.4)
	director.shake(0.3, 0.6)
	if _floor == -1:
		# Sent down by the rules, stopped by the player: back to the ground floor, the passenger walks away.
		_set_floor(0)
		title.text = "PARADA DE EMERGÊNCIA"
		_finish_saved_basement(_version)
	return true


func _finish_saved_basement(version: int) -> void:
	await _wait(1.4)
	if version != _version:
		return
	_rider_holder.hide()
	await _wait(0.6)
	if version == _version:
		_end()


func _red_light(on: bool) -> void:
	if _cabin_light == null:
		return
	_cabin_light.light_color = Color(1.0, 0.08, 0.05) if on else _light_color


func _set_floor(floor_code: int) -> void:
	floor_label.text = director._indicator_text(floor_code)
	floor_label.modulate = Color(1.0, 0.25, 0.2) if floor_code == -1 else Color(0.85, 1.0, 0.85)
	director._set_indicator(CABIN_NAME, floor_code)


func _end(immediate: bool = false, cancelled: bool = false) -> void:
	if not riding:
		return
	var result := _ride
	var outcome := "cancelled" if cancelled else _ride_outcome
	result["ride_outcome"] = outcome
	var uncertain: bool = outcome == "basement" and result.get("event") == "lucas_d2"
	result["outcome"] = "uncertain" if uncertain else outcome
	match outcome:
		"taken", "basement", "cleaner":
			result["effective_floor"] = -1
		"saved_basement":
			result["effective_floor"] = 0
		"cancelled":
			result["effective_floor"] = null
		_:
			result["effective_floor"] = _floor
	result.make_read_only()
	if _ride_outcome == "taken":
		director.event_heart = 0.0
	if result.get("event") == "lucas_d1":
		_static_time = 0.0
	_ride = {}
	_ride_outcome = ""
	riding = false
	alarm_open = false
	alarm_locked = false
	_show_feed(false)
	_red_light(false)
	_rider_holder.hide()
	_lurker_holder.hide()
	var floor_code := _floor
	cabin.disembark(_cabin_operation, _occupant_id)
	_occupant_id = ""
	if outcome == "basement" and result.get("event") == "lucas_d1":
		# Keep E1 at S so Marta can read its actual destination from the lobby.
		cabin.release(_cabin_operation)
		_cabin_operation = 0
	elif immediate:
		_release_cabin()
	else:
		_return_indicator(_version)
	ride_resolved.emit(result)
	if not cancelled:
		ride_ended.emit(outcome, result["passenger"], floor_code)


func _return_indicator(version: int) -> void:
	while cabin.floor != 0:
		await _wait(0.3)
		if version != _version or not cabin.owns(_cabin_operation):
			return
		_set_floor(cabin.floor + (1 if cabin.floor < 0 else -1))
	_release_cabin()


func _release_cabin() -> void:
	if is_instance_valid(cabin) and cabin.owns(_cabin_operation):
		_set_floor(0)
		cabin.release(_cabin_operation)
	_cabin_operation = 0


func is_cabin_ready() -> bool:
	return not riding and cabin.is_available()


func has_started_visit(visit_id: String) -> bool:
	return _started_visits.has(visit_id)


## Explicitly skip the remaining presentation, retaining the outcome of the ride and its alarm.
func finish_now() -> void:
	if not riding:
		return
	_version += 1
	_end(true)


func _process(delta: float) -> void:
	_t += delta
	if not riding or _mat == null:
		return
	if _static_time > 0.0:
		_static_time -= delta
		_mat.albedo_texture = _static_tex
		_mat.uv1_offset = Vector3(randf(), randf(), 0)
		_mat.albedo_color = Color(0.9, 0.9, 0.9)
	else:
		_mat.albedo_texture = feed.get_texture()
		_mat.uv1_offset = Vector3.ZERO
		var red := alarm_open and fmod(_t, 0.5) < 0.25 and title.text.begins_with("!!")
		_mat.albedo_color = Color(1.0, 0.55, 0.5) if red else Color(0.78, 1.0, 0.85)
	title.modulate = Color(1.0, 0.3, 0.25) if alarm_open else Color(0.85, 1.0, 0.85)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func cancel() -> void:
	_version += 1
	if riding:
		_end(true, true)
	else:
		_release_cabin()


func _exit_tree() -> void:
	cancel()
