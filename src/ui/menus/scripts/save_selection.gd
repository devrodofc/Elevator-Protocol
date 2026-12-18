extends Control
## Painel reutilizável. Aceita metadados em memória e emite intenções sem gravar saves.

signal slot_requested(slot: int)
signal delete_requested(slot: int)
signal back_requested

const Card = preload("res://src/ui/menus/scripts/save_slot_card.gd")
const CHECKPOINT_LABELS := {
	"prologue": "Prólogo", "tutorial": "Tutorial",
	"day_1": "Dia 1", "day_2": "Dia 2", "day_3": "Dia 3", "day_4": "Dia 4", "day_5": "Dia 5",
}

const CHECKPOINT_INDICATORS := {
	"prologue": "P", "tutorial": "T",
	"day_1": "01", "day_2": "02", "day_3": "03", "day_4": "04", "day_5": "05",
}
const NAVIGATION := [
	&"ui_left", &"ui_right", &"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev", &"ui_accept",
]

var selected_slot: int:
	get: return _selected_slot

var _cards: Array[Card] = []
var _selected_slot := 0
var _confirming: Card
var _hover_slot := 0
var _keyboard := false
var _open_card: Card

@onready var _row: HBoxContainer = $Layout/Column/Elevators
@onready var _back: Button = $Layout/Column/Footer/Back


func _ready() -> void:
	for child in _row.get_children():
		var card := child as Card
		_cards.append(card)
		card.focused.connect(_select)
		card.doors_closed.connect(_finish_close)
		card.slot_pressed.connect(_request_slot)
		card.trash_pressed.connect(_open_confirmation)
		card.delete_confirmed.connect(_confirm_delete)
		card.delete_canceled.connect(_cancel_delete)
	_back.pressed.connect(func() -> void: back_requested.emit())
	_back.focus_entered.connect(_select.bind(0))
	if get_viewport() is Window:
		get_window().mouse_exited.connect(_clear_hover)
	visibility_changed.connect(_reset_opening)
	show_slots([])


func show_store(store: CampaignSaveStore, focus_slot := 1) -> void:
	show_slots(store.list_slots(), focus_slot)


func show_slots(metadata: Array[Dictionary], focus_slot := 1) -> void:
	set_feedback("")
	_confirming = null
	_reset_opening()
	var by_slot := {}
	for entry in metadata:
		by_slot[entry.get("slot")] = entry
	for index in _cards.size():
		var slot := index + 1
		var entry: Dictionary = by_slot.get(slot, {})
		var state: int = entry.get("status", CampaignSaveStore.Status.EMPTY)
		var occupied: bool = entry.get("occupied", state != CampaignSaveStore.Status.EMPTY)
		var checkpoint: String = entry.get("checkpoint", "")
		var label := _presentation(entry, state, checkpoint)
		var indicator := str(CHECKPOINT_INDICATORS.get(checkpoint, "?")) if occupied else "--"
		if entry.get("completed", false) and state in [
			CampaignSaveStore.Status.READY, CampaignSaveStore.Status.RECOVERED
		]:
			indicator = "OK"
		_cards[index].show_slot(
			slot, occupied, label.available, label.title, label.detail, label.warning,
			indicator, label.action
		)
	_sync_focus()
	if is_visible_in_tree():
		_cards[clampi(focus_slot, 1, _cards.size()) - 1].primary.grab_focus()


func set_feedback(message: String) -> void:
	$Layout/Column/Footer/Feedback.text = message


func _presentation(entry: Dictionary, state: int, checkpoint: String) -> Dictionary:
	var label := {
		"title": "Novo jogo", "detail": "", "available": true, "warning": false,
		"action": "Iniciar",
	}
	if state == CampaignSaveStore.Status.EMPTY:
		return label
	label.available = false
	label.action = ""
	match state:
		CampaignSaveStore.Status.CORRUPT:
			label.title = "Save corrompido"
		CampaignSaveStore.Status.INCOMPATIBLE:
			label.title = "Versão incompatível"
		CampaignSaveStore.Status.READY, CampaignSaveStore.Status.RECOVERED:
			var available := CampaignRun.is_checkpoint_available(checkpoint)
			var completed: bool = entry.get("completed", false)
			var stage: String = CHECKPOINT_LABELS.get(checkpoint, "Etapa desconhecida")
			label.title = "Campanha concluída" if completed else stage
			label.available = available or completed
			if completed:
				label.action = "Selecionar etapa"
				label.detail = stage
			elif available:
				label.action = "Continuar"
			else:
				label.detail = "Etapa indisponível"
			if state == CampaignSaveStore.Status.RECOVERED:
				if completed:
					label.detail = tr("%s · Backup recuperado") % tr(stage)
				else:
					label.detail = "Backup recuperado" if available else "Etapa indisponível · backup"
		_:
			label.title = "Save inacessível"
	label.warning = not label.available or state == CampaignSaveStore.Status.RECOVERED
	return label


