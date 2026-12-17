extends Node
## Liga o Prólogo à campanha: pré-carrega o tutorial enquanto a cena roda e corta para ele em
## `prologue_finished`. Sem um slot no checkpoint "prologue" (F6), não faz nada.

const TUTORIAL_SCENE := "res://src/gameplay/prologue/tutorial_after_prologue.tscn"

var _run: Node
var _tutorial: PackedScene
var _requested := false


func _ready() -> void:
	set_physics_process(false)
	_run = get_node_or_null("/root/CampaignRun")
	if _run == null or _run.is_replay() or _run.checkpoint != _run.PROLOGUE:
		return
	_requested = ResourceLoader.load_threaded_request(TUTORIAL_SCENE) == OK
	var prologue := get_parent()
	prologue.cut_on_finish = true
	prologue.prologue_finished.connect(_enter_tutorial)


## O corte é pedido no tick de física, antes do processamento do quadro. Pedida depois dele
## (o sinal sai de um timer), a troca só se completa no quadro seguinte e a Godot desenha um
## quadro sem cena nenhuma.
func _enter_tutorial() -> void:
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	var loading := _requested and ResourceLoader.load_threaded_get_status(
		TUTORIAL_SCENE
	) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
	if loading or _run._transition_pending():
		return
	set_physics_process(false)
	if _tutorial == null:
		_tutorial = _take_tutorial()
	var result: Dictionary = _run.enter_tutorial(_tutorial)
	if result.error != OK:
		_offer_retry(result.message)


func _take_tutorial() -> PackedScene:
	var scene: PackedScene = null
	if _requested:
		_requested = false
		scene = ResourceLoader.load_threaded_get(TUTORIAL_SCENE) as PackedScene
	return scene if scene else load(TUTORIAL_SCENE) as PackedScene


func _offer_retry(message: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.name = "CampaignSaveError"
	dialog.title = "Falha ao salvar"
	dialog.dialog_text = tr(message) + tr("\nA próxima etapa ainda não foi iniciada.")
	dialog.ok_button_text = "Tentar novamente"
	dialog.cancel_button_text = "Voltar ao menu"
	add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		dialog.hide()
		# Uma falha persistente pode abrir o próximo diálogo neste mesmo quadro.
		remove_child(dialog)
		dialog.queue_free()
		_enter_tutorial()
	, CONNECT_ONE_SHOT)
	dialog.canceled.connect(func() -> void:
		get_tree().change_scene_to_file(_run.URBAN_MENU_SCENE)
	)
	dialog.popup_centered()


func _exit_tree() -> void:
	# Saída antes do corte: recolhe o pedido já concluído para não deixá-lo pendurado.
	if _requested and ResourceLoader.load_threaded_get_status(
		TUTORIAL_SCENE
	) == ResourceLoader.THREAD_LOAD_LOADED:
		_requested = false
		ResourceLoader.load_threaded_get(TUTORIAL_SCENE)
