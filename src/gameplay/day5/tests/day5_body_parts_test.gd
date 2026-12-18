extends SceneTree
## D5-CENA-2: peças de corpo (head, arm, leg) no Subsolo. Contagens por área (corredor 2/3/3,
## sala 1/2/2), pilha ao fundo da sala, todas sem billboard nem colisão, deitadas (−90° em X,
## y ≈ 0,02) ou em pé encostadas na parede (~0,02 m, voltadas para dentro), fora do caminho da
## jogadora, da pá, do sangue e dos NPCs, e paradas após N frames e giros de câmera.
## Exige user:// isolado:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" \
##     XDG_CACHE_HOME="$qa/cache" godot --headless --fixed-fps 60 --path . \
##     -s res://src/gameplay/day5/tests/day5_body_parts_test.gd

const PIECES: Array[String] = ["head", "arm", "leg"]
const CORRIDOR_COUNTS: Dictionary = {"head": 2, "arm": 3, "leg": 3}
const ROOM_COUNTS: Dictionary = {"head": 1, "arm": 2, "leg": 2}
## Caminho da jogadora (entrada e fuga) e a saída de Tião, locais ao Subsolo (XZ).
const PLAYER_PATH: Array[Vector2] = [
	Vector2(0, -1.6),
	Vector2(0, 12.75),
	Vector2(15.5, 12.75),
	Vector2(19, 16.4),
]
const PATH_CLEARANCE := 0.6
## D5-AJUSTES: rotas da fuga em day5_chase_test.gd / day5_escape_test.gd (de trás de Marta até o
## E3, pelo meio e cortando a curva) e a folga mínima das cabeças soltas ampliadas até elas.
const CHASE_ROUTES: Array = [
	[Vector2(17.8, 13.9), Vector2(13, 12.75), Vector2(0, 12.75), Vector2(0, 0.5)],
	[Vector2(17.8, 13.9), Vector2(0.85, 11.95), Vector2(0, 0.5)],
]
const HEAD_ROUTE_CLEARANCE := 0.45
const ACTOR_CLEARANCE := 0.5
const BLOOD_CLEARANCE := 0.15
const VIEW_POINTS: Array[Vector2] = [
	Vector2(0, 3),
	Vector2(0, 12.75),
	Vector2(8, 12.75),
	Vector2(15, 12.75),
	Vector2(19, 9.0),
	Vector2(23, 15.0),
]
const YAWS: Array[float] = [0.0, 1.6, PI, -2.2]

var failures: int = 0
var checks: int = 0
var scene: Node3D
var slots: Node3D


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _run() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path()
		or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	await _scenario()
	if is_instance_valid(scene):
		scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_BODY_PARTS_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _scenario() -> void:
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.room.line_base_time = 1000.0
	if "alert_range" in scene.chaser:
		scene.chaser.alert_range = 0.0
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	scene._arrive()
	await _frames(10)
	slots = scene.subsolo.get_node("PedacosDeNPC")
	_counts()
	_pile()
	_sprites()
	_clearance()
	_floor_heads()
	await _static()


func _sprite(marker: Marker3D) -> Sprite3D:
	return slots.placed.get(marker) as Sprite3D


func _xz(marker: Marker3D) -> Vector2:
	return Vector2(marker.position.x, marker.position.z)


func _in_room(marker: Marker3D) -> bool:
	return scene.room.AREA.has_point(_xz(marker))


func _in_corridor(marker: Marker3D) -> bool:
	var at := _xz(marker)
	var start: bool = absf(at.x) < 1.75 and at.y > 0.0 and at.y < 14.5
	var dark: bool = at.x > -1.75 and at.x < 14.0 and at.y > 11.0 and at.y < 14.5
	return start or dark


func _is_pile(marker: Marker3D) -> bool:
	return String(marker.name).begins_with("Pilha")


func _tally(markers: Array) -> Dictionary:
	var counts: Dictionary = {"head": 0, "arm": 0, "leg": 0}
	for marker: Marker3D in markers:
		var piece: String = marker.get_meta("piece", "")
		counts[piece] = counts.get(piece, 0) + 1
	return counts


