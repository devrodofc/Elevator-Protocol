extends Control
## Homologação visual isolada com o mesmo formato de metadados retornado pelo store.

const Selection = preload("res://src/ui/menus/scripts/save_selection.gd")
const URBAN_MENU := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"
const PRESETS := {
	"misturado": 0, "vazios": 1, "ocupados": 2, "alertas": 3, "progresso": 4,
}

@export_enum("Misturado", "Vazios", "Ocupados", "Alertas", "Progresso") var scenario := 0

@onready var _selection: Selection = $SaveSelection


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var preset: int = PRESETS.get(args[0], scenario) if not args.is_empty() else scenario
	_selection.back_requested.connect(func() -> void:
		get_tree().change_scene_to_file(URBAN_MENU)
	)
	_selection.show_slots(_fixtures(preset))


func _fixtures(preset: int) -> Array[Dictionary]:
	match preset:
		1:
			return []
		2:
			return [_slot(1, "tutorial"), _slot(2, "day_1"), _slot(3, "day_3")]
		3:
			return [
				_slot(1, "day_2", CampaignSaveStore.Status.RECOVERED),
				_slot(2, "", CampaignSaveStore.Status.CORRUPT),
				_slot(3, "", CampaignSaveStore.Status.INCOMPATIBLE),
			]
		4:
			var completed := _slot(3, "day_5")
			completed["completed"] = true
			return [_slot(1, "prologue"), _slot(2, "day_4"), completed]
	return [_slot(2, "day_2")]


func _slot(id: int, checkpoint: String, status := CampaignSaveStore.Status.READY) -> Dictionary:
	return {"slot": id, "occupied": true, "status": status, "checkpoint": checkpoint}
