extends SceneTree
## SALA-DECOR: the reception dressing (Decor/Lights, Seating, Plants, Posters) never enters an NPC
## route and the four sitting points stay valid for the ambient circulation.
## godot --headless --fixed-fps 60 --path . \
##   -s res://src/gameplay/reception_25d/tests/reception_decor_test.gd
## Isolated: ELEVATOR_QA_DIR, ELEVATOR_REPLAY_QA_DIR and XDG_* absolute.

const SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const GAME := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const Ambient = preload("res://src/gameplay/reception_25d/scripts/ambient_circulation.gd")
## Keep-out corridor: the ambient PAPER half width plus the ambient wall margin, on each side of
## every route (the same clearance the circulation keeps from the walls).
## Fixed figures placed by scripts (no walking, narrower art) keep FIGURE_CLEARANCE.
const FIGURE_CLEARANCE := 0.45
## Hard-coded floor spots used by scripts (not markers): Marta's peripheral appearances
## (horror_director.gd) and story defaults (story_director.gd / reception_3d.gd).
const SCRIPT_SPOTS: Array[Vector2] = [
	Vector2(-6.2, -9.4), Vector2(-6.6, -4.2), Vector2(-1.65, -10.75),
	Vector2(-1.35, -1.9), Vector2(1.35, -1.9), Vector2(2.2, -3.8), Vector2(2.45, -9.0),
]
const TIAO_SWEEP := [Vector2(-3.55, -2.9), Vector2(-3.55, -7.1)]
const CCTV := Vector3(-4.6, 3.45, -0.6)
## Furniture each sitting point belongs to (its own approach may end at it).
const SEAT_OWNER := {1: "ChairSouth", 2: "Sofa", 3: "Sofa", 4: "ChairNorth"}