func _counts() -> void:
	var corridor: Array = []
	var room: Array = []
	var stray: Array = []
	for marker: Marker3D in slots.slots():
		if _is_pile(marker):
			continue
		if _in_corridor(marker) and not _in_room(marker):
			corridor.append(marker)
		elif _in_room(marker):
			room.append(marker)
		else:
			stray.append(marker)
	_check(stray.is_empty(), "Peças fora do Subsolo: %s" % [stray])
	var in_corridor := _tally(corridor)
	var in_room := _tally(room)
	for piece in PIECES:
		_check(
			in_corridor[piece] == CORRIDOR_COUNTS[piece],
			"Corredor: %s = %d (esperado %d)" % [piece, in_corridor[piece], CORRIDOR_COUNTS[piece]]
		)
		_check(
			in_room[piece] == ROOM_COUNTS[piece],
			"Sala: %s = %d (esperado %d)" % [piece, in_room[piece], ROOM_COUNTS[piece]]
		)
	var placed := true
	for marker: Marker3D in slots.slots():
		placed = placed and _sprite(marker) != null
	_check(placed, "Toda peça tem arte carregada (%d)" % slots.placed.size())


func _pile() -> void:
	var pile: Array = []
	for marker: Marker3D in slots.slots():
		if _is_pile(marker):
			pile.append(marker)
	_check(pile.size() >= 8 and pile.size() <= 10, "Pilha com 8 a 10 peças (%d)" % pile.size())
	var kinds := _tally(pile)
	_check(
		kinds["head"] > 0 and kinds["arm"] > 0 and kinds["leg"] > 0,
		"Pilha mistura cabeças, braços e pernas %s" % [kinds]
	)
	var far := true
	var flat_heights: Array[float] = []
	var wall_gaps: Array[float] = []
	for marker: Marker3D in pile:
		far = far and _in_room(marker) and marker.position.x >= 24.0
		var sprite := _sprite(marker)
		if sprite == null:
			continue
		if marker.get_meta("flat", false):
			flat_heights.append(sprite.position.y)
		else:
			wall_gaps.append(snappedf(25.5 - marker.position.x, 0.0001))
	_check(far, "Pilha ao fundo da sala (parede x = 25,5)")
	_check(
		flat_heights.size() > 0 and wall_gaps.size() > 0,
		"Pilha com peças deitadas (%d) e encostadas (%d)" % [flat_heights.size(), wall_gaps.size()]
	)
	_check(_spread(flat_heights) >= 0.0049, "Deitadas da pilha em alturas distintas (≥ 0,005 m)")
	_check(_spread(wall_gaps) >= 0.0049, "Encostadas da pilha em afastamentos distintos")
	_pile_light(pile)


## Luz tênue e localizada na pilha: alcança todas as peças dela, mas não os NPCs da sala.
func _pile_light(pile: Array) -> void:
	var dressing: Node3D = scene.subsolo.get_node("Ambiente")
	var center := Vector2.ZERO
	for marker: Marker3D in pile:
		center += _xz(marker) / pile.size()
	var light: OmniLight3D = null
	for candidate: OmniLight3D in dressing.extra_lights:
		var at := Vector2(candidate.position.x, candidate.position.z)
		if at.distance_to(center) <= 1.0:
			light = candidate
	_check(light != null, "Lanterna perto da pilha")
	if light == null:
		return
	_check(
		light.light_energy <= 0.5 and light.omni_range <= 2.5,
		"Luz da pilha fraca e curta (%.2f, %.1f m)" % [light.light_energy, light.omni_range]
	)
	var covers := true
	for marker: Marker3D in pile:
		covers = covers and light.position.distance_to(marker.position) < light.omni_range * 0.8
	_check(covers, "Luz da pilha alcança todas as peças da pilha")
	var room: Node3D = scene.room
	var spill := INF
	for actor: Node3D in [room.marta, room.boris, room.tiao, room.godofredo, room.rodolfo]:
		spill = minf(spill, light.position.distance_to(actor.position))
	_check(spill > light.omni_range, "Luz da pilha não chega aos NPCs (%.1f m)" % spill)


