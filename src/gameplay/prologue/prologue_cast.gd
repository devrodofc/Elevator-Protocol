extends RefCounted
## Pedestres da rua do prólogo: só figuras genéricas e anônimas, sem personagens da história.
## Perfis já existentes no menu (PAPER direcional de npc_male_1/2/3 e npc_woman_1/2).

const LOOKS: Array[String] = [
	"res://src/ui/menus/assets/pedestrians/male_1.tres",
	"res://src/ui/menus/assets/pedestrians/male_2.tres",
	"res://src/ui/menus/assets/pedestrians/male_3.tres",
	"res://src/ui/menus/assets/pedestrians/woman_1.tres",
	"res://src/ui/menus/assets/pedestrians/woman_2.tres",
]


static func looks() -> Array:
	var result: Array = []
	for path in LOOKS:
		result.append(load(path))
	return result
