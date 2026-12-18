extends SceneTree
## Sprint 45.1: efeitos da recepção e do telefone (A01–A08, D06 vidro). Testa estado, não som:
## qual efeito cada gatilho real dispara, quantas vezes e em que bus. Headless: nada é ouvido.
## godot --headless --fixed-fps 60 --path . -s res://tests/audio/sfx_reception_test.gd

const SCENE := "res://src/gameplay/reception_25d/tests/reception_service_fixture.tscn"
const Catalog := preload("res://autoload/audio/sfx_catalog.gd")

var checks := 0
var failures := 0
var audio: Node


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	create_timer(300).timeout.connect(func() -> void: quit(1))
	call_deferred("_run")


func _run() -> void:
	audio = root.get_node("Audio")
	_catalog()
	_api()
	await _desk()
	print("SFX_RECEPTION_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _count(id: StringName) -> int:
	return int(audio.sfx_count.get(id, 0))


## Todo id do catálogo aponta para arquivo existente, e todo recorte cabe no arquivo.
func _catalog() -> void:
	for id: StringName in Catalog.SFX:
		var entry: Dictionary = Catalog.SFX[id]
		for file: String in entry["files"]:
			var path := Catalog.DIR + file
			if file.begins_with("tratados/") and not ResourceLoader.exists(path):
				continue # tratados entram no lote em que são gerados (checados lá)
			check(ResourceLoader.exists(path), "%s: arquivo existe (%s)" % [id, path])
			var stream := load(path) as AudioStream
			if stream == null:
				continue
			for clip: Array in entry.get("clips", []):
				check(clip[0] >= 0.0 and clip[0] + clip[1] <= stream.get_length() + 0.01,
					"%s: recorte %s dentro de %.2f s" % [id, clip, stream.get_length()])
		if entry.get("loop", false):
			check(str(entry["files"][0]).get_extension() == "ogg", "%s: loop só em OGG" % id)


func _api() -> void:
	var player: AudioStreamPlayer = audio.play_id(&"A01")
	check(player != null and player.playing, "play_id toca")
	check(player.bus == &"SFX", "efeito no bus SFX (slider de efeitos)")
	check(player.process_mode == Node.PROCESS_MODE_PAUSABLE, "efeito de jogo pausa com a árvore")
	check(is_equal_approx(player.volume_db, Catalog.SFX[&"A01"]["db"]), "volume do catálogo")
	var ui: AudioStreamPlayer = audio.play_id(&"A01", 0.0, 1.0, true)
	check(ui.process_mode != Node.PROCESS_MODE_PAUSABLE, "efeito de interface toca na pausa")
	var clip: AudioStreamPlayer = audio.play_id(&"A03")
	check(clip.get_playback_position() >= 0.24, "recorte começa no início do trecho (A03 0,25 s)")
	check(audio.play_id(&"NAO_EXISTE") == null, "id ausente: nada toca, sem erro fatal")
	# Variações: nunca a mesma duas vezes seguidas.
	var last := ""
	var repeated := false
	for i in 12:
		var stream: AudioStream = audio.sfx_stream(&"C03")
		if stream.resource_path == last:
			repeated = true
		last = stream.resource_path
	check(not repeated, "variações de C03 não repetem em seguida")
	for p: AudioStreamPlayer in audio._game_sfx + audio._ui_sfx:
		p.stop()


func _desk() -> void:
	var scene: Node = load(SCENE).instantiate()
	scene.enable_departure = false
	scene.test_day = 1
	root.add_child(scene)
	await _frames(20)
	var desk: Node = scene.get_node("DeskService")
	# Painel: A01 teclas, A03 X, A02 confirmar (substituem o BotãoPressionado só no painel 3D).
	var before := {&"A01": _count(&"A01"), &"A02": _count(&"A02"), &"A03": _count(&"A03")}
	var botao_before := _botao_plays()
	desk._press_key(desk.buttons[3])
	check(_count(&"A01") == before[&"A01"] + 1, "tecla de andar: A01")
	desk._press_key(desk.buttons[-1])
	check(_count(&"A01") == before[&"A01"] + 2, "tecla S: A01")
	desk._press_key(desk.buttons[999])
	check(_count(&"A03") == before[&"A03"] + 1, "tecla X: A03")
	desk._press_key(desk.confirm)
	check(_count(&"A02") == before[&"A02"] + 1, "CONFIRMAR: A02")
	check(_botao_plays() == botao_before, "painel 3D não toca mais o BotãoPressionado")
	# Livro (A05) e prancheta (A04): abrir e devolver animados; fechamento imediato em silêncio.
	var modal: Node = desk.modal
	var opened := _count(&"A05_ABRIR")
	desk._open("book")
	check(_count(&"A05_ABRIR") == opened + 1, "abrir o livro: A05")
	var closed := _count(&"A05_FECHAR")
	modal.close()
	check(_count(&"A05_FECHAR") == closed + 1, "fechar o livro: A05")
	await _frames(40)
	var picked := _count(&"A04_PEGAR")
	desk._open("clipboard")
	check(_count(&"A04_PEGAR") == picked + 1, "pegar a prancheta: A04")
	var returned := _count(&"A04_DEVOLVER")
	modal.close(true)
	check(_count(&"A04_DEVOLVER") == returned, "fechamento imediato não soa")
	desk._open("clipboard")
	modal.close()
	check(_count(&"A04_DEVOLVER") == returned + 1, "devolver a prancheta: A04")
	# Telefone: A06 ao tirar do gancho, A07 ao desligar; repetir o mesmo estado não soa.
	var devices: Node = _find(scene, "set_off_hook")
	if devices == null:
		# A fixture usa a apresentação 2.5D (sem telefone): o script real, fora do quadro.
		devices = load("res://src/gameplay/reception_25d/scripts/desk_devices.gd").new()
		devices.process_mode = Node.PROCESS_MODE_DISABLED
		scene.add_child(devices)
	if devices:
		var up := _count(&"A06")
		var down := _count(&"A07")
		devices.set_off_hook(true)
		devices.set_off_hook(true)
		check(_count(&"A06") == up + 1, "atender: A06 uma vez")
		devices.set_off_hook(false)
		devices.set_off_hook(false)
		check(_count(&"A07") == down + 1, "desligar: A07 uma vez")
	# Relatório do turno: A08.
	var hud: Node = _find(scene, "show_report")
	if hud:
		var stamps := _count(&"A08")
		hud.show_report("RELATÓRIO")
		check(_count(&"A08") == stamps + 1, "relatório do turno: A08")
		hud.dismiss_report()
	# Portas de vidro (D06): som 3D filho da porta durante o movimento, cortado no fim.
	var door: Node3D = _find(scene, "_play_glass")
	check(door != null, "fixture tem porta automática")
	if door:
		door.reset_closed()
		var glass := _count(&"D06_VIDRO_ABRIR")
		door.open()
		check(_count(&"D06_VIDRO_ABRIR") == glass + 1, "porta de vidro abrindo: D06")
		var sound: Node = door._sound
		check(sound is AudioStreamPlayer3D and sound.get_parent() == door, "D06 é 3D, na porta")
		await _frames(60)
		check(not is_instance_valid(sound) or not sound.playing, "D06 acaba com a animação")
		door.close()
		check(audio.last_sfx.has(&"D06_VIDRO_FECHAR"), "porta de vidro fechando: D06")
	# Troca de cena: os sons 3D saem junto com ela.
	scene.queue_free()
	await _frames(3)
	var leftovers := 0
	for player in root.find_children("*", "AudioStreamPlayer3D", true, false):
		leftovers += 1
	check(leftovers == 0, "nenhum player 3D sobra depois da cena")


func _botao_plays() -> int:
	var count := 0
	for player: AudioStreamPlayer in audio._sfx:
		if player.stream == audio.BOTAO and player.playing:
			count += 1
	return count


func _find(node: Node, method: String) -> Node:
	if node.has_method(method):
		return node
	for child in node.get_children():
		var found := _find(child, method)
		if found:
			return found
	return null