## Menor diferença entre dois valores da lista (INF com menos de dois).
func _spread(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	var least := INF
	for i in range(1, sorted.size()):
		least = minf(least, sorted[i] - sorted[i - 1])
	return least


## Parede (de dressing.WALLS) a até 0,06 m do ponto, ou {}.
func _wall_at(at: Vector2) -> Dictionary:
	var dressing: Node3D = scene.subsolo.get_node("Ambiente")
	for wall: Dictionary in dressing.WALLS:
		var point := Geometry2D.get_closest_point_to_segment(at, wall["from"], wall["to"])
		if point.distance_to(at) <= 0.06:
			return wall
	return {}


func _sprites() -> void:
	var dir: String = slots.pieces_directory
	var art := true
	var no_billboard := true
	var lit := true
	var flat_ok := true
	var standing_ok := true
	for marker: Marker3D in slots.slots():
		var sprite := _sprite(marker)
		if sprite == null:
			continue
		var piece: String = marker.get_meta("piece", "")
		art = art and sprite.texture.resource_path == "%s/%s.png" % [dir, piece]
		no_billboard = no_billboard and sprite.billboard == BaseMaterial3D.BILLBOARD_DISABLED
		lit = lit and sprite.shaded and sprite.layers == 1 and sprite.is_visible_in_tree()
		var normal: Vector3 = sprite.global_basis.z.normalized()
		if marker.get_meta("flat", false):
			var height: float = sprite.position.y
			var ok: bool = normal.dot(Vector3.UP) > 0.999 and height >= 0.015 and height <= 0.06
			if not ok:
				push_error("%s não está deitada (y %.3f)" % [marker.name, height])
			flat_ok = flat_ok and ok
		else:
			var wall := _wall_at(_xz(marker))
			var inward := Vector2(normal.x, normal.z)
			var bottom: float = (
				sprite.position.y - sprite.region_rect.size.y * sprite.pixel_size * 0.5
			)
			var ok: bool = (
				not wall.is_empty()
				and absf(normal.y) < 0.001
				and inward.dot(wall["normal"]) > 0.999
				and bottom >= -0.001
			)
			if ok:
				var point: Vector2 = Geometry2D.get_closest_point_to_segment(
					_xz(marker), wall["from"], wall["to"]
				)
				var gap: float = point.distance_to(_xz(marker))
				ok = gap >= 0.015 and gap <= 0.04
			if not ok:
				push_error("%s não está encostada na parede, voltada para dentro" % marker.name)
			standing_ok = standing_ok and ok
	_check(art, "Arte de assets/props/body_parts para cada peça")
	_check(no_billboard, "Nenhuma peça com billboard")
	_check(lit, "Peças sombreadas na camada 1, como os demais props do Subsolo")
	_check(flat_ok, "Deitadas: −90° em X, y ≈ 0,02")
	_check(standing_ok, "Em pé: ~0,02 m da parede, voltadas para o interior, base no chão")
	_check(
		slots.find_children("*", "CollisionObject3D", true, false).is_empty(), "Peças sem colisão"
	)
	var backpack := true
	for marker: Marker3D in slots.slots():
		var sprite := _sprite(marker)
		backpack = backpack and (sprite == null or not "backpack" in sprite.texture.resource_path)
	_check(backpack, "Mochila sem uso (não pedida)")


## Retângulo XZ (local ao Subsolo) ocupado pela peça.
func _footprint(sprite: Sprite3D) -> Rect2:
	var local: Transform3D = (
		scene.subsolo.global_transform.affine_inverse() * sprite.global_transform
	)
	var box: AABB = local * sprite.get_aabb()
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


func _rect_distance(rect: Rect2, point: Vector2) -> float:
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x), clampf(point.y, rect.position.y, rect.end.y)
	)
	return closest.distance_to(point)


func _path_distance(rect: Rect2, path: Array[Vector2]) -> float:
	var least := INF
	for i in range(1, path.size()):
		var from: Vector2 = path[i - 1]
		var to: Vector2 = path[i]
		var steps: int = ceili(from.distance_to(to) / 0.05)
		for step in steps + 1:
			least = minf(least, _rect_distance(rect, from.lerp(to, float(step) / steps)))
	return least