var checks := 0
var failures := 0
var _room: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	load(GAME)._retry_day = 1
	var scene: Node = load(SCENE).instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.story.set_process(false)
	for i in 5:
		await process_frame
	_room = scene.get_node("RoomViewport/Room")
	var ambient: Ambient = scene.ambient
	var radius: float = ambient._paper_radius
	print("DECOR paper_radius=%.3f" % radius)
	_check(radius > 0.0, "PAPER radius measured")
	var decor := _room.get_node_or_null("Decor") as Node3D
	_check(decor != null and decor.is_visible_in_tree(), "Decor is in the room and visible")
	if decor == null:
		_finish()
		return
	_check(not _room.get_node("WaitingArea/Chairs").visible, "Old waiting chairs are hidden")
	_lights(decor)
	_seats(scene, ambient, decor, radius)
	_keep_out(decor, radius + scene.ambient_wall_margin)
	await _posters(decor)
	await _poster_text(decor)
	_poster_routes(decor)
	_poster_visibility(decor)
	scene.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	print("DECOR_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("  ok   ", message)
	else:
		failures += 1
		push_error(message)


func _lights(decor: Node3D) -> void:
	var panels := decor.get_node("Lights").get_children()
	_check(panels.size() == 2, "Two ceiling panels")
	var parallel := true
	for panel: Node3D in panels:
		var housing := _room_aabb(panel.get_node("Housing") as MeshInstance3D)
		parallel = parallel and housing.size.z > 3.0 * housing.size.x
		var light := panel.get_node("Light") as OmniLight3D
		_check(light != null and not light.shadow_enabled and light.light_energy <= 2.5,
			"%s: shadowless light (energy raised to stand in for the removed CeilingLight)" % panel.name)
	_check(parallel, "Panels are long along the door→desk (Z) axis")
	var director = current_scene.director
	var driven := true
	for light: Light3D in decor.panel_lights():
		driven = driven and light in director.lights
	_check(driven, "Horror director drives the panel lights (flicker/blackout)")


func _seats(scene: Node, ambient: Ambient, decor: Node3D, radius: float) -> void:
	var seating := decor.get_node("Seating")
	var seat_spots: Array = ambient._spots.filter(func(spot) -> bool: return spot.seat != null)
	_check(seat_spots.size() == 4, "Four sitting spots (as before)")
	var destinations: Array[Vector2] = []
	for i in seat_spots.size():
		var spot = seat_spots[i]
		var number: int = i + 1
		var seat: Marker3D = spot.seat
		var destination := _xz(seat.global_position + seat.global_basis.z * 0.1)
		destinations.append(destination)
		_check(ambient._spot_has_clearance(spot), "Seat %d: inside hall bounds with no extras" % number)
		var owner := seating.get_node(SEAT_OWNER[number]) as Node3D
		_check(_footprint(owner).grow(-0.05).has_point(destination),
			"Seat %d: sits on %s" % [number, owner.name])
		var to_approach := _xz(spot.approach.global_position) - _xz(seat.global_position)
		var facing := Vector2(seat.global_basis.z.x, seat.global_basis.z.z).normalized()
		var owner_facing := Vector2(owner.global_basis.z.x, owner.global_basis.z.z).normalized()
		_check(facing.dot(to_approach.normalized()) > cos(deg_to_rad(20.0))
			and facing.dot(owner_facing) > cos(deg_to_rad(25.0)),
			"Seat %d: seated NPC (faces Approach) lines up with the furniture" % number)
	var separation: float = 2.0 * radius + scene.ambient_actor_margin
	var apart := true
	for a in destinations.size():
		for b in range(a + 1, destinations.size()):
			apart = apart and destinations[a].distance_to(destinations[b]) >= separation
	_check(apart, "Four seats can be taken at once (separation %.2f m)" % separation)


func _keep_out(decor: Node3D, corridor: float) -> void:
	var routes := _routes()
	var pieces: Array[Node3D] = []
	for group in ["Seating", "Plants"]:
		for node: Node3D in decor.get_node(group).get_children():
			pieces.append(node)
	var plants := decor.get_node("Plants").get_child_count()
	_check(plants >= 4 and plants <= 6, "4–6 potted plants (%d)" % plants)
	for piece in pieces:
		var rect := _footprint(piece)
		var clear := true
		var hit := ""
		for route: Dictionary in routes:
			if route.get("owner", "") == str(piece.name):
				continue
			var points: Array = route.points
			var distance := INF
			if points.size() == 1:
				distance = _rect_distance(rect, points[0])
			for k in range(points.size() - 1):
				distance = minf(distance, _segment_rect_distance(points[k], points[k + 1], rect))
			if distance < route.get("clearance", corridor):
				clear = false
				hit = "%s (%.2f m)" % [route.name, distance]
				break
		_check(clear, "%s stays out of every NPC route (%.2f m corridor) %s" % [
			piece.name, corridor, hit])


func _posters(decor: Node3D) -> void:
	TranslationServer.set_locale("pt_BR")
	decor.refit_posters()
	await process_frame
	var posters := decor.get_node("Posters").get_children()
	_check(posters.size() >= 5 and posters.size() <= 7, "5–7 posters (%d)" % posters.size())
	var blockers: Array[AABB] = []
	for path in ["WaitingArea/Windows", "Elevators", "Entrances", "ReceptionDesk"]:
		for node in _room.get_node(path).find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh and mesh.is_visible_in_tree():
				blockers.append(_room_aabb(mesh))
	for poster: Node3D in posters:
		var paper := _room_aabb(poster.get_node("Paper") as MeshInstance3D).grow(0.03)
		var free := true
		for box in blockers:
			free = free and not paper.intersects(box)
		free = free and not paper.grow(0.4).has_point(CCTV)
		_check(free, "%s covers no window, door, elevator, desk or camera" % poster.name)
		var label := poster.get_node("Text") as Label3D
		var key: String = label.get_meta("key")
		TranslationServer.set_locale("en")
		decor.refit_posters()
		var english := label.text
		_check(english != key and not english.is_empty(),
			"%s: text translated (%s)" % [poster.name, english])
		TranslationServer.set_locale("pt_BR")
		decor.refit_posters()


## Every poster, in pt_BR and en: the rendered text box (Label3D's own measure) sits inside the
## paper margin and off the graphic strip; no word is wider than the zone (whole words only); no
## line is only punctuation; every graphic stays inside the paper.
func _poster_text(decor: Node3D) -> void:
	var posters := decor.get_node("Posters").get_children()
	for locale in ["pt_BR", "en"]:
		TranslationServer.set_locale(locale)
		decor.refit_posters()
		await process_frame
		await process_frame
		for poster: Node3D in posters:
			var label := poster.get_node("Text") as Label3D
			var paper := _room_aabb(poster.get_node("Paper") as MeshInstance3D)
			var size := Vector2((poster.get_node("Paper") as MeshInstance3D).get_aabb().size.x,
				(poster.get_node("Paper") as MeshInstance3D).get_aabb().size.y)
			var inner := Rect2(-size * 0.5 + Vector2.ONE * decor.PAPER_MARGIN,
				size - Vector2.ONE * 2.0 * decor.PAPER_MARGIN).grow(0.002)
			var box := _label_rect(label)
			var tag := "%s [%s]" % [poster.name, locale]
			_check(box.size.x > 0.0 and box.size.y > 0.0, "%s: text measured (%.2f x %.2f m)" % [
				tag, box.size.x, box.size.y])
			_check(inner.encloses(box), "%s: text box inside the paper margin (font %d)" % [
				tag, label.font_size])
			var zone: Rect2 = label.get_meta("zone")
			var wide := ""
			for word in label.text.split(" ", false):
				var width := label.font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1,
					label.font_size).x * label.pixel_size
				if width > zone.size.x:
					wide = word
			_check(wide.is_empty(), "%s: no word wider than the text width %s" % [tag, wide])
			var paragraph := TextParagraph.new()
			paragraph.width = label.width
			paragraph.break_flags = TextServer.BREAK_WORD_BOUND | TextServer.BREAK_MANDATORY
			paragraph.add_string(label.text, label.font, label.font_size)
			var words := label.text.split(" ", false)
			var broken := ""
			var punctuation_only := ""
			for line in paragraph.get_line_count():
				var span := paragraph.get_line_range(line)
				var content := label.text.substr(span.x, span.y - span.x).strip_edges()
				for word in content.split(" ", false):
					if not word in words:
						broken = word
				if not content.is_empty() and _only_marks(content):
					punctuation_only = content
			_check(broken.is_empty(), "%s: wrapped only between words %s" % [tag, broken])
			_check(punctuation_only.is_empty(), "%s: no line of punctuation only %s" % [
				tag, punctuation_only])
			var art: Rect2 = decor.poster_zones(size, poster_kind(poster.name))["art"]
			var tidy := true
			for item in _art_rects(poster):
				tidy = tidy and inner.encloses(item) and not item.intersects(box.grow(-0.001))
			_check(tidy, "%s: graphics inside the paper and apart from the text" % tag)
			_check(art.size == Vector2.ZERO or not art.intersects(box.grow(-0.001)),
				"%s: text clear of the graphic strip" % tag)
	TranslationServer.set_locale("pt_BR")
	decor.refit_posters()
	await process_frame


