extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_campaign_test.gd
## D5-FINAL, Parte D: o Dia 5 na campanha, com um save sintético em "day_5" (Dias 1–4 concluídos,
## Geraldo X) num diretório temporário. Continuar abre a recepção do Dia 5; o reinício do Dia 5
## mantém campanha, escolhas e arquivo; a captura não conclui; a fuga conclui a campanha e segue
## aos créditos; o replay oferece o estágio day_5; o Dia 4 segue indisponível; StoryDirector vai
## até o Dia 5.

const Campaign = preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
const Selector = preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const STORY := "res://src/gameplay/reception_25d/scripts/story_director.gd"

var failures: int = 0
var checks: int = 0
var _run: Node
var _state: Node
var _store: CampaignSaveStore
var _dir: String
var _finished: bool = false


func _initialize() -> void:
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_test")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _frames(count: int) -> void:
	for frame in count:
		await process_frame


func _bytes(slot: int) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(_dir.path_join("slot_%d.json" % slot))


func _settle() -> void:
	for frame in 600:
		if not root.get_node("SceneTransition").is_busy():
			break
		await process_frame
	await _frames(3)


## Prólogo → tutorial → Dias 1–4 concluídos → day_5, como a campanha grava.
func _synthetic_day5(slot: int) -> bool:
	var ok: bool = _store.create_campaign(slot).error == OK
	ok = ok and _store.register_checkpoint(slot, "tutorial").error == OK
	ok = ok and _store.register_checkpoint(slot, "day_1").error == OK
	var served := {1: 6, 2: 10, 3: 12, 4: 12}
	for day in range(1, 5):
		var story := {}
		if day == 4:
			story = {"choices": {"geraldo_d4": 999}}
		var result := {"day": day, "report": {"served": served[day]}, "story": story}
		ok = ok and _store.register_checkpoint(slot, "day_%d" % (day + 1), result).error == OK
	return ok


func _test() -> void:
	TranslationServer.set_locale("pt_BR")
	_run = root.get_node("CampaignRun")
	_state = root.get_node("CampaignState")
	var temp := DirAccess.create_temp("elevator-day5-campaign")
	if temp == null:
		quit(2)
		return
	_dir = temp.get_current_dir()
	_store = CampaignSaveStore.new(_dir)

	var story_constants: Dictionary = (load(STORY) as GDScript).get_script_constant_map()
	_check(story_constants.get("LAST_DAY") == 5, "StoryDirector vai até o Dia 5")
	_check(_run.is_checkpoint_available("day_5"), "Estágio day_5 disponível")
	_check(not _run.is_checkpoint_available("day_4"), "Dia 4 ainda indisponível nesta branch")

	_check(_synthetic_day5(1), "Save sintético em day_5")
	var before := _bytes(1)
	var receipt: Dictionary = _run.continue_slot(1, _store)
	_check(receipt.error == OK, "Continuar abre o Dia 5")
	await scene_changed
	await _frames(3)
	_check(current_scene.scene_file_path == Campaign.RECEPTION_SCENE, "Cena = recepção do Dia 5")
	_check(_run.is_active() and _run.checkpoint == "day_5", "Campanha ativa em day_5")
	_check(_run.get_checkpoint_day() == 5, "Dia da campanha = 5")
	_check(_state.get_choice("geraldo_d4") == 999, "Escolha do Geraldo restaurada")
	_check(_state.snapshots.size() == 4, "Histórico dos Dias 1–4 restaurado")
	var totals: Dictionary = _state.totals()

	# Final ruim: só o Dia 5 recomeça; nada é gravado e a campanha continua.
	_check(
		_run.finish_shift(Campaign.day_result(Selector.Ending.BAD)).error != OK,
		"Captura não conclui"
	)
	Campaign.retry_day5(self)
	await _settle()
	_check(current_scene.scene_file_path == Campaign.RECEPTION_SCENE, "Retry reabre a recepção")
	_check(current_scene.stage == 0, "Retry começa do início do Dia 5")
	_check(_run.is_active() and _run.checkpoint == "day_5", "Retry não reinicia a campanha")
	_check(_state.get_choice("geraldo_d4") == 999, "Retry preserva a escolha do Geraldo")
	_check(_state.totals() == totals, "Retry não duplica totais")
	_check(_bytes(1) == before, "Retry não grava o slot")

	# Descida ao Subsolo por troca de cena: a campanha continua.
	change_scene_to_file(Campaign.SUBSOLO_SCENE)
	await scene_changed
	await _frames(3)
	_check(_run.is_active(), "Subsolo mantém a campanha")

	# Fuga + X: conclui a campanha e segue aos créditos.
	Campaign.finish_day5(self, Selector.Ending.GOOD)
	var saved: Dictionary = _store.load_slot(1)
	_check(saved.error == OK and saved.data.completed, "Fuga conclui a campanha")
	_check(saved.data.day_results.size() == 5, "Cinco dias no save")
	var last: Dictionary = saved.data.day_results[4]
	_check(last.story.pursuit == "escaped" and last.story.ending == "good", "Resultado do Dia 5")
	await _settle()
	_check(current_scene.scene_file_path == Campaign.CREDITS_SCENE, "Créditos depois da fuga")
	_check(not _run.is_active(), "Campanha encerrada nos créditos")

	# Replay do estágio day_5 a partir do save concluído.
	var stages: Dictionary = _run.replay_stages(1, _store)
	_check(stages.error == OK and stages.stages.get("day_5", "x") == "", "Replay oferece day_5")
	_check(stages.stages.get("day_4", "") != "", "Replay ainda sem Dia 4")
	_check(_run.start_replay(1, "day_5", _store).error == OK, "Replay do Dia 5 abre")
	await scene_changed
	await _frames(3)
	_check(current_scene.scene_file_path == Campaign.RECEPTION_SCENE, "Replay na recepção do Dia 5")
	_check(_run.is_replay() and _state.get_choice("geraldo_d4") == 999, "Replay com o histórico")
	var completed := _bytes(1)
	Campaign.finish_day5(self, Selector.Ending.INTERMEDIATE)
	await scene_changed
	await _frames(3)
	_check(not _run.is_replay(), "Replay volta ao menu")
	_check(_bytes(1) == completed, "Replay não regrava o slot")
	_finished = true
	_finish()


func _finish() -> void:
	_check(_finished, "O cenário chegou ao fim")
	for file in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(file))
	print("DAY5_CAMPAIGN_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)
