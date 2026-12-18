extends RefCounted
## D5-FINAL: o Dia 5 na campanha, fora de campaign_run.gd e story_director.gd (que só ganham
## chamadas pontuais, marcadas "# D5-FINAL"). Estágio "day_5": entrada pela recepção do Dia 5,
## reinício só do Dia 5 (final ruim) e conclusão da campanha (finais de fuga).
## Sem autoloads por nome: o CampaignRun chega como parâmetro ou pela árvore.

const DAY := 5
const STAGE := "day_5"
const RECEPTION_SCENE := "res://src/gameplay/day5/scenes/day5_reception.tscn"
const SUBSOLO_SCENE := "res://src/gameplay/day5/scenes/day5.tscn"
## D5-CENA: epílogo dos finais de fuga na recepção (a jogadora sobe sozinha no E3).
const EPILOGUE_SCENE := "res://src/gameplay/day5/scenes/day5_epilogue.tscn"
## Destino dos finais de fuga até a sprint 43 (relatório e créditos definitivos).
const CREDITS_SCENE := "res://src/ui/menus/scenes/credits_roll.tscn"
const SCENES: Array[String] = [RECEPTION_SCENE, SUBSOLO_SCENE, EPILOGUE_SCENE]
const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const ENDING_NAMES := {
	Selector.Ending.GOOD: "good",
	Selector.Ending.INTERMEDIATE: "intermediate",
	Selector.Ending.BAD: "bad",
}


## Resultado do Dia 5 no formato do save (Format.valid_completion): o Dia 5 não tem atendimentos.
static func day_result(ending: int) -> Dictionary:
	var pursuit := "captured" if ending == Selector.Ending.BAD else "escaped"
	return {
		"day": DAY,
		"report": {},
		"story": {"pursuit": pursuit, "ending": ENDING_NAMES.get(ending, "")},
	}


## CampaignRun.finish_shift do Dia 5. Fora da campanha só publica; no replay devolve o resultado
## ao replay; numa campanha no estágio day_5, grava a conclusão (só fuga é aceita pelo save).
static func complete(run: Node, result: Dictionary) -> Dictionary:
	var format := CampaignSaveStore.Format
	if not format.valid_day_result(result, DAY):
		return {"error": ERR_INVALID_DATA, "message": "Informe o resultado consolidado do dia."}
	if not run.is_active():
		run.get_node(^"/root/CampaignState").publish_day(result)
		return {"error": OK}
	if run.is_replay():
		return run._finish_replay_stage(STAGE, result)
	if run.checkpoint != STAGE:
		return {
			"error": ERR_INVALID_DATA,
			"message": "O expediente atual não corresponde ao checkpoint do slot.",
		}
	var saved: Dictionary = run._store.complete_campaign(run.slot, result)
	if saved.error == OK:
		run._apply_confirmed(saved.data)
	return saved


## Ao abrir a recepção do Dia 5: num replay, cada tentativa parte do histórico inicial.
static func enter(tree: SceneTree) -> void:
	var run := tree.root.get_node_or_null(^"CampaignRun")
	if run and run.is_replay():
		run.restore_replay_attempt()


## Final ruim: só o Dia 5 recomeça, da recepção vazia. Nada é gravado; a campanha (e o histórico
## dos Dias 1–4) segue ativa porque as cenas do Dia 5 estão na lista do CampaignRun.
static func retry_day5(tree: SceneTree) -> void:
	_go(tree, RECEPTION_SCENE)


## Final de fuga concluído: grava a conclusão e segue para os créditos (ou volta do replay).
static func finish_day5(tree: SceneTree, ending: int) -> void:
	var run := tree.root.get_node_or_null(^"CampaignRun")
	if run:
		var saved: Dictionary = run.finish_shift(day_result(ending))
		if saved.error != OK:
			push_error("Dia 5: conclusão não gravada: %s" % saved.get("message", ""))
		if run.is_replay():
			run.return_from_replay()
			return
	_go(tree, CREDITS_SCENE)


static func _go(tree: SceneTree, path: String) -> void:
	var transition := tree.root.get_node_or_null(^"SceneTransition")
	if transition:
		transition.transition_to(path)
	else:
		tree.change_scene_to_file(path)
