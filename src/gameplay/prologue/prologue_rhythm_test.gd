extends SceneTree
## Ritmo das falas do prólogo (P-03/P-04): depois do clique/Espaço/→ a próxima fala aparece sem
## esperar o `beat_seconds` da linha do tempo. Mede em quadros (60 FPS fixos, time_scale 1) e
## fixa que os instantes dos eventos da linha do tempo não mudam com os cliques.

const Lines = preload("res://src/gameplay/prologue/prologue_lines.gd")
## Limite de quadros do clique até a próxima fala (cabe no fade curto, TEXT_FADE = 15 quadros).
const MAX_FRAMES := 2
const PAIR_NAMES: Array[String] = [
	"Marta→pensamento", "pensamento→pensamento", "pensamento→Marta", "Marta→Marta"
]

var checks := 0
var failures := 0


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FALHA: ", label)


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_run")


func _run() -> void:
	var clean := await _play(-1)
	print("MEDIDA sem cliques: ", clean["events"])
	for delay in [0, 20]:
		var run := await _play(delay)
		for pair: Dictionary in run["pairs"]:
			print("MEDIDA clique+%d: %s = %d quadros" % [delay, pair["name"], pair["frames"]])
			check(
				pair["frames"] <= MAX_FRAMES,
				"%s (+%d): próxima fala em até %d quadros" % [pair["name"], delay, MAX_FRAMES]
			)
		check(run["pairs"].size() == 4, "quatro pares medidos (+%d)" % delay)
		print("MEDIDA eventos +%d: " % delay, run["events"])
		check(_relative(run["events"]) == _relative(clean["events"]), "eventos da linha do tempo nos mesmos quadros (+%d)" % delay)
		check(run["texts"] == Lines.spoken_texts(), "todas as falas, na ordem (+%d)" % delay)
	print("PROLOGUE_RHYTHM_RESULT checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


## Quadros relativos à 1ª fala (a rodada seguinte à primeira começa um quadro depois).
func _relative(events: Dictionary) -> Dictionary:
	var zero: int = events["said_1"]
	var out := {}
	for key: String in events:
		out[key] = events[key] - zero
	return out


func _press(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		root.push_input(event)


## Quantas falas a linha do tempo já soltou (`_said`; antes da correção, o tamanho da fila).
func _said(node: Node) -> int:
	var said: Variant = node.get("_said")
	return said if said != null else node._lines.size()


## delay < 0: ninguém clica; só observa a linha do tempo. delay >= 0: clica `delay` quadros depois
## de cada fala da Marta/pensamento que espera o jogador aparecer. Eventos: quadro de cada marco.
func _play(delay: int) -> Dictionary:
	var node: Node = load("res://src/gameplay/prologue/prologue.tscn").instantiate()
	node.time_scale = 1.0
	root.add_child(node)
	var total := Lines.spoken_texts().size()
	var events := {}
	var result := {"pairs": [], "events": events, "texts": []}
	var frame := 0
	var shown_idx := -1
	var shown_at := 0
	var click_idx := -1
	var click_frame := -1
	var first_marta := -1
	while frame < 60 * 300:
		await process_frame
		frame += 1
		if not events.has("marta_appears") and node.walk.t_look != INF:
			events["marta_appears"] = frame
		if not events.has("marta_visible") and node.marta.ground.visible:
			events["marta_visible"] = frame
		for n in range(1, total + 1):
			if _said(node) >= n and not events.has("said_%d" % n):
				events["said_%d" % n] = frame
		if not events.has("walk_end") and node.walk_time >= node.walk.end_time():
			events["walk_end"] = frame
		if delay < 0:
			if events.has("said_%d" % total) and events.has("walk_end"):
				break
			continue
		var line: int = node._line
		if line < node._lines.size():
			if first_marta < 0:
				first_marta = _first_marta(node)
			if line != shown_idx:
				shown_idx = line
				shown_at = frame
				result["texts"].append(node._lines[line]["text"])
				if click_idx >= 0 and line == click_idx + 1:
					var pair_i := click_idx - first_marta
					if pair_i >= 0 and pair_i < 4:
						result["pairs"].append({"name": PAIR_NAMES[pair_i], "frames": frame - click_frame})
					click_idx = -1
			var wait_ok: bool = node._waits_for_player(line) and frame - shown_at >= delay
			if wait_ok and click_idx < 0:
				if node._lines[line]["kind"] == Lines.MARTA and node.marta.paper.dialogue._is_typing():
					_press(&"ui_accept")  # completa a digitação, como no jogo
				else:
					click_idx = line
					click_frame = frame
					_press(&"ui_accept")
		if node.finished:
			break
	node.queue_free()
	await process_frame
	return result


func _first_marta(node: Node) -> int:
	for i in node._lines.size():
		if node._lines[i]["kind"] == Lines.MARTA:
			return i
	return -1
