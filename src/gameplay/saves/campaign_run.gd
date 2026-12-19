extends Node
## Coordena campanha persistida, jogo sem slot e tentativas de replay.

class Replay:
	var origin_slot: int
	var checkpoint: String
	var initial_history: Array
	var result: Dictionary = {}

	func _init(id: int, entry: String, history_at_entry: Array) -> void:
		origin_slot = id
		checkpoint = entry
		initial_history = history_at_entry.duplicate(true)

const PROLOGUE_SCENE := "res://src/gameplay/prologue/prologue.tscn"
const TUTORIAL_SCENE := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
## Tutorial do corte do Prólogo (sem a introdução antiga); também abre ao continuar um save nele.
const TUTORIAL_AFTER_PROLOGUE_SCENE := "res://src/gameplay/prologue/tutorial_after_prologue.tscn"
const RECEPTION_SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const URBAN_MENU_SCENE := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const RECEPTION_SCRIPT := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const CAMPAIGN_DAYS: Array[DayScheduleConfig] = [
	preload("res://src/gameplay/schedules/campaign/campaign_day1.tres"),
	preload("res://src/gameplay/schedules/campaign/campaign_day2.tres"),
	preload("res://src/gameplay/schedules/day3.tres"),
	preload("res://src/gameplay/schedules/day4.tres"),
]
const PROLOGUE := CampaignSaveStore.CHECKPOINTS[0]
const TUTORIAL := CampaignSaveStore.CHECKPOINTS[1]
const FIRST_DAY := CampaignSaveStore.CHECKPOINTS[2]
# D5-FINAL: entrada, conclusão e cenas do Dia 5 ficam em day5_campaign.gd.
const Day5Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")

var slot: int:
	get: return _data.get("slot", 0)
var checkpoint: String:
	get: return _replay.checkpoint if is_replay() else _data.get("checkpoint", "")
var _store: CampaignSaveStore
var _data: Dictionary = {}
var _launch_pending := false
var _replay: Replay
var _replay_return_slot := 0


func _ready() -> void:
	get_tree().scene_changed.connect(_on_scene_changed)


func is_active() -> bool:
	return is_replay() or not _data.is_empty()


func is_replay() -> bool:
	return _replay != null


func get_checkpoint_day() -> int:
	var index := CampaignSaveStore.CHECKPOINTS.find(checkpoint)
	return maxi(0, index - CampaignSaveStore.Format.FIRST_DAY_INDEX + 1)


func schedule_for_day(day: int) -> DayScheduleConfig:
	if day < 1 or day > CAMPAIGN_DAYS.size():
		return null
	return CAMPAIGN_DAYS[day - 1]


func history() -> Array:
	var results: Array = _replay.initial_history if is_replay() else _data.get("day_results", [])
	return results.duplicate(true)


func is_checkpoint_available(entry: String) -> bool:
	var path := _scene_for(entry)
	return not path.is_empty() and ResourceLoader.exists(path, "PackedScene")


func replay_stages(id: int, store: CampaignSaveStore) -> Dictionary:
	var origin := _load_replay_origin(id, store)
	if origin.error != OK:
		return origin
	var stages := {}
	for entry in CampaignSaveStore.CHECKPOINTS:
		var problem := _replay_stage_problem(origin.data, entry)
		if problem.is_empty() and _load_replay_scene(entry) == null:
			problem = "Não foi possível carregar esta etapa."
		stages[entry] = problem
	return {"error": OK, "stages": stages}


func start_replay(id: int, entry: String, store: CampaignSaveStore) -> Dictionary:
	if is_active() or _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	var origin := _load_replay_origin(id, store)
	if origin.error != OK:
		return origin
	var problem := _replay_stage_problem(origin.data, entry)
	if not problem.is_empty():
		return _failure(ERR_UNAVAILABLE, problem)
	var snapshot := CampaignSaveStore.snapshot_from_validated_save(origin.data, entry)
	var scene := _load_replay_scene(entry)
	if scene == null:
		return _failure(ERR_CANT_OPEN, "Não foi possível carregar esta etapa.")
	_replay = Replay.new(id, entry, snapshot.day_results)
	CampaignSaveStore.set_replay_write_blocked(true)
	_launch_pending = true
	var error := get_tree().change_scene_to_packed(scene)
	if error != OK:
		_replay = null
		CampaignSaveStore.set_replay_write_blocked(false)
		_launch_pending = false
		return _failure(error, "Não foi possível carregar esta etapa.")
	return {"error": OK}


func restore_replay_attempt() -> void:
	if is_replay():
		_replay.result.clear()
		get_node("/root/CampaignState").restore_history(history())


func return_from_replay() -> void:
	if not is_replay() or _transition_pending():
		return
	_launch_pending = true
	var error := get_tree().change_scene_to_file(URBAN_MENU_SCENE)
	if error != OK:
		_launch_pending = false
		_offer_return_retry(error)
		return
	_replay_return_slot = _replay.origin_slot
	get_tree().paused = false
	get_node("/root/Dialogue").clear_dialogue()
	get_node("/root/Audio").stop_loop()