func poster_kind(poster_name: String) -> String:
	return {"PosterSmile": "smile", "PosterEmployee": "employee",
		"PosterNoIncidents": "incidents"}.get(poster_name, "")


func _only_marks(content: String) -> bool:
	return RegEx.create_from_string("[\\p{L}\\p{N}]").search(content) == null


## Poster-local XY rectangle of a Label3D as Godot measures it.
func _label_rect(label: Label3D) -> Rect2:
	var parent := label.get_parent() as Node3D
	var box := parent.global_transform.affine_inverse() * label.global_transform * label.get_aabb()
	return Rect2(box.position.x, box.position.y, box.size.x, box.size.y)


## Rectangles of every graphic on the poster (everything but paper, tape and the main text).
func _art_rects(poster: Node3D) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var inverse := poster.global_transform.affine_inverse()
	for child in poster.get_children():
		if child.name in ["Paper", "Text", "TapeLeft", "TapeRight"]:
			continue
		var box := AABB()
		if child is MeshInstance3D:
			box = inverse * child.global_transform * (child as MeshInstance3D).get_aabb()
		elif child is Label3D:
			box = inverse * child.global_transform * (child as Label3D).get_aabb()
		else:
			continue
		rects.append(Rect2(box.position.x, box.position.y, box.size.x, box.size.y))
	return rects