func _clearance() -> void:
	var room: Node3D = scene.room
	var tiao_path: Array[Vector2] = [Vector2(room.tiao.position.x, room.tiao.position.z)]
	for point: Vector3 in room.TIAO_ROUTE:
		tiao_path.append(Vector2(point.x, point.z))
	var actors: Array[Node3D] = [
		room.marta,
		room.boris,
		room.tiao,
		room.godofredo,
		room.rodolfo,
		room.shovel,
		room.get_node("MartaCaida"),
		room.get_node("Cadeira"),
	]
	var blood: Array[Vector2] = []
	var dressing: Node3D = scene.subsolo.get_node("Ambiente")
	for mark: Node3D in dressing.blood_marks:
		for spot: Node3D in mark.get_children():
			var at: Vector3 = scene.subsolo.to_local(spot.global_position)
			blood.append(Vector2(at.x, at.z))
	for marker: Marker3D in slots.slots():
		var sprite := _sprite(marker)
		if sprite == null:
			continue
		var rect := _footprint(sprite)
		var path_gap := minf(_path_distance(rect, PLAYER_PATH), _path_distance(rect, tiao_path))
		_check(
			path_gap >= PATH_CLEARANCE,
			"%s fora do caminho (%.2f m ≥ %.2f)" % [marker.name, path_gap, PATH_CLEARANCE]
		)
		var actor_gap := INF
		for actor: Node3D in actors:
			actor_gap = minf(
				actor_gap, _rect_distance(rect, Vector2(actor.position.x, actor.position.z))
			)
		var blood_gap := INF
		for spot in blood:
			blood_gap = minf(blood_gap, _rect_distance(rect, spot))
		_check(
			actor_gap >= ACTOR_CLEARANCE and blood_gap >= BLOOD_CLEARANCE,
			(
				"%s longe de NPCs/pá (%.2f m) e do sangue (%.2f m)"
				% [marker.name, actor_gap, blood_gap]
			)
		)


## D5-AJUSTES: cabeças soltas (2 no corredor, 1 na sala) a HEAD_FLOOR_SCALE (2,0), base no chão e
## longe das rotas da fuga; a pilha e as demais peças na escala original.
func _floor_heads() -> void:
	var loader: GDScript = slots.get_script()
	var scale: float = loader.HEAD_FLOOR_SCALE
	_check(scale == 2.0, "HEAD_FLOOR_SCALE = 2,0")
	var loose: Array[String] = []
	var scaled_ok := true
	var others_ok := true
	for marker: Marker3D in slots.slots():
		var sprite := _sprite(marker)
		if sprite == null:
			continue
		var piece: String = marker.get_meta("piece", "")
		var base: float = loader.PIECES[piece]["pixel_size"]
		if piece == "head" and not _is_pile(marker):
			loose.append(String(marker.name))
			scaled_ok = scaled_ok and is_equal_approx(sprite.pixel_size, base * scale)
			var bottom: float
			if marker.get_meta("flat", false):
				bottom = sprite.position.y - loader.FLAT_HEIGHT
			else:
				bottom = sprite.position.y - sprite.region_rect.size.y * sprite.pixel_size * 0.5
			_check(absf(bottom) < 0.001, "%s com a base no chão (%.3f m)" % [marker.name, bottom])
			var rect := _footprint(sprite)
			for route: Array in CHASE_ROUTES:
				var path: Array[Vector2] = []
				path.assign(route)
				var gap: float = _path_distance(rect, path)
				_check(
					gap >= HEAD_ROUTE_CLEARANCE,
					(
						"%s fora da rota da fuga (%.2f m ≥ %.2f)"
						% [marker.name, gap, HEAD_ROUTE_CLEARANCE]
					)
				)
		else:
			others_ok = others_ok and is_equal_approx(sprite.pixel_size, base)
	loose.sort()
	_check(
		loose == ["Corredor_Cabeca_01", "Corredor_Cabeca_02", "Sala_Cabeca_01"],
		"Três cabeças soltas ampliadas: %s" % str(loose)
	)
	_check(scaled_ok, "Cabeças soltas a 200%")
	_check(others_ok, "Pilha, braços e pernas na escala original")


func _snapshot() -> Dictionary:
	var shots: Dictionary = {}
	for marker: Marker3D in slots.slots():
		var sprite := _sprite(marker)
		if sprite:
			shots[marker] = sprite.global_transform
	return shots


func _moved(before: Dictionary, after: Dictionary) -> int:
	var moved: int = 0
	for marker: Marker3D in before:
		if not (before[marker] as Transform3D).is_equal_approx(after.get(marker, Transform3D())):
			moved += 1
	return moved


func _static() -> void:
	var player: CharacterBody3D = scene.player
	var first := _snapshot()
	await _frames(60)
	_check(_moved(first, _snapshot()) == 0, "Peças paradas após 60 frames")
	var moved: int = 0
	for point in VIEW_POINTS:
		for yaw in YAWS:
			player.global_position = scene.subsolo.to_global(Vector3(point.x, 0.02, point.y))
			player.velocity = Vector3.ZERO
			player.rotation.y = yaw
			player.head.rotation.x = -0.3 if yaw > 0.0 else 0.2
			await _frames(3)
			moved += _moved(first, _snapshot())
	_check(
		moved == 0,
		"Posições idênticas em %d vistas com giro de câmera" % (VIEW_POINTS.size() * YAWS.size())
	)
