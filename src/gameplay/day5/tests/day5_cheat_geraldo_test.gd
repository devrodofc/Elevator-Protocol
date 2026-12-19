extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_cheat_geraldo_test.gd
## Homologação: o CheatMenu força a escolha do Geraldo ("S"/"X") e abre o Dia 5 (cena), e o final
## lê essa escolha. Também abre de dentro do próprio Dia 5 (o _can_use lê `desk` da cena).

const RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const FINALE := "res://src/gameplay/day5/scripts/day5_finale.gd"

var failures: int = 0
var checks: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _opened() -> bool:
	for frame in 900:
		if (
			current_scene
			and current_scene.scene_file_path == RECEPTION
			and not root.get_node("SceneTransition").is_busy()
		):
			return true
		await process_frame
	return false


func _run() -> void:
	TranslationServer.set_locale("pt_BR")
	var cheats: Node = root.get_node("CheatMenu")
	var state: Node = root.get_node("CampaignState")
	var finale: GDScript = load(FINALE)
	state.reset()
	var labels: Array[String] = []
	for button: Button in cheats.find_children("*", "Button", true, false):
		labels.append(button.text)
	_check(tr("Dia 5 · Geraldo S") in labels, "Botão Geraldo S")
	_check(tr("Dia 5 · Geraldo X") in labels, "Botão Geraldo X")

	var start := Node.new()
	root.add_child(start)
	current_scene = start
	cheats.go_to_day5_scene_with_geraldo("X")
	_check(await _opened(), "X abre o Dia 5 (cena)")
	_check(state.get_choice("geraldo_d4") == 999, "X gravado como 999")
	_check(finale.read_geraldo_choice(state) == "X", "Final lê X")

	await process_frame
	cheats.go_to_day5_scene_with_geraldo("S")
	var first := current_scene
	_check(await _opened() and current_scene != first, "S reabre o Dia 5 de dentro dele")
	_check(state.get_choice("geraldo_d4") == -1, "S gravado como -1")
	_check(finale.read_geraldo_choice(state) == "S", "Final lê S")

	await process_frame
	cheats.go_to_day5_scene_with_geraldo("Y")
	_check(state.get_choice("geraldo_d4") == -1, "Valor inválido ignorado")
	state.reset()
	print("DAY5_CHEAT_GERALDO_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