func take_replay_return_slot() -> int:
	var id := _replay_return_slot
	_replay_return_slot = 0
	return id


func _load_replay_origin(id: int, store: CampaignSaveStore) -> Dictionary:
	var result := store.load_slot(id)
	if result.error != OK:
		var failure := _failure(result.error, "Não foi possível recuperar o contexto da campanha.")
		failure.detail = result.message
		return failure
	if not result.data.completed:
		return _failure(ERR_UNAVAILABLE, "Este save não permite selecionar etapas.")
	return result


func _replay_stage_problem(data: Dictionary, entry: String) -> String:
	if entry == PROLOGUE or not is_checkpoint_available(entry):
		return "Esta etapa ainda não está disponível."
	if CampaignSaveStore.snapshot_from_validated_save(data, entry).is_empty():
		return "Histórico inicial indisponível."
	return ""


func _load_replay_scene(entry: String) -> PackedScene:
	var scene := load(_scene_for(entry)) as PackedScene
	return scene if scene and scene.can_instantiate() else null


func _offer_return_retry(error: Error) -> void:
	push_warning("Retorno do replay · %s" % error_string(error))
	var dialog := AcceptDialog.new()
	dialog.title = "Seleção de etapas"
	dialog.dialog_text = "Não foi possível voltar à seleção de etapas."
	dialog.ok_button_text = "Tentar novamente"
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	dialog.confirmed.connect(func() -> void:
		dialog.queue_free()
		return_from_replay()
	)
	dialog.canceled.connect(dialog.queue_free)
	get_tree().current_scene.add_child(dialog)
	dialog.popup_centered()


func continue_slot(id: int, store: CampaignSaveStore = null) -> Dictionary:
	if is_replay():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	if store == null:
		store = CampaignSaveStore.new()
	var result := store.load_slot(id)
	# Continuar no tutorial abre a mesma variante do fim do Prólogo, sem a introdução antiga.
	var after_prologue: bool = result.error == OK and result.data.checkpoint == TUTORIAL
	return _launch(store, result, null, after_prologue)


func start_new_campaign(id: int, store: CampaignSaveStore) -> Dictionary:
	if _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	var prologue_scene := load(PROLOGUE_SCENE) as PackedScene
	if prologue_scene == null or not prologue_scene.can_instantiate():
		return _failure(ERR_UNAVAILABLE, "Não foi possível abrir o prólogo.")
	return _launch(store, store.create_campaign(id), prologue_scene)


## Fim do Prólogo: confirma o tutorial e troca a cena direto, sem SceneTransition. A cena recebida
## pode ser uma variante do tutorial; ela assume o caminho oficial, usado pelo reinício do turno.
func enter_tutorial(packed: PackedScene) -> Dictionary:
	if not is_active() or is_replay() or _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	if packed == null or not packed.can_instantiate():
		return _failure(ERR_CANT_OPEN, "Não foi possível abrir o tutorial.")
	if checkpoint != TUTORIAL:
		var saved := _advance(PROLOGUE, TUTORIAL)
		if saved.error != OK:
			return saved
	var scene := packed.instantiate()
	scene.scene_file_path = TUTORIAL_SCENE
	var error := get_tree().change_scene_to_node(scene)
	if error != OK:
		scene.free()
		return _failure(error, "Não foi possível abrir o tutorial.")
	_launch_pending = true
	return {"error": OK}


## Entrada explícita para desenvolvimento: promove um slot do prólogo sem exibi-lo.
func start_development_tutorial(id: int, store: CampaignSaveStore) -> Dictionary:
	if not OS.is_debug_build():
		return _failure(ERR_UNAVAILABLE, "O atalho do tutorial é exclusivo de desenvolvimento.")
	if _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	var current := store.load_slot(id)
	if current.error != OK:
		return current
	if current.data.checkpoint != CampaignSaveStore.CHECKPOINTS[0]:
		return _failure(ERR_INVALID_PARAMETER, "O slot precisa estar no prólogo para iniciar o teste.")
	return _launch(store, store.register_checkpoint(id, TUTORIAL))


func enter_first_day() -> Dictionary:
	return _advance(TUTORIAL, FIRST_DAY)


func finish_shift(day_result: Dictionary) -> Dictionary:
	var day: Variant = day_result.get("day")
	# D5-FINAL: o Dia 5 conclui a campanha (só fuga; a captura não grava).
	if day is int and day == CampaignSaveStore.Format.FINAL_DAY:
		return Day5Campaign.complete(self, day_result)
	if not day is int or schedule_for_day(day) == null:
		return _failure(ERR_INVALID_PARAMETER, "Expediente fora do fluxo disponível.")
	if not CampaignSaveStore.Format.valid_day_result(day_result, day):
		return _failure(ERR_INVALID_DATA, "Informe o resultado consolidado do dia.")
	if not is_active():
		get_node("/root/CampaignState").publish_day(day_result)
		return {"error": OK}
	var index := int(day) + CampaignSaveStore.Format.FIRST_DAY_INDEX - 1
	var checkpoints := CampaignSaveStore.CHECKPOINTS
	return _advance(checkpoints[index], checkpoints[index + 1], day_result)


