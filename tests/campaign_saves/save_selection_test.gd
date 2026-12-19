extends SceneTree
## Exercita os eventos de GUI e a leitura de metadados com saves isolados.

const PANEL := "res://src/ui/menus/scenes/save_selection.tscn"
const PREVIEW := "res://src/ui/menus/scenes/save_selection_preview.tscn"
const OPENING := "Content/Body/Display/Opening"
const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"

var _checks := 0
var _failures := 0
var _slots: Array[int] = []
var _deletions: Array[int] = []
var _backs := 0
var _viewport: SubViewport


func _initialize() -> void:
	# Os asserts comparam texto em português: pt_BR só nesta execução, sem gravar preferências.
	# Adiado: o _ready do Locale roda depois de _initialize e aplicaria o idioma salvo.
	root.get_node("Locale").call_deferred("apply_language", "pt_BR")
	call_deferred("_test")


func _test() -> void:
	var directory := DirAccess.create_temp("elevator-save-selection")
	if directory == null:
		quit(2)
		return
	var path := directory.get_current_dir()
	var store := CampaignSaveStore.new(path)
	_check(store.create_campaign(2).error == OK, "cria slot de teste")
	_check(store.register_checkpoint(2, "tutorial").error == OK, "prepara etapa jogável")
	var before := _files(path)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(640, 360)
	root.add_child(_viewport)
	var panel: Control = load(PANEL).instantiate()
	_viewport.add_child(panel)
	panel.slot_requested.connect(func(slot: int) -> void: _slots.append(slot))
	panel.delete_requested.connect(func(slot: int) -> void: _deletions.append(slot))
	panel.back_requested.connect(func() -> void: _backs += 1)
	panel.show_store(store)
	await process_frame
	await process_frame

	var row: HBoxContainer = panel.get_node("Layout/Column/Elevators")
	var first: Control = row.get_child(0)
	var second: Control = row.get_child(1)
	var third: Control = row.get_child(2)
	_check(row.get_child_count() == 3, "três instâncias")
	_check(_caption(first) == "Novo jogo" and _caption(second) == "Tutorial", "metadados do store")
	_check(not first.trash.visible and second.trash.visible and not third.trash.visible, "lixeiras")
	_check(panel.selected_slot == 1, "foco inicial no primeiro slot")
	_check(_viewport.gui_get_focus_owner() == first.primary, "foco capturado pelo botão")
	_check(absf(first.size.x - second.size.x) <= 1.0 and first.size.y == second.size.y,
		"dimensões equivalentes")
	_check(first.position.y == second.position.y and second.position.y == third.position.y,
		"alinhamento horizontal")
	_check(not first.get_global_rect().intersects(second.get_global_rect()) and
		not third.get_global_rect().intersects(second.get_global_rect()), "cabines sem sobreposição")
	_check(not second.primary.get_global_rect().intersects(second.trash.get_global_rect()),
		"lixeira e seleção com áreas independentes")

	_check(_aperture(first) == 0 and _aperture(second) == 0 and _aperture(third) == 0,
		"três portas fechadas mesmo com foco inicial")
	await _keyboard_path(panel, second)
	await _mouse_path(panel, first, second, third)
	await _states(panel, first, second, third)
	await _animated_layout(panel, row)
	_check(_files(path) == before, "exibir, selecionar e confirmar preservam principal e backups")
	_viewport.queue_free()
	await _return_to_menu()
	print("SAVE_SELECTION_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _keyboard_path(panel: Control, second: Control) -> void:
	_key(KEY_RIGHT)
	_check(panel.selected_slot == 2, "seta direita seleciona o próximo slot")
	_key(KEY_RIGHT)
	_check(panel.selected_slot == 3, "seta direita alcança o terceiro slot")
	_key(KEY_LEFT)
	_key(KEY_ENTER)
	_check(_slots == [2], "Enter solicita carregamento uma vez")
	_key(KEY_UP)
	_check(_viewport.gui_get_focus_owner() == second.trash, "seta para cima foca lixeira")
	_key(KEY_ENTER)
	await process_frame
	_check(second.confirming and _viewport.gui_get_focus_owner() == second.cancel,
		"lixeira abre confirmação com foco em Cancelar")
	_key(KEY_ENTER)
	_check(not second.confirming and _deletions.is_empty(), "Enter inicial cancela com segurança")
	_key(KEY_ENTER)
	await process_frame
	_key(KEY_RIGHT)
	_check(_viewport.gui_get_focus_owner() == second.confirm, "seta move foco para Excluir")
	_key(KEY_ENTER)
	_check(_deletions == [2] and _slots == [2], "confirmação emite só pedido de exclusão")
	_key(KEY_ENTER)
	_key(KEY_ESCAPE)
	_check(not second.confirming and _backs == 0, "primeiro Esc cancela confirmação local")
	_key(KEY_ESCAPE)
	_check(_backs == 1, "Esc fora da confirmação solicita retorno")


func _mouse_path(panel: Control, first: Control, second: Control, third: Control) -> void:
	await process_frame
	_move(third.primary.get_global_rect().get_center())
	_check(third.primary.is_hovered() and not second.primary.is_hovered(), "hover individual")
	_click(third.primary.get_global_rect().get_center())
	_check(_slots == [2, 3] and panel.selected_slot == 3, "clique dentro da cabine vazia")
	_click(first.get_global_rect().position + Vector2(4, 45))
	_check(_slots == [2, 3, 1], "a moldura também seleciona o slot exatamente uma vez")
	_click(second.trash.get_global_rect().get_center())
	await process_frame
	_check(second.confirming and not first.confirming and not third.confirming,
		"clique na lixeira substitui só o conteúdo do slot")
	_check(_slots == [2, 3, 1], "lixeira não solicita carregamento")
	_check(not second.cancel.get_global_rect().intersects(second.confirm.get_global_rect()),
		"ações locais da confirmação sem sobreposição")
	_click(second.cancel.get_global_rect().get_center())
	_check(not second.confirming and _caption(second) == "Tutorial", "clique restaura conteúdo")
	_click(panel.get_node("Layout/Column/Footer/Back").get_global_rect().get_center())
	_check(_backs == 2, "botão Voltar recebe clique")


func _states(panel: Control, first: Control, second: Control, third: Control) -> void:
	var alerts: Array[Dictionary] = [
		{"slot": 1, "status": CampaignSaveStore.Status.RECOVERED, "checkpoint": "day_2"},
		{"slot": 2, "status": CampaignSaveStore.Status.CORRUPT},
		{"slot": 3, "status": CampaignSaveStore.Status.INCOMPATIBLE},
	]
	panel.show_slots(alerts)
	await process_frame
	_check(_caption(first) == "Dia 2" and _detail(first) == "Backup recuperado", "recuperado")
	_check(_caption(second) == "Save corrompido" and _caption(third) == "Versão incompatível",
		"corrompido e incompatível têm rótulos distintos")
	_check(_indicator(first) == "02" and _indicator(second) == "?" and _indicator(third) == "?",
		"indicadores de campanha recuperada e saves inacessíveis")
	_check(_action(first).text == "Continuar" and _action(second).text.is_empty()
		and _action(third).text.is_empty(), "avisos não anunciam uma ação indisponível")
	var requests := _slots.size()
	_click(first.primary.get_global_rect().get_center())
	_click(second.primary.get_global_rect().get_center())
	_click(third.primary.get_global_rect().get_center())
	_check(_slots.size() == requests + 1 and _slots[-1] == 1, "só recuperado aceita ação primária")
	var progress: Array[Dictionary] = [
		{"slot": 1, "status": CampaignSaveStore.Status.READY, "checkpoint": "prologue"},
		{"slot": 2, "status": CampaignSaveStore.Status.READY, "checkpoint": "day_4"},
		{"slot": 3, "status": CampaignSaveStore.Status.READY, "checkpoint": "day_5",
			"completed": true},
	]
	panel.show_slots(progress)
	_check(_caption(first) == "Prólogo" and _detail(second) == "Etapa indisponível",
		"checkpoint indisponível recebe rótulo e status")
	_check(_action(first).text == "Continuar" and _detail(first).is_empty(),
		"save no prólogo pode ser continuado")
	_check(_caption(third) == "Campanha concluída", "concluído permanece distinto")
	_check(_detail(third).begins_with("Dia 5"), "concluído mantém o checkpoint no rodapé")
	_check(_indicator(first) == "P" and _indicator(second) == "04" and _indicator(third) == "OK",
		"progresso visível com as portas fechadas")
	_check(_action(third).text == "Selecionar etapa", "campanha concluída anuncia a seleção")
	requests = _slots.size()
	_key(KEY_ENTER)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	_check(_slots.size() == requests + 2 and _slots.slice(-2) == [1, 3],
		"prólogo e campanha concluída solicitam a ação; etapa indisponível não")


func _animated_layout(panel: Control, row: HBoxContainer) -> void:
	var first: Control = row.get_child(0)
	var second: Control = row.get_child(1)
	var third: Control = row.get_child(2)
	for resolution in [Vector2i(640, 360), Vector2i(960, 540), Vector2i(1280, 720),
		Vector2i(1920, 1080)]:
		_viewport.size = resolution
		var occupied: Array[Dictionary] = [
			{"slot": 2, "status": CampaignSaveStore.Status.READY, "checkpoint": "day_2"},
		]
		panel.show_slots(occupied)
		await process_frame
		var requests := _slots.size()
		var center: Vector2 = first.primary.get_global_rect().get_center()
		var outside := Vector2(1, 1)
		_move(center)
		await create_timer(0.12).timeout
		var moving := _aperture(first)
		_check(moving > 0 and moving < 1 and _action(first).modulate.a < 1,
			"abertura parcial esconde a ação até abrir espaço em %s" % resolution)
		_move(outside)
		await create_timer(0.03).timeout
		var reversing := _aperture(first)
		_check(reversing > 0 and reversing < moving, "inverte abertura sem saltar")
		_move(center)
		await create_timer(0.44).timeout
		_check(is_equal_approx(_aperture(first), 1) and _action(first).modulate.a == 1
			and _action(first).text == "Iniciar", "inverte fechamento e revela Iniciar")
		_check(_slots.size() == requests, "hover não emite pedidos")
		_key(KEY_RIGHT)
		var overlap := false
		for frame in 40:
			await process_frame
			overlap = overlap or (_aperture(first) > 0 and _aperture(second) > 0)
		_check(not overlap and _aperture(first) == 0 and is_equal_approx(_aperture(second), 1),
			"foco aguarda fechar a cabine anterior")
		_move(center)
		_move(third.primary.get_global_rect().get_center())
		_move(outside)
		await create_timer(0.4).timeout
		_check(_aperture(first) == 0 and _aperture(second) == 0 and _aperture(third) == 0,
			"saída rápida fecha todas apesar do foco residual")
		_click(second.trash.get_global_rect().get_center())
		_click(third.primary.get_global_rect().get_center())
		await create_timer(0.44).timeout
		_check(second.confirming and is_equal_approx(_aperture(second), 1)
			and _aperture(third) == 0 and _slots.size() == requests,
			"confirmação mantém a cabine aberta e bloqueia outros slots")
		_check(_viewport.gui_get_focus_owner() == second.cancel, "Cancelar retém o foco")
		_key(KEY_ESCAPE)
		await create_timer(0.65).timeout
		_check(not second.confirming and _aperture(second) == 0, "Esc libera a cabine")
		var bounds := Rect2(Vector2.ZERO, Vector2(resolution))
		_check(bounds.encloses(first.get_global_rect()) and bounds.encloses(third.get_global_rect())
			and not first.get_global_rect().intersects(second.get_global_rect())
			and not third.get_global_rect().intersects(second.get_global_rect()),
			"fileira alinhada e contida em %s" % resolution)
		for card in [first, second, third]:
			var opening: Control = card.get_node(OPENING)
			_check(opening.clip_contents and card.get_global_rect().encloses(opening.get_global_rect()),
				"abertura recortada dentro da moldura")


func _aperture(card: Control) -> float:
	var door: TextureRect = card.get_node(OPENING + "/DoorLeft")
	return -door.position.x / door.size.x


func _action(card: Control) -> Label:
	return card.primary.get_node("Action")


func _indicator(card: Control) -> String:
	return card.get_node("Content/Header/Indicator").text


func _return_to_menu() -> void:
	_check(change_scene_to_file(PREVIEW) == OK, "cena de homologação carrega")
	await scene_changed
	var panel: Control = current_scene.get_node("SaveSelection")
	_check(_caption(panel.get_node("Layout/Column/Elevators/Slot2")) == "Dia 2", "fixture padrão")
	var back: Button = panel.get_node("Layout/Column/Footer/Back")
	back.pressed.emit()
	await scene_changed
	_check(current_scene.scene_file_path == URBAN, "Voltar abre o menu urbano")
	_check(not root.get_node("CampaignRun").is_active(), "preview não associa campanha")


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		_viewport.push_input(event, true)


func _move(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	_viewport.push_input(motion, true)
	_viewport.update_mouse_cursor_state()


func _click(at: Vector2) -> void:
	_move(at)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		_viewport.push_input(event, true)


func _caption(card: Control) -> String:
	return card.get_node("Content/Body/Display/Status/Text/Caption").text


func _detail(card: Control) -> String:
	return card.get_node("Content/Body/Display/Status/Text/Detail").text


func _files(path: String) -> Dictionary:
	var files := {}
	for name in DirAccess.get_files_at(path):
		files[name] = FileAccess.get_file_as_bytes(path.path_join(name))
	return files


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(description)
