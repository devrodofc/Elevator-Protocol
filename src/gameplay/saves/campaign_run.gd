extends Node
## Associação entre o slot persistido e a campanha em execução.

const TUTORIAL_SCENE := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const RECEPTION_SCENE := "res://src/gameplay/reception_25d/scenes/reception_3d.tscn"
const MENU_SCENE := "res://src/ui/menus/scenes/menu.tscn"
const URBAN_MENU_SCENE := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const CREDITS_SCENE := "res://src/ui/menus/scenes/end_screen.tscn"
const RECEPTION_SCRIPT := "res://src/gameplay/reception_25d/scripts/reception_3d.gd"
const CAMPAIGN_DAYS: Array[DayScheduleConfig] = [
	preload("res://src/gameplay/schedules/campaign/campaign_day1.tres"),
	preload("res://src/gameplay/schedules/campaign/campaign_day2.tres"),
	preload("res://src/gameplay/schedules/day3.tres"),
]
const TUTORIAL := CampaignSaveStore.CHECKPOINTS[1]
const FIRST_DAY := CampaignSaveStore.CHECKPOINTS[2]

var slot: int:
	get: return _data.get("slot", 0)
var checkpoint: String:
	get: return _data.get("checkpoint", "")
var _store: CampaignSaveStore
var _data: Dictionary = {}
var _from_urban := false
var _launch_pending := false


func _ready() -> void:
	get_tree().scene_changed.connect(_on_scene_changed)


func is_active() -> bool:
	return not _data.is_empty()


func get_checkpoint_day() -> int:
	var index := CampaignSaveStore.CHECKPOINTS.find(checkpoint)
	return maxi(0, index - CampaignSaveStore.Format.FIRST_DAY_INDEX + 1)


func schedule_for_day(day: int) -> DayScheduleConfig:
	if day < 1 or day > CAMPAIGN_DAYS.size():
		return null
	return CAMPAIGN_DAYS[day - 1]


func history() -> Array:
	var results: Array = _data.get("day_results", [])
	return results.duplicate(true)


func is_checkpoint_available(entry: String) -> bool:
	return not _scene_for(entry).is_empty()


func return_menu_scene() -> String:
	return URBAN_MENU_SCENE if _from_urban else MENU_SCENE


func continue_slot(id: int, store: CampaignSaveStore = null, from_urban := false) -> Dictionary:
	if store == null:
		store = CampaignSaveStore.new()
	return _launch(store, store.load_slot(id), from_urban)


## Entrada provisória até existir uma cena para o prólogo.
func start_new_campaign(id: int, store: CampaignSaveStore) -> Dictionary:
	if _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	var tutorial_scene := load(TUTORIAL_SCENE) as PackedScene
	if tutorial_scene == null or not tutorial_scene.can_instantiate():
		return _failure(ERR_UNAVAILABLE, "Não foi possível abrir o tutorial.")
	return _launch(store, store.create_campaign(id, true), true, tutorial_scene)


## Entrada explícita para desenvolvimento, enquanto não existe um prólogo jogável.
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
	if not day is int or day < 1 or day >= CampaignSaveStore.Format.FINAL_DAY:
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
	if not is_active():
		return {"error": OK}
	if checkpoint != from:
		return _failure(ERR_INVALID_DATA, "O expediente atual não corresponde ao checkpoint do slot.")
	var result := _store.register_checkpoint(slot, to, day_result)
	if result.error == OK:
		_apply_confirmed(result.data)
	return result


func _launch(
	store: CampaignSaveStore,
	result: Dictionary,
	from_urban := false,
	packed_scene: PackedScene = null
) -> Dictionary:
	if result.error != OK:
		return result
	var data: Dictionary = result.data
	var entry: String = data.checkpoint
	var scene := _scene_for(entry)
	if scene.is_empty() or data.completed:
		var reason := (
			"A etapa %s ainda não está disponível nesta versão." % entry
			if not data.completed else "Campanha concluída. A seleção de dias ainda não está disponível."
		)
		var unavailable := _failure(ERR_UNAVAILABLE, reason)
		unavailable.status = result.status
		return unavailable
	if _transition_pending():
		return _failure(ERR_BUSY, "Aguarde a transição de cena.")
	var error := (
		get_tree().change_scene_to_packed(packed_scene) if packed_scene
		else get_tree().change_scene_to_file(scene)
	)
	if error != OK:
		return _failure(error, "Falha ao abrir a etapa %s." % entry)
	_store = store
	_from_urban = from_urban
	_launch_pending = true
	_apply_confirmed(data)
	return result


func _apply_confirmed(data: Dictionary) -> void:
	_data = data.duplicate(true)
	get_node("/root/CampaignState").restore_history(_data.day_results)


func _scene_for(entry: String) -> String:
	match entry:
		TUTORIAL:
			return TUTORIAL_SCENE
		FIRST_DAY, "day_2", "day_3":
			return RECEPTION_SCENE
	return ""


func _transition_pending() -> bool:
	return _launch_pending or get_node("/root/SceneTransition").is_busy()


func _on_scene_changed() -> void:
	_launch_pending = false
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path not in [TUTORIAL_SCENE, RECEPTION_SCENE]:
		if scene.scene_file_path != CREDITS_SCENE:
			_from_urban = false
		_store = null
		_data = {}
		get_node("/root/CampaignState").reset()
		load(RECEPTION_SCRIPT).clear_campaign_context()


static func _failure(error: Error, message: String) -> Dictionary:
	return {"error": error, "message": message}
