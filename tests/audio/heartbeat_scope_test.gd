extends SceneTree
## O batimento (C05) só toca na cena da Marta ensanguentada do Dia 2 e na perseguição do Dia 5.
## Nos Dias 1–4 fora do evento, mesmo com marta_heart/event_heart ligados, o nível fica em zero.
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/heartbeat_scope_test.gd

const RECEPTION := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const SCHEDULES := {
	1: "res://src/gameplay/schedules/campaign/campaign_day1.tres",
	2: "res://src/gameplay/schedules/campaign/campaign_day2.tres",
	3: "res://src/gameplay/schedules/day3.tres",
	4: "res://src/gameplay/schedules/day4.tres",
}

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(240).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _beats() -> int:
	return int(audio.sfx_count.get(&"C05", 0))


func _run() -> void:
	audio = root.get_node("Audio")
	for day in [1, 2, 3, 4]:
		await _reception(day)
	await _chase()
	print("HEARTBEAT_SCOPE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _reception(day: int) -> void:
	var presenter = load("res://src/gameplay/reception_25d/scripts/reception_presentation.gd")
	root.get_node("CampaignState").reset()
	presenter.dia_em_andamento = load(SCHEDULES[day])
	change_scene_to_file(RECEPTION)
	await scene_changed
	var scene := current_scene
	var director = scene.director
	var before := _beats()
	# Gatilhos antigos: Marta por perto, susto, falha. Fora do evento, nada de batimento.
	director.marta_arrival_heartbeat()
	director.event_heart = 0.9
	await _frames(90)
	check(director.ambience.heartbeat_level == 0.0, "dia %d fora do evento: nível zero" % day)
	check(_beats() == before, "dia %d fora do evento: nenhum C05" % day)
	if day == 2:
		# O evento (cena da Marta ensanguentada) liga a permissão.
		director.heartbeat_enabled = true
		await _frames(90)
		check(director.ambience.heartbeat_level > 0.0, "dia 2 no evento: nível ligado")
		check(_beats() > before, "dia 2 no evento: C05 toca")
		director.heartbeat_enabled = false
		director.marta_heart = 0.0
		director.event_heart = 0.0
		await _frames(120)
		var after := _beats()
		await _frames(120)
		check(director.ambience.heartbeat_level == 0.0 and _beats() == after, "dia 2 fim do evento: silêncio")
		director.heartbeat_enabled = true
		director.marta_heart = 0.8
		director.marta_gone()
		check(not director.heartbeat_enabled and director.marta_heart == 0.0, "marta_gone desliga o evento")
	var source := FileAccess.get_file_as_string("res://src/gameplay/reception_25d/scripts/reception_3d.gd")
	check(source.contains("director.heartbeat_enabled = session.day_number == 2"), "cena liga só no Dia 2")


func _chase() -> void:
	var scene: Node3D = load(DAY5).instantiate()
	root.add_child(scene)
	current_scene = scene
	await _frames(10)
	var chaser: Node = scene.chaser
	var base := _beats()
	await _frames(180)
	check(_beats() == base, "dia 5 antes da perseguição: sem C05")
	chaser.start()
	await _frames(240)
	var during := _beats() - base
	check(during >= 5, "dia 5 na perseguição: C05 toca (%d)" % during)
	chaser._set_state(chaser.State.ESCAPED)
	await _frames(10)
	var after := _beats()
	await _frames(240)
	check(_beats() == after, "dia 5 ao terminar a perseguição: silêncio")
