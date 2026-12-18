extends SceneTree
## LUZES: a luz sem luminária do meio do teto (CeilingLight) some dos Dias 1–5, os plafons a
## substituem e piscam no Dia 5 (day5_panel_flicker.gd) sem passar de 3 transições/s nem de 0,2 s de
## apagão total. Roda com --headless --fixed-fps 60:
##   -s res://src/gameplay/day5/tests/day5_panel_light_test.gd
## Isolado: ELEVATOR_QA_DIR, ELEVATOR_REPLAY_QA_DIR e XDG_* absolutos.

const RECEPTION_3D := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const Flicker := preload("res://src/gameplay/day5/scripts/day5_panel_flicker.gd")
const DAYS := [
	"res://src/gameplay/schedules/day1.tres", "res://src/gameplay/schedules/day2.tres",
	"res://src/gameplay/schedules/day3.tres", "res://src/gameplay/schedules/day4.tres",
]

var checks: int = 0
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	await _days_one_to_four()
	await _day_five()
	_flicker_unit()
	await _flicker_pause()
	print("DAY5_PANEL_LIGHT_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


func _days_one_to_four() -> void:
	var Presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	for index in DAYS.size():
		load("res://src/gameplay/reception_25d/scripts/reception_3d.gd")._retry_day = 0
		root.get_node("CampaignState").reset()
		Presenter.dia_em_andamento = load(DAYS[index])
		var scene = load(RECEPTION_3D).instantiate()
		root.add_child(scene)
		current_scene = scene
		await _frames(3)
		var label := "Dia %d" % (index + 1)
		var room: Node3D = scene.get_node("RoomViewport/Room")
		_check(room.get_node_or_null("CeilingLight") == null, "%s: CeilingLight removida" % label)
		_check(room.get_node_or_null("RearLight") == null, "%s: RearLight (clarão do centro do teto) removida" % label)
		_check(room.get_node_or_null("ReceptionDesk/DeskLamp") != null, "%s: abajur mantido" % label)
		var director = scene.director
		var panels: Array[Light3D] = room.get_node("Decor").panel_lights()
		_check(panels.size() == 2, "%s: dois plafons" % label)
		var clean := director != null
		for light in director.lights:
			clean = clean and is_instance_valid(light) and not light.is_queued_for_deletion()
			clean = clean and light.name not in ["CeilingLight", "RearLight"]
		_check(clean, "%s: o diretor não guarda referência nula nem à luz removida" % label)
		for panel in panels:
			_check(director.lights.has(panel), "%s: %s sob o diretor" % [label, panel.get_parent().name])
		# Mesmos pontos de queda e volta: o diretor age pelos plafons.
		director.set_light_level(1.0)
		director.lights_now()
		await _frames(2)
		var lit: float = panels[0].light_energy
		_check(lit > 0.0, "%s: plafon aceso" % label)
		director.light_level = 0.0
		await _frames(2)
		_check(panels[0].light_energy == 0.0, "%s: apagão derruba o plafon" % label)
		_check(director.room_brightness() == 0.0, "%s: brilho da sala segue o apagão" % label)
		director.light_level = 1.0
		director.flicker(0.3, 0.9, true)
		await _frames(8)
		_check(not is_equal_approx(panels[0].light_energy, lit) or not is_equal_approx(panels[1].light_energy, lit),
			"%s: sustos piscam os plafons" % label)
		await _frames(30)
		scene.queue_free()
		await _frames(3)
	Presenter.dia_em_andamento = null


func _day_five() -> void:
	var scene: Node = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(3)
	var room: Node3D = scene.get_node("RoomViewport/Room")
	_check(room.get_node_or_null("CeilingLight") == null, "Dia 5: CeilingLight removida")
	_check(room.get_node_or_null("RearLight") == null, "Dia 5: RearLight removida")
	var decor: Node3D = room.get_node("Decor")
	_check(decor.panels_enabled, "Dia 5: plafons ligados")
	var panels: Array[Light3D] = decor.panel_lights()
	_check(panels.size() == 2, "Dia 5: dois plafons com luz")
	for panel in decor.get_node("Lights").get_children():
		var lens := panel.get_node("Diffuser") as MeshInstance3D
		_check(lens != null and lens.visible and lens.is_visible_in_tree(), "Dia 5: difusor visível")
		_check(lens.material_override != null and lens.material_override.emission_enabled,
			"Dia 5: difusor emissivo")
		var light := panel.get_node("Light") as OmniLight3D
		_check(light.visible and light.light_energy > 0.0 and not light.shadow_enabled,
			"Dia 5: luz acesa e sem sombra")
		_check(is_equal_approx(absf(panel.position.x), 1.6) and is_equal_approx(panel.position.y, 3.575)
			and is_equal_approx(panel.position.z, -4.0),
			"Dia 5: plafon na mesma posição dos Dias 1–4")
		_check(panel.find_children("*", "CollisionObject3D", true, false).is_empty(), "Dia 5: plafon sem colisor")
		# O difusor fica abaixo do teto (3,6 m aproximadamente) e acima da cabeça em pé.
		var top: float = panel.position.y + 0.0075 + 0.0175
		_check(top < 3.65, "Dia 5: plafon não atravessa o teto")
		_check(panel.position.y - 0.03 > scene.STANDING_HEAD + 1.2, "Dia 5: plafon acima da cabeça em pé")
	_check(scene.panel_flicker != null, "Dia 5: pisca dos plafons ativo")
	# Energia total dos plafons no Dia 5 abaixo da dos Dias 1–4 (sem o fator 0,7 nas luzes antigas).
	_check(panels[0].light_energy <= decor.PANEL_LIGHT_ENERGY, "Dia 5: plafon não mais forte que nos Dias 1–4")
	scene.queue_free()
	await _frames(3)


## Corre `seconds` de tempo simulado e devolve {levels: [[t, level]], transitions: [t]}.
func _simulate(seed_value: int, seconds: float) -> Dictionary:
	var light := OmniLight3D.new()
	light.light_energy = 2.0
	var mat := StandardMaterial3D.new()
	mat.emission_energy_multiplier = 0.9
	light.set_meta("diffuser", mat)
	light.set_meta("diffuser_energy", 0.9)
	var lights: Array[Light3D] = [light]
	var flicker := Flicker.new()
	flicker.setup(lights, seed_value)
	var step := 1.0 / 60.0
	var t := 0.0
	var last := flicker.level
	var transitions: Array[float] = []
	var out := {"min": 1.0, "max_blackout": 0.0, "dips": 0, "synced": true, "ends_at_base": false,
		"transitions": transitions}
	var blackout_start := -1.0
	while t < seconds:
		flicker.advance(step)
		t += step
		if not is_equal_approx(flicker.level, last):
			transitions.append(t)
			if last == 1.0:
				out["dips"] += 1
			last = flicker.level
		out["min"] = minf(out["min"], flicker.level)
		# Luz e emissivo andam juntos.
		var expected := flicker.level
		if not (is_equal_approx(light.light_energy, 2.0 * expected)
				and is_equal_approx(mat.emission_energy_multiplier, 0.9 * expected)):
			out["synced"] = false
		if flicker.level == 0.0:
			if blackout_start < 0.0:
				blackout_start = t
			out["max_blackout"] = maxf(out["max_blackout"], t - blackout_start + step)
		else:
			blackout_start = -1.0
	out["ends_at_base"] = flicker.level == 1.0 or last != 1.0
	flicker.free()
	light.free()
	return out


func _flicker_unit() -> void:
	var first := _simulate(1234, 600.0)
	var again := _simulate(1234, 600.0)
	_check(first["dips"] >= 30, "Com semente fixa há quedas (%d em 10 min)" % first["dips"])
	_check(first["transitions"] == again["transitions"], "Mesma semente, mesma sequência")
	_check(first["transitions"] != _simulate(99, 600.0)["transitions"], "Sementes diferentes divergem")
	_check(first["synced"], "Luz e emissivo andam juntos")
	_check(first["min"] > 0.0 or first["max_blackout"] <= 0.2 + 0.02, "Apagão total <= 0,2 s")
	for seed_value in [1, 2, 3, 7, 42, 1234, 99999]:
		var run := _simulate(seed_value, 600.0)
		var times: Array = run["transitions"]
		var worst := 0
		for i in times.size():
			var count := 0
			for j in range(i, times.size()):
				if times[j] - times[i] < 1.0:
					count += 1
			worst = maxi(worst, count)
		_check(worst <= Flicker.MAX_TRANSITIONS_PER_SECOND,
			"Semente %d: no máximo 3 transições por segundo (pior %d)" % [seed_value, worst])
		_check(run["max_blackout"] <= Flicker.MAX_BLACKOUT + 1.0 / 60.0,
			"Semente %d: apagão total <= 0,2 s (%.3f)" % [seed_value, run["max_blackout"]])
		_check(run["dips"] >= 30, "Semente %d: quedas esparsas, mas presentes" % seed_value)
		# Esparso: no máximo uma queda por 4 s em média (aceso a maior parte do tempo).
		_check(run["dips"] <= 600.0 / Flicker.MIN_WAIT * 2.0, "Semente %d: não é estroboscópico" % seed_value)
	_check(first["ends_at_base"], "Volta ao nível base")


func _flicker_pause() -> void:
	var light := OmniLight3D.new()
	light.light_energy = 2.0
	root.add_child(light)
	var lights: Array[Light3D] = [light]
	var flicker := Flicker.new()
	root.add_child(flicker)
	flicker.setup(lights, 5)
	flicker.process_mode = Node.PROCESS_MODE_PAUSABLE
	paused = true
	var before := flicker.level
	await _frames(60 * 20)
	_check(flicker.level == before and is_equal_approx(light.light_energy, 2.0),
		"Na pausa o pisca fica parado")
	paused = false
	var moved := false
	for frame in 60 * 20:
		await process_frame
		if flicker.level != 1.0:
			moved = true
			break
	_check(moved, "Fora da pausa o pisca volta a rodar")
	flicker.queue_free()
	light.queue_free()
	await _frames(2)
