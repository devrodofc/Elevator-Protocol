extends SceneTree
## Run with --headless --fixed-fps 60 --path <project>
##   -s res://src/gameplay/day5/tests/day5_lucas_backpack_test.gd
## Mochila ensanguentada de Lucas (roteiro v4.1, D5-03 / IDX-D504): só no corredor do Subsolo,
## se ele foi enviado a S no Dia 2 (lucas_d2 == -1). Recusado (999) ou sem registro: nada.
## É só cenário: sem colisão, interação, texto nem efeito no relatório, contadores ou finais.

const Selector := preload("res://src/gameplay/day5/endings/day5_ending_selector.gd")
const Campaign := preload("res://src/gameplay/day5/scripts/day5_campaign.gd")
const DAY5 := "res://src/gameplay/day5/scenes/day5.tscn"
const DAY_1 := {"day": 1, "report": {"served": 6, "errors": 0}}
const DAY_2_S := {
	"day": 2,
	"report": {"served": 10, "basement_dispatches": 2},
	"story": {"choices": {"lucas_d2": -1}, "uncertain_fate": true},
}
const DAY_2_X := {
	"day": 2,
	"report": {"served": 10, "basement_dispatches": 2},
	"story": {"choices": {"lucas_d2": 999}, "uncertain_fate": false},
}

var failures: int = 0
var checks: int = 0
var state: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	state = root.get_node("CampaignState")
	await _presence()
	await _save_and_continue()
	await _neutral_effects()
	print("DAY5_LUCAS_BACKPACK_RESULT checks=", checks, " failures=", failures)
	quit(1 if failures else 0)


## Monta o Subsolo do Dia 5 e devolve a cena (o chamador a libera).
func _build() -> Node3D:
	var scene: Node3D = load(DAY5).instantiate()
	root.add_child(scene)
	await process_frame
	return scene


func _backpack_of(scene: Node3D) -> Sprite3D:
	return scene.subsolo.get_node_or_null("MochilaDeLucas") as Sprite3D


func _free(scene: Node) -> void:
	scene.queue_free()
	await process_frame
	await process_frame


func _presence() -> void:
	state.reset()
	var scene := await _build()
	_check(_backpack_of(scene) == null, "Sem escolha registrada: sem mochila")
	var plain_count: int = scene.subsolo.get_child_count()
	await _free(scene)

	state.set_choice("lucas_d2", 999)
	scene = await _build()
	_check(_backpack_of(scene) == null, "Lucas recusado (999): sem mochila")
	_check(
		scene.subsolo.get_child_count() == plain_count, "Recusado: o Subsolo não ganha nenhum nó"
	)
	await _free(scene)

	state.set_choice("lucas_d2", -1)
	scene = await _build()
	var backpack := _backpack_of(scene)
	_check(backpack != null, "Lucas enviado (-1): mochila no Subsolo")
	_check(scene.subsolo.get_child_count() == plain_count + 1, "Só a mochila foi acrescentada")
	if backpack:
		_check("bloody_backpack" in backpack.texture.resource_path, "Usa a arte da mochila")
		_check(backpack.billboard == BaseMaterial3D.BILLBOARD_DISABLED, "Sem billboard")
		_check(backpack.shaded and backpack.layers == 1, "Sombreada, na camada 1 como os props")
		_check(backpack.get_parent() == scene.subsolo, "Fora dos slots de partes do corpo")
		_check(
			backpack.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"Sem colisão nem interação"
		)
		_check(
			backpack.get_children().is_empty() and not backpack.has_method("interact"), "Sem texto"
		)
		var at: Vector3 = backpack.position
		_check(
			at.x > -1.75 and at.x < -1.0 and at.z > 1.0 and at.z < 11.0,
			"No corredor, rente à parede"
		)
		_check(absf(at.x) > 1.0, "Fora da rota central (x = 0) do corredor")
		_check(
			(
				backpack.position.y > 0.0
				and backpack.global_position.y > scene.subsolo.global_position.y
			),
			"Base no chão"
		)
		# A rota até a sala e a de fuga ficam a mais de 1 m da mochila.
		var route_x: float = 0.0
		_check(absf(at.x - route_x) > 1.0, "Folga de 1 m da rota de perseguição")
		var slots: Node3D = scene.subsolo.get_node("PedacosDeNPC")
		var no_slot := true
		for marker: Marker3D in slots.slots():
			no_slot = (
				no_slot
				and (
					Vector2(marker.position.x, marker.position.z).distance_to(Vector2(at.x, at.z))
					> 0.9
				)
			)
		_check(no_slot, "Não sobrepõe as peças do corredor")
	# Estado normal: ela existe, mas a sala e a perseguição seguem como antes.
	_check(scene.room.step == scene.room.Step.WAITING, "Sala continua no início")
	await _free(scene)


