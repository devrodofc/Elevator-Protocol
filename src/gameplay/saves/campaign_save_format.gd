extends RefCounted

const VERSION := 1
const FINAL_CHECKPOINT := "day_5"
const CHECKPOINTS: Array[String] = [
	"prologue", "tutorial", "day_1", "day_2", "day_3", "day_4", FINAL_CHECKPOINT,
]
const FIRST_DAY_INDEX := 2
const FINAL_DAY := 5
const PURSUIT_KEY := "pursuit"
const PURSUIT_ESCAPED := "escaped"
const ENDING_KEY := "ending"
const ESCAPE_ENDINGS := ["good", "intermediate"]
const MAX_JSON_INTEGER := 9_007_199_254_740_991
const MAX_STORY_DEPTH := 16
const REPORT_COUNTERS: Array[String] = [
	"served", "errors", "warnings", "rescues", "disappearances",
	"basement_dispatches", "refusals", "missed_calls",
]
const REQUIRED_FIELDS := [
	"version", "slot", "created_at", "updated_at", "checkpoint", "completed",
	"day_results", "snapshots",
]


static func is_integer(value: Variant, minimum := 0) -> bool:
	return (
		(value is int or value is float) and is_finite(float(value))
		and value >= minimum and value <= MAX_JSON_INTEGER and value == floorf(value)
	)


static func validate(data: Dictionary, expected_slot: int) -> String:
	if data.size() != REQUIRED_FIELDS.size() or not data.has_all(REQUIRED_FIELDS):
		return "Campos do save ausentes ou desconhecidos."
	if not is_integer(data.version, 1) or data.version != VERSION:
		return "Versão de save inválida."
	if not is_integer(data.slot, 1) or data.slot != expected_slot:
		return "O identificador do arquivo não corresponde ao slot."
	if not is_integer(data.created_at, 1) or not is_integer(data.updated_at, int(data.created_at)):
		return "Datas do save inválidas."
	if not (data.checkpoint is String and data.completed is bool):
		return "Checkpoint ou estado de conclusão inválido."
	var index := CHECKPOINTS.find(data.checkpoint)
	if index < 0 or (data.completed and data.checkpoint != FINAL_CHECKPOINT):
		return "Checkpoint incompatível com a conclusão da campanha."
	var expected_days := maxi(0, index - FIRST_DAY_INDEX) + int(data.completed)
	if not (data.day_results is Array and data.day_results.size() == expected_days):
		return "O histórico não corresponde ao checkpoint."
	for day in expected_days:
		if not valid_day_result(data.day_results[day], day + 1):
			return "Resultado consolidado inválido no Dia %d." % (day + 1)
	if data.completed and not valid_completion(data.day_results[-1]):
		return "A conclusão da campanha exige uma fuga válida no Dia 5."
	if not _valid_snapshots(data.snapshots, index, int(data.created_at), int(data.updated_at)):
		return "Histórico de checkpoints inválido."
	return ""


static func valid_day_result(result: Variant, day: int) -> bool:
	if not result is Dictionary or not is_integer(result.get("day"), 1) or result.day != day:
		return false
	for key in result:
		if key not in ["day", "report", "story"]:
			return false
	var report: Variant = result.get("report", {})
	if not report is Dictionary:
		return false
	for key in report:
		if key not in REPORT_COUNTERS or not is_integer(report[key]):
			return false
	var story: Variant = result.get("story", {})
	if not story is Dictionary or not _is_json_data(story, 0):
		return false
	return day != 4 or not story.has("geraldo_d4") or story.geraldo_d4 in ["S", "X"]


static func valid_completion(result: Variant) -> bool:
	if not valid_day_result(result, FINAL_DAY):
		return false
	var story: Dictionary = result.get("story", {})
	var pursuit: Variant = story.get(PURSUIT_KEY)
	return (
		pursuit is String and pursuit == PURSUIT_ESCAPED
		and (not story.has(ENDING_KEY) or story[ENDING_KEY] in ESCAPE_ENDINGS)
	)


static func _valid_snapshots(value: Variant, last_index: int, created: int, updated: int) -> bool:
	if not value is Array or value.size() != last_index + 1:
		return false
	var previous := created
	for index in value.size():
		var snapshot: Variant = value[index]
		if not (snapshot is Dictionary and snapshot.size() == 2):
			return false
		if snapshot.get("checkpoint") != CHECKPOINTS[index]:
			return false
		var entered: Variant = snapshot.get("entered_at")
		if not is_integer(entered, previous) or entered > updated:
			return false
		if index == 0 and entered != created:
			return false
		previous = int(entered)
	return true


static func _is_json_data(value: Variant, depth: int) -> bool:
	if depth > MAX_STORY_DEPTH:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING:
			return true
		TYPE_INT, TYPE_FLOAT:
			return is_finite(float(value)) and absf(float(value)) <= MAX_JSON_INTEGER
		TYPE_ARRAY:
			for item in value:
				if not _is_json_data(item, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if not key is String or not _is_json_data(value[key], depth + 1):
					return false
			return true
	return false
