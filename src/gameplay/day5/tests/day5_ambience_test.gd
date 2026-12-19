extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_ambience_test.gd
## D5-CENA itens 6 e 7: Subsolo alargado (corredores 3,5 m, sala 11,5 × 13 m) com colisão da
## geometria, luz fraca com lâmpadas pontuais, acabamento e sangue gerados sem colisão, NPCs e pá
## dentro da sala, e os pontos de "pedaços de NPC" (vazios sem arquivo, preenchidos com arquivo).

const Loader := preload("res://src/gameplay/day5/props/body_parts_loader.gd")

var failures: int = 0
var checks: int = 0
var scene: Node3D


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
	scene = load("res://src/gameplay/day5/scenes/day5.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	scene.stage = scene.Stage.SUBSOLO
	scene._arrive()
	await _frames(10)
	_widths()
	_lights()
	_dressing()
	_actors()
	await _slots()
	scene.queue_free()
	for frame in 5:
		await process_frame
	print("DAY5_AMBIENCE_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


## Distância livre de `from` na direção `direction` (local ao Subsolo), a 1 m do chão.
func _free(from: Vector2, direction: Vector3) -> float:
	var space: PhysicsDirectSpaceState3D = scene.subsolo.get_world_3d().direct_space_state
	var origin: Vector3 = scene.subsolo.to_global(Vector3(from.x, 1.0, from.y))
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * 40.0)
	query.exclude = [scene.player.get_rid()]
	query.collision_mask = 1
	var hit: Dictionary = space.intersect_ray(query)
	return origin.distance_to(hit["position"]) if hit else INF


func _width(at: Vector2, axis: Vector3) -> float:
	return _free(at, axis) + _free(at, -axis)


func _widths() -> void:
	var start := _width(Vector2(0, 6), Vector3.RIGHT)
	var dark := _width(Vector2(7, 12.75), Vector3.BACK)
	var room_x := _width(Vector2(19, 9.0), Vector3.RIGHT)
	var room_z := _width(Vector2(16.0, 12.75), Vector3.BACK)
	_check(absf(start - 3.5) < 0.05, "Corredor inicial 2,5 → 3,5 m (%.2f)" % start)
	_check(absf(dark - 3.5) < 0.05, "Corredor escuro 2,5 → 3,5 m (%.2f)" % dark)
	_check(absf(room_x - 11.5) < 0.05, "Sala 10 → 11,5 m em x (%.2f)" % room_x)
	_check(absf(room_z - 13.0) < 0.05, "Sala 10 → 13 m em z (%.2f)" % room_z)
	var area: Rect2 = scene.room.AREA
	_check(
		area.has_point(Vector2(25.2, 19.0)) and area.has_point(Vector2(14.3, 6.4)),
		"Área da sala acompanha as paredes novas"
	)


func _lights() -> void:
	var dressing: Node3D = scene.subsolo.get_node("Ambiente")
	var env: Environment = scene.get_node("WorldEnvironment").environment
	_check(env.ambient_light_energy <= 0.15, "Ambiente continua escuro")
	_check(dressing.extra_lights.size() >= 4, "Lâmpadas/lanternas pontuais extras")
	var weak := true
	for light: OmniLight3D in dressing.extra_lights:
		weak = weak and light.light_energy <= 0.5 and light.omni_range <= 4.0
	_check(weak, "Luzes extras fracas (≤ 0,5, alcance ≤ 4 m)")
	var lit := true
	for node in scene.subsolo.get_children():
		var light := node as OmniLight3D
		if light == null or light.name == "CabinLight":
			continue
		var has_bulb := false
		for bulb: MeshInstance3D in dressing.bulbs:
			has_bulb = has_bulb or bulb.position.distance_to(light.position) < 0.05
		lit = lit and has_bulb
	_check(lit, "Cada luz do Subsolo tem uma lâmpada visível")
	# D5-CENA-2: corredor da curva mais iluminado (era 0,3 de energia e 4,5 m de alcance).
	var curve: OmniLight3D = scene.subsolo.get_node("CurveLight")
	_check(
		curve.light_energy >= 0.5 and curve.omni_range >= 5.0,
		"Curva mais iluminada (%.2f, %.1f m)" % [curve.light_energy, curve.omni_range]
	)


func _dressing() -> void:
	var dressing: Node3D = scene.subsolo.get_node("Ambiente")
	var names: Dictionary = {}
	for child in dressing.get_children():
		var base := String(child.name).rstrip("0123456789")
		names[base] = names.get(base, 0) + 1
	for part: String in ["Rodape", "Cano", "Porta", "Mancha"]:
		_check(names.get(part, 0) >= 3, "Acabamento: %s (%d)" % [part, names.get(part, 0)])
	_check(dressing.blood_marks.size() >= 8, "Marcas de sangue (%d)" % dressing.blood_marks.size())
	var red := true
	for mark: Node3D in dressing.blood_marks:
		for spot: MeshInstance3D in mark.get_children():
			var color: Color = (spot.mesh.material as StandardMaterial3D).albedo_color
			red = red and color.r > color.g * 4.0 and color.r < 0.5
	_check(red, "Sangue vermelho-escuro")
	_check(
		dressing.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Acabamento sem colisão (rota e perseguição intactas)"
	)


func _actors() -> void:
	var room: Node3D = scene.room
	for actor: Node3D in [
		room.marta, room.boris, room.tiao, room.godofredo, room.rodolfo, room.shovel
	]:
		var at := Vector2(actor.position.x, actor.position.z)
		# 0,2 m: a pá fica encostada na parede da porta (x 14,45).
		_check(room.AREA.grow(-0.2).has_point(at), "%s dentro da sala alargada" % actor.name)
	var door: Node3D = room.get_node("PortaDeServico")
	_check(absf(door.position.x - 25.47) < 0.01, "Porta de serviço na parede nova")
	var tiao_end: Vector3 = room.TIAO_ROUTE[room.TIAO_ROUTE.size() - 1]
	_check(
		Vector2(tiao_end.x, tiao_end.z).distance_to(Vector2(25.47, 10)) < 0.5, "Tião sai pela porta"
	)


func _slots() -> void:
	var slots: Node3D = scene.subsolo.get_node("PedacosDeNPC")
	var markers: Array = slots.slots()
	# D5-CENA-2: os 8 pontos vazios viraram peças com arte (contagens em day5_body_parts_test).
	_check(markers.size() >= 18, "Pontos para pedaços de NPC (%d)" % markers.size())
	_check(slots.placed.size() == markers.size(), "Todos os pontos com peça carregada")
	var inside := true
	for marker: Marker3D in markers:
		var at := Vector2(marker.position.x, marker.position.z)
		var in_room: bool = scene.room.AREA.has_point(at)
		var in_start: bool = absf(at.x) < 1.75 and at.y > 0.0 and at.y < 14.5
		var in_dark: bool = at.x > -1.75 and at.x < 14.0 and at.y > 11.0 and at.y < 14.5
		inside = inside and (in_room or in_start or in_dark) and absf(marker.position.y) < 0.01
	_check(inside, "Pontos no chão do Subsolo")
	# Com arquivo: imagem vira sprite com a base no chão; cena é instanciada.
	var loader: Node3D = Loader.new()
	loader.directory = "res://src/npcs/assets/rodolfo/states"
	var image_slot := Marker3D.new()
	image_slot.name = "Bloody"
	loader.add_child(image_slot)
	var missing := Marker3D.new()
	missing.name = "Nao_Existe"
	loader.add_child(missing)
	scene.subsolo.add_child(loader)
	_check(loader.placed.has(image_slot), "Imagem carregada no ponto")
	var sprite := loader.placed.get(image_slot) as Sprite3D
	if sprite:
		var bottom: float = (
			sprite.position.y - sprite.texture.get_height() * sprite.pixel_size * 0.5
		)
		_check(absf(bottom) < 0.001, "Base da imagem no chão")
	_check(not loader.placed.has(missing), "Ponto sem arquivo fica vazio")
	var scene_loader: Node3D = Loader.new()
	scene_loader.directory = "res://src/gameplay/day5/props"
	var scene_slot := Marker3D.new()
	scene_slot.name = "Body_Parts_Slots"
	scene_loader.add_child(scene_slot)
	scene.subsolo.add_child(scene_loader)
	_check(scene_loader.placed.has(scene_slot), "Cena .tscn instanciada no ponto")
	await _frames(2)