func _reset_opening() -> void:
	_keyboard = false
	_hover_slot = 0
	_open_card = null
	for card in _cards:
		card.reset_doors()
		card.set_selected(false)
	if is_visible_in_tree() and _confirming:
		_refresh_opening()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		_keyboard = false
		_hover_slot = 0
		for card in _cards:
			if Rect2(Vector2.ZERO, card.size).has_point(card.make_input_local(event).position):
				_hover_slot = card.slot
				break
		_refresh_opening()
	elif (
		event is InputEventKey
		or event is InputEventJoypadButton
		or event is InputEventJoypadMotion
		# O analógico chega como ação (GamepadSupport).
		or event is InputEventAction
	):
		for action in NAVIGATION:
			if event.is_action_pressed(action, true):
				_use_keyboard()
				break


func _use_keyboard() -> void:
	var previous_hover := _hover_slot if not _keyboard else 0
	_keyboard = true
	if not _confirming and previous_hover > 0:
		_cards[previous_hover - 1].primary.grab_focus()
	elif get_viewport().gui_get_focus_owner() == null:
		if _confirming:
			_confirming.cancel.grab_focus()
		else:
			_cards[0].primary.grab_focus()
	_refresh_opening()


func _clear_hover() -> void:
	_hover_slot = 0
	_refresh_opening()


func _select(slot: int) -> void:
	_selected_slot = slot
	_refresh_opening()


func _refresh_opening() -> void:
	if not is_visible_in_tree():
		return
	var target := _selected_slot if _keyboard else _hover_slot
	if _confirming:
		target = _confirming.slot
	for card in _cards:
		card.set_selected(card.slot == target)
	# Aguarda o fechamento antes de revelar a outra cabine. Voltando ao mesmo
	# slot durante a transição, a porta inverte a partir da posição corrente.
	if _open_card:
		_open_card.set_open(_open_card.slot == target, target != 0)
	elif target > 0:
		_open_card = _cards[target - 1]
		_open_card.set_open(true)


func _finish_close(slot: int) -> void:
	if _open_card and _open_card.slot == slot:
		_open_card = null
		_refresh_opening()


func _request_slot(slot: int) -> void:
	if _confirming:
		return
	_select(slot)
	slot_requested.emit(slot)


func _open_confirmation(slot: int) -> void:
	if _confirming:
		return
	_confirming = _cards[slot - 1]
	_confirming.set_confirmation(true)
	_sync_focus()
	_confirming.cancel.grab_focus()
	_refresh_opening()


func _cancel_delete(slot: int) -> void:
	if _confirming == null or _confirming.slot != slot:
		return
	var card := _confirming
	_confirming = null
	card.set_confirmation(false)
	_sync_focus()
	card.trash.grab_focus()
	_refresh_opening()


func _confirm_delete(slot: int) -> void:
	if _confirming == null or _confirming.slot != slot:
		return
	_cancel_delete(slot)
	delete_requested.emit(slot)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	var audio := get_node_or_null(^"/root/Audio")
	if audio:
		audio.ui_cancel()
	if _confirming:
		_cancel_delete(_confirming.slot)
	else:
		back_requested.emit()


func _sync_focus() -> void:
	_back.disabled = _confirming != null
	for index in _cards.size():
		var card := _cards[index]
		var locked := _confirming != null and card != _confirming
		card.primary.focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
		card.trash.disabled = _confirming != null
		var body := card.focus_target()
		var up := card.trash if card.trash.visible and not card.confirming else body
		var left := _cards[maxi(0, index - 1)].focus_target()
		var right := _cards[mini(_cards.size() - 1, index + 1)].focus_target()
		body.focus_neighbor_left = body.get_path_to(left)
		body.focus_neighbor_right = body.get_path_to(card.confirm if card.confirming else right)
		body.focus_neighbor_top = body.get_path_to(up)
		body.focus_neighbor_bottom = body.get_path_to(_back)
		card.trash.focus_neighbor_bottom = card.trash.get_path_to(body)
		card.trash.focus_neighbor_left = card.trash.get_path_to(left)
		card.trash.focus_neighbor_right = card.trash.get_path_to(right)
		if card.confirming:
			for button in [card.cancel, card.confirm]:
				var other := card.confirm if button == card.cancel else card.cancel
				button.focus_next = button.get_path_to(other)
				button.focus_previous = button.get_path_to(other)
				button.focus_neighbor_top = NodePath(".")
				button.focus_neighbor_bottom = NodePath(".")
			card.cancel.focus_neighbor_left = NodePath(".")
			card.confirm.focus_neighbor_left = card.confirm.get_path_to(body)
			card.confirm.focus_neighbor_right = NodePath(".")
	_back.focus_neighbor_top = _back.get_path_to(_cards[0].focus_target())
