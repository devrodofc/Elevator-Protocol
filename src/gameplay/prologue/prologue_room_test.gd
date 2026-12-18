extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/prologue/prologue_room_test.gd
## A sala do Prólogo é a mesma dos Dias 1–5: plafons, sofá/mesa/cadeiras, plantas e pôsteres do
## Decor, sem CeilingLight/RearLight, com a rota porta → escada → balcão livre (folga ≥ 0,45 m).

const Walk := preload("res://src/gameplay/prologue/prologue_walk.gd")
const World := preload("res://src/gameplay/prologue/prologue_world.gd")
const Lobby := preload("res://src/gameplay/prologue/prologue_lobby.gd")
const Decor := preload("res://src/gameplay/reception_25d/scripts/reception_decor.gd")
const CLEARANCE := 0.45

var checks := 0
var failures := 0


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func _rect(node: Node3D, room: Node3D) -> Rect2:
	var out := Rect2()
	var first := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or not mesh.is_visible_in_tree():
			continue
		var box: AABB = room.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		out = flat if first else out.merge(flat)
		first = false
	return out


func _distance(a: Vector2, b: Vector2, rect: Rect2) -> float:
	var best := INF
	var steps := maxi(1, ceili(a.distance_to(b) / 0.02))
	for s in steps + 1:
		var at := a.lerp(b, float(s) / steps)
		var dx := maxf(maxf(rect.position.x - at.x, 0.0), at.x - rect.end.x)
		var dz := maxf(maxf(rect.position.y - at.y, 0.0), at.y - rect.end.y)
		best = minf(best, Vector2(dx, dz).length())
	return best


func _run() -> void:
	var node: Node = load("res://src/gameplay/prologue/prologue.tscn").instantiate()
	node.auto_start = false
	root.add_child(node)
	for frame in 3:
		await process_frame
	var room: Node3D = node.lobby["room"]
	var decor := room.get_node_or_null("Decor")
	_check(decor != null, "Decor no saguão do Prólogo")
	if decor == null:
		quit(1)
		return
	# Luzes: dois plafons; nada de CeilingLight/RearLight (nem pendentes de remoção).
	for legacy in Decor.LEGACY_CEILING_LIGHTS:
		var old := room.get_node_or_null(legacy)
		_check(old == null or old.is_queued_for_deletion(), "%s removida" % legacy)
	var panels: Array = decor.panel_lights()
	_check(panels.size() == 2, "dois plafons com luz (%d)" % panels.size())
	for panel: OmniLight3D in panels:
		_check(is_equal_approx(panel.light_energy, Decor.PANEL_LIGHT_ENERGY), "plafom aceso e estável (%.2f)" % panel.light_energy)
		_check(not panel.shadow_enabled, "plafom sem sombra")
	_check(decor.get_node("Lights").get_child_count() == 2, "plafons PanelLeft e PanelRight")
	# Decoração.
	var seating := decor.get_node("Seating")
	for piece in ["Sofa", "CoffeeTable", "ChairSouth", "ChairNorth"]:
		_check(seating.get_node_or_null(piece) != null, "%s no Prólogo" % piece)
	_check(decor.get_node("Plants").get_child_count() == Decor.PLANTS.size(), "5 vasos de plantas")
	var posters := decor.get_node("Posters").get_children()
	_check(posters.size() == Decor.POSTERS.size(), "7 pôsteres (%d)" % posters.size())
	# Pôsteres: fora do vão da porta e das janelas (todos na parede do fundo).
	var openings: Array[AABB] = []
	for window in room.get_node("WaitingArea/Windows").get_children():
		var pane := window.get_node("Pane") as MeshInstance3D
		openings.append(room.global_transform.affine_inverse() * pane.global_transform * pane.get_aabb())
	openings.append(AABB(Vector3(-7.7, 0.0, World.DOOR_Z - 1.0), Vector3(0.6, 3.0, 2.0)))
	for poster: Node3D in posters:
		var paper := poster.get_node("Paper") as MeshInstance3D
		var box: AABB = room.global_transform.affine_inverse() * paper.global_transform * paper.get_aabb()
		var free := true
		for opening in openings:
			free = free and not box.grow(0.03).intersects(opening)
		_check(free, "%s fora da porta e das janelas" % poster.name)
	# Rota da personagem (porta → escada → balcão) e da câmera: folga dos itens.
	var route: Array[Vector2] = [
		Vector2(World.FACADE_FRONT_X, World.DOOR_Z), Vector2(Lobby.STAIR_FOOT_X, World.DOOR_Z),
		Walk.WAYPOINT_1, Walk.WAYPOINT_2, Vector2(Walk.FINAL_POSITION.x, Walk.FINAL_POSITION.z),
	]
	var tight := INF
	for group in ["Seating", "Plants"]:
		for piece: Node3D in decor.get_node(group).get_children():
			var rect := _rect(piece, room)
			var nearest := INF
			for k in range(route.size() - 1):
				nearest = minf(nearest, _distance(route[k], route[k + 1], rect))
			tight = minf(tight, nearest)
			_check(nearest >= CLEARANCE, "%s a %.2f m da rota" % [piece.name, nearest])
	print("menor folga da rota: %.2f m" % tight)
	# Brilho: iluminância relativa no balcão e no piso diante dele (modelo 1/d², sem atenuação
	# extra) comparada à das luzes antigas (CeilingLight 1,8 e RearLight 1,6).
	var spots := {"balcão": Vector3(0, 0.95, 1.2), "piso": Vector3(0, 0.0, 3.6), "entrada": Vector3(-5, 0.0, 2.0)}
	for label in spots:
		var spot: Vector3 = spots[label]
		var now := 0.0
		for panel: OmniLight3D in panels:
			var d := panel.global_position.distance_to(spot)
			now += panel.light_energy / maxf(d * d, 0.01) * clampf(1.0 - d / panel.omni_range, 0.0, 1.0)
		print("luz em %s: %.3f" % [label, now])
		_check(now > 0.0, "luz sobre %s" % label)
	for light: OmniLight3D in room.find_children("*", "OmniLight3D", true, false):
		print("luz ", light.get_path(), " energia=", light.light_energy, " alcance=", light.omni_range)
	node.queue_free()
	for frame in 3:
		await process_frame
	print("PROLOGUE_ROOM_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)
