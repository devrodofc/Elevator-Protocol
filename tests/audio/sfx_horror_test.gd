extends SceneTree
## Sprint 45.3: terror e ambiência (C01–C07). Camadas gravadas da ambiência da recepção seguem os
## mesmos níveis e gatilhos do diretor de terror; pausa e fim de cena param os loops; a risada da
## Marta só fecha a fala do ketchup (D2-13).
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/sfx_horror_test.gd

const AMBIENCE := "res://src/gameplay/reception_25d/scripts/ambience.gd"
const LINES := "res://src/gameplay/reception_25d/scripts/story_lines.gd"
const RECEPTION_3D := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(120).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _run() -> void:
	audio = root.get_node("Audio")
	await _ambience()
	_laugh()
	print("SFX_HORROR_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _seconds(seconds: float) -> void:
	await _frames(ceili(seconds * 60.0) + 2)


func _count(id: StringName) -> int:
	return int(audio.sfx_count.get(id, 0))


func _ambience() -> void:
	var ambience: Node = load(AMBIENCE).new()
	root.add_child(ambience)
	await _frames(2)
	check(ambience.recorded, "com o Audio: camadas gravadas ligadas")
	# Zumbido (C01): segue hum_level; some quando a luz cai a zero.
	ambience.hum_level = 0.8
	await _seconds(1.0)
	var hum: Node = audio.sfx_loop(ambience._key("hum"))
	check(hum != null and hum.playing and hum.get_parent() == ambience, "zumbido C01 em loop")
	check(hum.stream.loop, "C01 zumbido com loop ligado")
	ambience.hum_level = 0.0
	await _seconds(3.0)
	check(not audio.is_sfx_loop_playing(ambience._key("hum")), "luz apagada: zumbido para")
	# Batimento (C05): uma batida por ciclo do bpm, só com nível.
	var beats := _count(&"C05")
	await _seconds(1.5)
	check(_count(&"C05") == beats, "sem nível: sem batimento")
	ambience.heartbeat_bpm = 120.0
	ambience.heartbeat_level = 0.9
	await _seconds(3.0)
	var played := _count(&"C05") - beats
	check(played >= 5 and played <= 7, "120 bpm por 3 s: ~6 batidas (%d)" % played)
	ambience.heartbeat_level = 0.0
	await _seconds(3.0)
	var after := _count(&"C05")
	await _seconds(1.0)
	check(_count(&"C05") == after, "nível zero: batimento para")
	# Batidas no poço (C03): uma gravação por evento, sem a fila sintetizada.
	var knocks := _count(&"C03")
	ambience.knock(3)
	check(_count(&"C03") == knocks + 1 and ambience._knocks.is_empty(), "knock: uma variação C03")
	# Estática (C06): loop pelo tempo pedido.
	ambience.static_burst(0.4)
	check(audio.is_sfx_loop_playing(ambience._key("static")), "câmera perde sinal: C06")
	await _seconds(0.8)
	check(not audio.is_sfx_loop_playing(ambience._key("static")), "C06 acaba no tempo pedido")
	# Falhas de lâmpada (C01): estalos em rajada limitados (sem empilhar dezenas de cliques).
	var clicks := _count(&"C01_FLICKER")
	for i in 20:
		ambience.crackle(0.8)
	check(_count(&"C01_FLICKER") - clicks == 1, "rajada de crackle: um clique gravado")
	# Pausa: loops filhos da ambiência param com a árvore.
	ambience.hum_level = 0.8
	await _seconds(1.0)
	paused = true
	hum = audio.sfx_loop(ambience._key("hum"))
	check(hum != null and not hum.can_process(), "pausa: zumbido pausado")
	paused = false
	# stop() (fim do turno, cancelamento) e troca de cena.
	ambience.stop()
	await _seconds(0.5)
	check(not audio.is_sfx_loop_playing(ambience._key("hum")), "stop(): zumbido parado")
	var key: StringName = ambience._key("hum")
	ambience.queue_free()
	await _frames(2)
	check(audio.sfx_loop(key) == null, "fim da cena: loop liberado")


func _laugh() -> void:
	var reception: GDScript = load(RECEPTION_3D)
	var lines: Dictionary = load(LINES).END_LINES
	var ketchup: Array = lines[2].duplicate()
	var last := ketchup.size() - 1
	check(reception.ends_with_laugh(2, ketchup, last), "D2-13: risada na última fala do ketchup")
	var others := 0
	for i in last:
		if reception.ends_with_laugh(2, ketchup, i):
			others += 1
	check(others == 0, "risada só na última fala")
	check(not reception.ends_with_laugh(1, ketchup, last), "outro dia: sem risada")
	check(not reception.ends_with_laugh(2, ["Até amanhã."], 0), "Dia 2 sem o ketchup: sem risada")
	var refused: Array = load(LINES).LUCAS_D2_REFUSED.duplicate()
	check(not reception.ends_with_laugh(2, refused, refused.size() - 1),
		"D2-12 (recusado): sem risada")
