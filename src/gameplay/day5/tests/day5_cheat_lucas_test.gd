extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_cheat_lucas_test.gd
## Homologação da mochila de Lucas: o CheatMenu grava lucas_d2 ("S" = -1, "X" = 999) e abre o
## Dia 5 (cena). O CampaignState e o Subsolo leem essa escolha.

const RECEPTION := "res://src/gameplay/day5/scenes/day5_reception.tscn"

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
	var cheats: Node = root.get_node("CheatMenu")
	var state: Node = root.get_node("CampaignState")
	state.reset()
	var labels: Array[String] = []
	for button: Button in cheats.find_children("*", "Button", true, false):
		labels.append(button.text)
	_check("Dia 5 · Lucas S" in labels, "Botão Lucas S")
	_check("Dia 5 · Lucas X" in labels, "Botão Lucas X")

	var start := Node.new()
	root.add_child(start)
	current_scene = start
	cheats.go_to_day5_scene_with_lucas("S")
	_check(await _opened(), "S abre o Dia 5 (cena)")
	_check(state.get_choice("lucas_d2") == -1, "S gravado como -1")

	await process_frame
	cheats.go_to_day5_scene_with_lucas("X")
	_check(await _opened(), "X reabre o Dia 5")
	_check(state.get_choice("lucas_d2") == 999, "X gravado como 999")

	await process_frame
	cheats.go_to_day5_scene_with_lucas("Y")
	_check(state.get_choice("lucas_d2") == 999, "Valor inválido ignorado")
	_check(not state.has_choice("geraldo_d4"), "A escolha do Geraldo não é tocada")
	state.reset()
	print("DAY5_CHEAT_LUCAS_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