## Box shrunk by `by` on every axis that stays positive (thin meshes keep their thickness).
func _shrunk(box: AABB, by: float) -> AABB:
	var size := box.size
	var position := box.position
	for axis in 3:
		if size[axis] > by * 2.0 + 0.002:
			size[axis] -= by * 2.0
			position[axis] += by
	return AABB(position, size)


## Posters keep the NPC/player corridor from the routes (the wall side of the room has none).
func _poster_routes(decor: Node3D) -> void:
	var routes := _routes()
	for poster: Node3D in decor.get_node("Posters").get_children():
		var paper := _room_aabb(poster.get_node("Paper") as MeshInstance3D)
		var rect := Rect2(paper.position.x, paper.position.z, paper.size.x, paper.size.z)
		var nearest := INF
		for route: Dictionary in routes:
			if str(route.name).begins_with("figure"):
				continue # standing figures keep a clear floor spot; the paper hangs at 1.4–2.1 m
			var points: Array = route.points
			if points.size() == 1:
				nearest = minf(nearest, _rect_distance(rect, points[0]))
			for k in range(points.size() - 1):
				nearest = minf(nearest, _segment_rect_distance(points[k], points[k + 1], rect))
		_check(nearest >= 0.2, "%s keeps %.2f m from every route (wall mounted)" % [poster.name, nearest])


