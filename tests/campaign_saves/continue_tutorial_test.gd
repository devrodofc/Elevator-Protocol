extends SceneTree
## Continuar um save no checkpoint tutorial abre a variante pós-Prólogo (sem a introdução antiga);
## o replay, o F6 e o atalho de desenvolvimento seguem com o tutorial_3d completo.
## qa="$(mktemp -d)"; ELEVATOR_QA_DIR="$qa" ELEVATOR_REPLAY_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" \
##   XDG_CONFIG_HOME="$qa/config" XDG_CACHE_HOME="$qa/cache" godot --headless --fixed-fps 60 \
##   --path . -s res://tests/campaign_saves/continue_tutorial_test.gd

const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const PROLOGUE := "res://src/gameplay/prologue/prologue.tscn"
const TUTORIAL := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const VARIANT := "res://src/gameplay/prologue/tutorial_after_prologue.tscn"
const GAME := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const AFTER_PROLOGUE := "res://src/gameplay/prologue/tutorial_after_prologue.gd"
const PLAIN := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"

var _checks := 0
var _failures := 0
var _store: CampaignSaveStore
var _dir: String
var _run: Node


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_test")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _test() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path() or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	_dir = isolated.path_join("continue_tutorial_saves")
	DirAccess.make_dir_recursive_absolute(_dir)
	_store = CampaignSaveStore.new(_dir)
	_run = root.get_node("CampaignRun")
	_check(await _continue_tutorial(), "cenário: continuar save no tutorial")
	_check(await _prologue_cut_holds_frame(), "cenário: corte do Prólogo mantém o quadro")
	_check(await _development_shortcut(), "cenário: atalho de desenvolvimento")
	_check(await _replay_tutorial(), "cenário: replay do tutorial")
	_check(await _standalone_tutorial(), "cenário: tutorial solto (F6)")
	print("CONTINUE_TUTORIAL_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _continue_tutorial() -> bool:
	_check(_store.create_campaign(1, true).error == OK, "fixture: save no checkpoint tutorial")
	var before := _bytes(1)
	_check(_run.continue_slot(1, _store).error == OK, "continuar aceita o save no tutorial")
	_check(_run._transition_pending(), "continuar marca a troca de cena como pendente")
	if not await _wait_scene(TUTORIAL):
		_check(false, "continuar abre o tutorial")
		return false
	var game := current_scene
	_check(game.get_script().resource_path == AFTER_PROLOGUE,
		"continuar usa a variante pós-Prólogo (tutorial_after_prologue.gd)")
	_check(game.scene_file_path == _run.TUTORIAL_SCENE, "a variante assume o caminho oficial")
	_check(game.tutorial_mode, "a variante está em modo tutorial")
	_check(not game.get("hold_last_frame"), "vindo do menu, não segura o último quadro")
	_check(game._shift_scene_path() == GAME, "o reinício do turno continua indo à recepção")
	for frame in 30:
		await process_frame
	_check(current_scene == game, "a variante segue como cena atual")
	_check(_run.is_active() and _run.slot == 1 and _run.checkpoint == "tutorial",
		"a campanha continua ativa no tutorial depois de alguns quadros")
	_check(not _run._transition_pending(), "a troca de cena foi concluída")
	_check(not game.hud.narration.visible, "sem a tela de narração")
	_check(game.hud.narration_label.text != Lines.INTRO_NARRATION[0],
		"a narração INTRO não é exibida")
	_check(not game._showing_intro_narration, "a introdução antiga não roda")
	_check(is_equal_approx(game.director.light_level, 1.0), "a sala chega iluminada")
	_check(game.marta.ground.visible, "Marta já está no balcão")
	_check(_bytes(1) == before, "continuar não altera o save")
	return await _leave()


## O corte do Prólogo (enter_tutorial) continua segurando o último quadro.
func _prologue_cut_holds_frame() -> bool:
	_check(_store.create_campaign(2).error == OK, "fixture: save no Prólogo")
	_check(_run.continue_slot(2, _store).error == OK, "continuar o Prólogo")
	if not await _wait_scene(PROLOGUE):
		return false
	for frame in 10:
		await process_frame
	_check(_run.enter_tutorial(load(VARIANT)).error == OK, "o corte do Prólogo entra no tutorial")
	if not await _wait_scene(TUTORIAL):
		return false
	var game := current_scene
	_check(game.get_script().resource_path == AFTER_PROLOGUE and game.get("hold_last_frame"),
		"vindo do Prólogo, a variante segura o último quadro")
	for frame in 10:
		await process_frame
	_check(_run.is_active() and _run.checkpoint == "tutorial", "o corte mantém a campanha")
	return await _leave()


## Atalho de desenvolvimento (_launch sem a variante) mantém o tutorial completo.
func _development_shortcut() -> bool:
	# São só 3 slots por diretório: o atalho usa um diretório próprio.
	var dev_dir := _dir + "_dev"
	DirAccess.make_dir_recursive_absolute(dev_dir)
	var dev_store := CampaignSaveStore.new(dev_dir)
	_check(dev_store.create_campaign(1).error == OK, "fixture: save no Prólogo para o atalho")
	_check(_run.start_development_tutorial(1, dev_store).error == OK, "atalho abre o tutorial")
	if not await _wait_scene(TUTORIAL):
		return false
	_check_full_intro(current_scene, "atalho de desenvolvimento")
	for frame in 30:
		await process_frame
	_check(current_scene.hud.narration_label.text == Lines.INTRO_NARRATION[0],
		"atalho de desenvolvimento: mostra a narração INTRO")
	_check(_run.is_active(), "atalho de desenvolvimento: campanha ativa")
	return await _leave()


func _replay_tutorial() -> bool:
	_check(_store.create_campaign(3, true).error == OK, "fixture: campanha para o replay")
	_check(_store.register_checkpoint(3, "day_1").error == OK, "fixture: Dia 1")
	for day in range(1, 5):
		_check(_store.register_checkpoint(3, "day_%d" % (day + 1), {"day": day}).error == OK,
			"fixture: consolida o Dia %d" % day)
	_check(_store.complete_campaign(3, {"day": 5, "story": {"pursuit": "escaped"}}).error == OK,
		"fixture: campanha concluída")
	_check(_run.start_replay(3, "tutorial", _store).error == OK, "replay do tutorial inicia")
	if not await _wait_scene(TUTORIAL):
		return false
	_check(_run.is_replay(), "replay ativo")
	_check_full_intro(current_scene, "replay")
	for frame in 30:
		await process_frame
	_check(current_scene.hud.narration_label.text == Lines.INTRO_NARRATION[0],
		"replay: mostra a narração INTRO")
	return await _leave()


func _standalone_tutorial() -> bool:
	_check(change_scene_to_file(TUTORIAL) == OK, "abre o tutorial solto (F6)")
	if not await _wait_scene(TUTORIAL):
		return false
	_check(not _run.is_active(), "F6 sem campanha")
	_check_full_intro(current_scene, "F6")
	for frame in 30:
		await process_frame
	_check(current_scene.hud.narration.visible
		and current_scene.hud.narration_label.text == Lines.INTRO_NARRATION[0],
		"F6: mostra a narração INTRO")
	return await _leave()


func _check_full_intro(game: Node, label: String) -> void:
	_check(game.get_script().resource_path == PLAIN and game.tutorial_mode,
		"%s: usa o tutorial_3d completo" % label)


func _wait_scene(path: String) -> bool:
	for frame in 1200:
		if current_scene and current_scene.scene_file_path == path:
			return true
		await process_frame
	return false


func _leave() -> bool:
	for frame in 600:
		if not _run._transition_pending():
			break
		await process_frame
	change_scene_to_file(URBAN)
	var left := await _wait_scene(URBAN)
	_check(left and not _run.is_active(), "voltar ao menu libera a campanha")
	for frame in 10:
		await process_frame
	return left


func _bytes(slot: int) -> String:
	return FileAccess.get_file_as_string(_dir.path_join("slot_%d.json" % slot))