func _save_and_continue() -> void:
	var directory := DirAccess.create_temp("elevator-lucas-backpack")
	var store := CampaignSaveStore.new(directory.get_current_dir())
	var checkpoints := CampaignSaveStore.CHECKPOINTS
	_check(store.create_campaign(1, true).error == OK, "Slot criado")
	_check(store.register_checkpoint(1, "tutorial").error == OK, "Tutorial")
	_check(store.register_checkpoint(1, "day_1").error == OK, "Dia 1 aberto")
	_check(store.register_checkpoint(1, "day_2", DAY_1).error == OK, "Dia 1 salvo")
	_check(store.register_checkpoint(1, "day_3", DAY_2_S).error == OK, "Dia 2 (Lucas S) salvo")
	_check(checkpoints.find("day_3") > 0, "Checkpoint do Dia 3 existe")
	# "Continuar": a campanha carrega o slot e reconstrói o CampaignState (campaign_run.gd).
	state.reset()
	var loaded: Dictionary = store.load_slot(1)
	_check(loaded.error == OK, "Slot carregado")
	state.restore_history(loaded.data.day_results)
	_check(state.get_choice("lucas_d2") == -1, "Escolha S sobrevive a salvar e continuar")
	var scene := await _build()
	_check(_backpack_of(scene) != null, "Mochila presente após salvar e continuar")
	await _free(scene)

	_check(store.delete_slot(1).error == OK, "Slot removido")
	_check(store.create_campaign(1, true).error == OK, "Slot X criado")
	for checkpoint: String in ["tutorial", "day_1"]:
		_check(store.register_checkpoint(1, checkpoint).error == OK, checkpoint)
	_check(store.register_checkpoint(1, "day_2", DAY_1).error == OK, "Dia 1 salvo (X)")
	_check(store.register_checkpoint(1, "day_3", DAY_2_X).error == OK, "Dia 2 (Lucas X) salvo")
	state.reset()
	state.restore_history(store.load_slot(1).data.day_results)
	_check(state.get_choice("lucas_d2") == 999, "Escolha X (999) sobrevive a salvar e continuar")
	scene = await _build()
	_check(_backpack_of(scene) == null, "Sem mochila após salvar e continuar com Lucas recusado")
	await _free(scene)
	store.delete_slot(1)


## Relatório, contadores e finais não dependem da mochila: iguais com Lucas S e com Lucas X.
func _neutral_effects() -> void:
	var results: Array[Dictionary] = []
	for lucas: int in [-1, 999]:
		state.reset()
		state.restore_history([DAY_1, DAY_2_S if lucas == -1 else DAY_2_X])
		var scene := await _build()
		var endings: Array = []
		for outcome: String in ["escaped", "captured"]:
			for geraldo: String in ["S", "X"]:
				endings.append(Selector.select(outcome, geraldo))
		var totals: Dictionary = state.totals()
		totals.erase("incerto")
		(
			results
			. append(
				{
					"totals": totals,
					"endings": endings,
					"results": [Campaign.day_result(1), Campaign.day_result(2)],
					"geraldo": state.get_choice("geraldo_d4"),
					"subsolo": scene.subsolo.get_child_count() - (1 if lucas == -1 else 0),
				}
			)
		)
		await _free(scene)
	_check(results[0] == results[1], "Relatório, contadores e finais idênticos com Lucas S e X")
	_check(results[0]["totals"]["subsolo"] == 2, "Contador de Subsolo vem só do relatório (2)")