## From the reception camera, the centre and the four corners of each paper are seen directly:
## no frame, pillar, elevator, desk, plant or other poster stands in the line of sight.
func _poster_visibility(decor: Node3D) -> void:
	var camera := _room.get_node("ReceptionCamera") as Camera3D
	var eye := camera.global_position
	var occluders: Array[Dictionary] = []
	for path in ["Structure", "Elevators", "Entrances", "ReceptionDesk", "WaitingArea"]:
		for node in _room.get_node(path).find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh and mesh.is_visible_in_tree() and mesh.name != "Pane":
				occluders.append({"name": str(_room.get_path_to(mesh)),
					"box": _shrunk(mesh.global_transform * mesh.get_aabb(), 0.004)})
	for group in ["Seating", "Plants", "Posters"]:
		for node in decor.get_node(group).find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			occluders.append({"name": str(_room.get_path_to(mesh)),
				"box": _shrunk(mesh.global_transform * mesh.get_aabb(), 0.002)})
	for poster: Node3D in decor.get_node("Posters").get_children():
		var size := (poster.get_node("Paper") as MeshInstance3D).get_aabb().size
		var seen := true
		var blocker := ""
		var corners := [Vector2.ZERO, Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for corner: Vector2 in corners:
			var local := Vector3(corner.x * (size.x * 0.5 - 0.01), corner.y * (size.y * 0.5 - 0.01), 0.012)
			var target := poster.to_global(local)
			for item: Dictionary in occluders:
				if str(item["name"]).begins_with("Decor/Posters/" + str(poster.name)):
					continue
				if item["box"].intersects_segment(eye, target) != null:
					seen = false
					blocker = "%s at %s" % [item["name"], corner]
		var facing := poster.global_basis.z.dot((eye - poster.global_position).normalized())
		_check(facing > 0.1, "%s faces the camera (%.2f)" % [poster.name, facing])
		_check(seen, "%s fully visible from the reception camera %s" % [poster.name, blocker])


# --- routes -----------------------------------------------------------------------------------

func _p(path: String) -> Vector2:
	return _xz((_room.get_node(path) as Node3D).global_position)


func _xz(at: Vector3) -> Vector2:
	var local := _room.to_local(at)
	return Vector2(local.x, local.z)


func _routes() -> Array[Dictionary]:
	var vp := "VisitorPositions/"
	var ar := "VisitorPositions/AmbientRoutes/"
	var er := "ElevatorRoutes/"
	var list: Array[Dictionary] = []
	list.append({"name": "queue", "points": [_p("Entrances/EntranceLeft"), _p(vp + "EntranceLeft"),
		_p(vp + "QueueJoinPoint"), _p(vp + "QueuePoint04"), _p(vp + "QueuePoint03"),
		_p(vp + "QueuePoint02"), _p(vp + "QueuePoint01"), _p(vp + "ServicePoint")]})
	list.append({"name": "exit by door", "points": [_p(vp + "ServicePoint"), _p(er + "RetreatPoint"),
		_p(vp + "ExitFromDeskTurn"), _p(vp + "ExitFromDesk"), _p(vp + "EntranceRight"),
		_p("Entrances/EntranceRight")]})
	for cabin in ["Elevator01", "Elevator02", "Elevator03"]:
		list.append({"name": "to " + cabin, "points": [_p(vp + "ServicePoint"), _p(er + "RetreatPoint"),
			_p(er + "CorridorEntry"), _p(er + cabin + "TurnPoint"), _p("Elevators/" + cabin)]})
		list.append({"name": "from " + cabin, "points": [_p(er + cabin + "TurnPoint"),
			_p(vp + "ExitFromElevators"), _p(vp + "EntranceRight")]})
	list.append({"name": "ambient entry", "points": [_p(vp + "EntranceLeft"), _p(ar + "EntranceClear"),
		_p(ar + "WestTurn")]})
	list.append({"name": "ambient rear", "points": [_p(ar + "WestTurn"), _p(ar + "RearTurn"),
		_p(ar + "ExitWait"), _p(ar + "EastTurn")]})
	list.append({"name": "ambient exit", "points": [_p(ar + "ExitWait"), _p(vp + "EntranceRight")]})
	list.append({"name": "walk", "points": [_p(ar + "WestTurn"), _p(ar + "WalkApproach"),
		_p(ar + "WalkPoint")]})
	for i in range(1, 5):
		list.append({"name": "seat %d" % i, "owner": SEAT_OWNER[i], "points": [_p(ar + "WestTurn"),
			_p(ar + "Approach%02d" % i), _p(ar + "Interest%02d" % i)]})
	for group in ["FrontGroup", "RightGroup"]:
		var start := "WestTurn" if group == "FrontGroup" else "EastTurn"
		for spot: Node3D in _room.get_node(ar + group).get_children():
			var points := [_p(ar + start), _xz(spot.get_node("Approach").global_position)]
			if spot.has_node("Turn"):
				points.append(_xz(spot.get_node("Turn").global_position))
			points.append(_xz(spot.global_position))
			list.append({"name": "%s/%s" % [group, spot.name], "points": points})
	list.append({"name": "Tião sweep", "points": TIAO_SWEEP})
	for at in SCRIPT_SPOTS:
		list.append({"name": "figure %s" % at, "points": [at], "clearance": FIGURE_CLEARANCE})
	return list


# --- geometry ---------------------------------------------------------------------------------

func _room_aabb(mesh: MeshInstance3D) -> AABB:
	return _room.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()


## XZ footprint (room space) of every visible mesh under `node`.
func _footprint(node: Node3D) -> Rect2:
	var rect := Rect2()
	var first := true
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var box := _room_aabb(child as MeshInstance3D)
		var flat := Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		rect = flat if first else rect.merge(flat)
		first = false
	return rect


func _rect_distance(rect: Rect2, at: Vector2) -> float:
	var dx := maxf(maxf(rect.position.x - at.x, 0.0), at.x - rect.end.x)
	var dz := maxf(maxf(rect.position.y - at.y, 0.0), at.y - rect.end.y)
	return Vector2(dx, dz).length()


func _segment_rect_distance(a: Vector2, b: Vector2, rect: Rect2) -> float:
	var steps := maxi(1, ceili(a.distance_to(b) / 0.02))
	var best := INF
	for s in steps + 1:
		best = minf(best, _rect_distance(rect, a.lerp(b, float(s) / steps)))
	return best
