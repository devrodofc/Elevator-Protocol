extends SceneTree
## Lançador de desenvolvimento. Usa slots separados dos saves da campanha definitiva.

const Store = preload("res://src/gameplay/saves/campaign_save_store.gd")
const DIRECTORY := "user://campaign_saves_development"


func _initialize() -> void:
	_launch.call_deferred()


func _launch() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.is_debug_build() or args.size() != 2 or not args[1].is_valid_int():
		printerr("Uso: -s res://tools/run_campaign.gd -- create|tutorial|continue SLOT")
		quit(2)
		return
	var store := Store.new(DIRECTORY)
	var run := root.get_node("CampaignRun")
	var id := int(args[1])
	var result: Dictionary
	match args[0]:
		"create":
			result = store.create_campaign(id)
		"tutorial":
			result = run.start_development_tutorial(id, store)
		"continue":
			result = run.continue_slot(id, store)
		_:
			printerr("Ação inválida. Use create, tutorial ou continue.")
			quit(2)
			return
	if result.error != OK:
		printerr(result.message)
		quit(1)
		return
	if not result.message.is_empty():
		print(result.message)
	print("Slot %d · %s" % [id, result.data.checkpoint])
	if args[0] == "create":
		quit()