func _advance(from: String, to: String, day_result: Dictionary = {}) -> Dictionary:
	if is_replay():
		return _finish_replay_stage(from, day_result)
	if not is_active():
		return {"error": OK}
	if checkpoint != from:
		return _failure(ERR_INVALID_DATA, "O expediente atual não corresponde ao checkpoint do slot.")
	var result := _store.register_checkpoint(slot, to, day_result)
	if result.error == OK:
		_apply_confirmed(result.data)
	return result


func _finish_replay_stage(entry: String, day_result: Dictionary) -> Dictionary:
	if checkpoint != entry:
		return _failure(ERR_INVALID_DATA, "O resultado não corresponde à etapa do replay.")
	if not day_result.is_empty():
		_replay.result = day_result.duplicate(true)
		get_node("/root/CampaignState").publish_day(_replay.result)
	return {"error": OK}


func _launch(
	store: CampaignSaveStore,
	result: Dictionary,
	packed_scene: PackedScene = null,
	tutorial_after_prologue := false
) -> Dictionary:
	if result.error != OK:
		return result
	var data: Dictionary = result.data
	var entry: String = data.checkpoint
	var scene := _scene_for(entry)
	if scene.is_empty() or data.completed:
		var reason := (
			tr("A etapa %s ainda não está disponível nesta versão.") % _stage_name(entry)
			if not data.completed else "Selecione uma etapa da campanha concluída."
		)
		var unavailable := _failure(ERR_UNAVAILABLE, reason)
		unavailable.status = result.status
		return unavailable
	if _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	var error: Error
	if tutorial_after_prologue:
		error = _change_to_tutorial_after_prologue()
	elif packed_scene:
		error = get_tree().change_scene_to_packed(packed_scene)
	else:
		error = get_tree().change_scene_to_file(scene)
	if error != OK:
		return _failure(error, tr("Falha ao abrir a etapa %s.") % _stage_name(entry))
	_store = store
	_launch_pending = true
	_apply_confirmed(data)
	return result


## Como enter_tutorial: a variante assume o caminho oficial (sem ele, _on_scene_changed zeraria a
## campanha). Vinda do menu, não segura o último quadro, que seria o do menu.
func _change_to_tutorial_after_prologue() -> Error:
	var packed := load(TUTORIAL_AFTER_PROLOGUE_SCENE) as PackedScene
	if packed == null or not packed.can_instantiate():
		return ERR_CANT_OPEN
	var scene := packed.instantiate()
	scene.scene_file_path = TUTORIAL_SCENE
	scene.set("hold_last_frame", false)
	var error := get_tree().change_scene_to_node(scene)
	if error != OK:
		scene.free()
	return error


func _stage_name(entry: String) -> String:
	if entry == PROLOGUE:
		return tr("Prólogo")
	if entry == TUTORIAL:
		return tr("Tutorial")
	var day := entry.trim_prefix("day_")
	if entry.begins_with("day_") and day.is_valid_int():
		return tr("Dia %d") % day.to_int()
	return entry


func _apply_confirmed(data: Dictionary) -> void:
	_data = data.duplicate(true)
	get_node("/root/CampaignState").restore_history(_data.day_results)


func _scene_for(entry: String) -> String:
	if entry == PROLOGUE:
		return PROLOGUE_SCENE
	if entry == TUTORIAL:
		return TUTORIAL_SCENE
	# D5-FINAL: o estágio day_5 abre a recepção do Dia 5.
	if entry == Day5Campaign.STAGE:
		return Day5Campaign.RECEPTION_SCENE
	var day := CampaignSaveStore.CHECKPOINTS.find(entry) - CampaignSaveStore.Format.FIRST_DAY_INDEX + 1
	return RECEPTION_SCENE if schedule_for_day(day) else ""


func _transition_pending() -> bool:
	return _launch_pending or get_node("/root/SceneTransition").is_busy()


func _on_scene_changed() -> void:
	_launch_pending = false
	var scene := get_tree().current_scene
	# D5-FINAL: as cenas do Dia 5 mantêm a campanha (inclusive no reinício do Dia 5).
	var campaign_scenes: Array = [PROLOGUE_SCENE, TUTORIAL_SCENE, RECEPTION_SCENE]
	campaign_scenes.append_array(Day5Campaign.SCENES)
	if scene and scene.scene_file_path not in campaign_scenes:
		if is_replay():
			_replay = null
			CampaignSaveStore.set_replay_write_blocked(false)
		_store = null
		_data = {}
		get_node("/root/CampaignState").reset()
		load(RECEPTION_SCRIPT).clear_campaign_context()


static func _failure(error: Error, message: String) -> Dictionary:
	return {"error": error, "message": message}
