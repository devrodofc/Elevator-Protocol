extends SceneTree

const Store = preload("res://src/gameplay/saves/campaign_save_store.gd")
const SCRIPT := "res://tests/campaign_saves/campaign_save_store_test.gd"
const DAY_1 := {"day": 1, "report": {"served": 6, "errors": 0}}
const DAY_2 := {
	"day": 2,
	"report": {"served": 10, "warnings": 1, "rescues": 2, "basement_dispatches": 2},
	"story": {"lucas": {"decision": "refuse", "outcome": "left_alive"}},
}
const DAY_3 := {
	"day": 3, "report": {"disappearances": 1},
	"story": {"rodolfo": {"outcome": "disappeared"}, "tiao": {"decision": "refuse"}},
}
const DAY_4 := {"day": 4, "story": {"geraldo": {"decision": "refuse", "outcome": "left"}}}
const DAY_5 := {"day": 5, "story": {"pursuit": "escaped", "ending": "good"}}
const CAPTURE := {"day": 5, "story": {"pursuit": "captured", "ending": "bad"}}
const UNICODE_TEXT := "Recepção — São João 🙂 漢字 �"


class InvalidTemporaryStore extends Store:
	func _read(path: String, slot: int) -> Dictionary:
		if path.ends_with(".tmp"):
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(PackedByteArray([0xff]))
			file.close()
		return super._read(path, slot)


class InterruptedCleanupStore extends Store:
	func _cleanup_deleted_slot(directory: DirAccess, files: Array[String], _marker: String) -> Error:
		# Simula falha depois de remover o temporário, com principal e backup ainda presentes.
		return ERR_FILE_CANT_WRITE if directory.remove(files[0]) == OK else FAILED


class BlockedPublicationStore extends Store:
	func _stage(temp: String, slot: int, data: Dictionary) -> Dictionary:
		var staged := super._stage(temp, slot, data)
		if staged.error == OK:
			var path := _path(slot)
			if DirAccess.make_dir_absolute(path) == OK:
				var blocker := FileAccess.open(path.path_join("blocker"), FileAccess.WRITE)
				blocker.store_string("bloqueia a publicação do arquivo")
				blocker.close()
		return staged


var _checks := 0
var _failures := 0
var _store: Store
var _directory: String


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--read-saved-campaign":
		_verify_fresh_process(args[1])
	elif args.size() == 2 and args[0] == "--read-deleted-slot":
		var slot := Store.new(args[1]).load_slot(2)
		_check(slot.status == Store.Status.EMPTY and slot.get("cleanup_pending", false),
			"outro processo ignora resíduos da exclusão")
	else:
		var temp := DirAccess.create_temp("elevator-campaign-save")
		if temp == null:
			push_error("Não foi possível criar o armazenamento isolado.")
			quit(2)
			return
		var root_path := temp.get_current_dir()
		_directory = root_path.path_join("campaign_saves")
		_store = Store.new(_directory)
		var prefs_path := root_path.path_join("menu_preferences.cfg")
		var prefs := "[audio]\nMaster=40\n[graphics]\nscale=85\n[effects]\ngrain_enabled=false\n"
		_check(_write(prefs_path, prefs), "prepara fixture de preferências globais")
		_test_slots()
		_test_progress()
		_test_completion_files()
		_test_recovery()
		_test_encoding()
		_test_failed_publication()
		_test_safe_deletion()
		_check(FileAccess.get_file_as_string(prefs_path) == prefs, "preferências preservadas")
	print("CAMPAIGN_SAVE_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures != 0))


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(description)


func _test_slots() -> void:
	var slots := _store.list_slots()
	_check(slots.size() == 3, "lista exatamente três slots")
	for slot in slots:
		_check(slot.status == Store.Status.EMPTY and not slot.occupied, "slot começa vazio")
	for bad_id in [-1, 0, 4]:
		_check(_store.create_campaign(bad_id).status == Store.Status.INVALID_SLOT, "ID rejeitado")
		_check(_store.delete_slot(bad_id).error == ERR_INVALID_PARAMETER, "exclusão rejeita ID")
		_check(_store.load_slot(bad_id).error == ERR_INVALID_PARAMETER, "leitura rejeita ID")
	for id in [1, 2, 3]:
		_check(_store.create_campaign(id).error == OK, "cria slot %d" % id)
		_check(_store.load_slot(id).get("data", {}).get("slot") == id, "lê slot %d" % id)
	_check(_store.create_campaign(1).error == ERR_ALREADY_EXISTS, "bloqueia sobrescrita")
	_check(_store.get_slot_metadata(1).occupied, "slot criado aparece ocupado")
	var loaded := _store.load_slot(1)
	loaded.get("data", {})["checkpoint"] = "day_5"
	_check(_store.get_slot_metadata(1).get("checkpoint") == "prologue", "leitura independente")
	_check(_store.delete_slot(3).error == OK, "exclui um slot")
	_check(_store.load_slot(3).status == Store.Status.EMPTY, "slot removido vazio")
	_check(_store.load_slot(2).get("data", {}).get("checkpoint") == "prologue", "outro intacto")
	_check(_store.create_campaign(3).error == OK, "reutiliza slot excluído")


func _test_progress() -> void:
	_check(_store.register_checkpoint(1, "day_1").error != OK, "impede saltos")
	_check(_store.register_checkpoint(1, "tutorial").error == OK, "registra tutorial")
	_check(_store.register_checkpoint(1, "day_1").error == OK, "registra Dia 1 à parte")
	_check(_store.register_checkpoint(1, "day_2").error != OK, "exige resultado efetivo")
	var pending := {"day": 1, "queue": ["npc"], "call_active": true}
	_check(_store.register_checkpoint(1, "day_2", pending).error != OK, "rejeita estado temporário")
	var object := {"day": 1, "story": {"node": _store}}
	_check(_store.register_checkpoint(1, "day_2", object).error != OK, "rejeita referência de objeto")
	var wrong_counter := {"day": 1, "report": {"disappearances": "?"}}
	_check(_store.register_checkpoint(1, "day_2", wrong_counter).error != OK, "rejeita ? em contador")
	var cycle := {}
	cycle["self"] = cycle
	_check(_store.register_checkpoint(1, "day_2", {"day": 1, "story": cycle}).error != OK,
		"rejeita dados recursivos")
	cycle.clear()
	_check(_store.register_checkpoint(1, "day_2", DAY_1).error == OK, "consolida Dia 1")
	_check(_store.register_checkpoint(1, "day_3", DAY_2).error == OK, "consolida Dia 2")
	_check(_store.complete_campaign(1, DAY_5).error != OK, "Dia 3 não conclui campanha")
	var snapshot: Dictionary = _store.get_snapshot(1, "day_3").get("snapshot", {})
	_check(snapshot.get("day_results", []) == [DAY_1, DAY_2], "snapshot do Dia 3 lê resultados 1 a 2")
	_check(_store.get_snapshot(1, "day_4").error != OK, "snapshot futuro indisponível")
	_check(_store.register_checkpoint(1, "day_4", DAY_3).error == OK, "suporta Dia 4")
	_check(_store.register_checkpoint(1, "day_5", DAY_4).error == OK, "suporta Dia 5")
	_test_rejected_completions(1)
	_check(_store.register_checkpoint(1, "day_5").error == OK, "retry do Dia 5 é idempotente")
	_check(
		_store.get_slot_metadata(1).get("completed_days") == [1, 2, 3, 4],
		"retry preserva dias 1 a 4",
	)
	_check(_store.complete_campaign(1, DAY_5).error == OK, "consolida campanha concluída")
	_check(_store.complete_campaign(1, DAY_5).error != OK, "impede duplicar resultado final")
	_check(_store.get_snapshot(1, "day_5").snapshot.day_results == [DAY_1, DAY_2, DAY_3, DAY_4],
		"snapshot anterior ao Dia 5 exclui o resultado do Dia 5")
	_check(_store.get_slot_metadata(2).get("checkpoint") == "prologue", "atualização independente")
	var output: Array = []
	var exit := OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", SCRIPT,
		"--", "--read-saved-campaign", _directory,
	]), output, true)
	_check(exit == 0 and "\n".join(output).contains("CAMPAIGN_SAVE_RESULT checks=3 failures=0"),
		"verifica persistência em outro processo: %s" % str(output))


func _verify_fresh_process(directory: String) -> void:
	var fresh := Store.new(directory)
	var data: Dictionary = fresh.load_slot(1).get("data", {})
	_check(bool(data.get("completed", false)), "conclusão sobrevive a novo processo")
	_check(data.get("day_results") == [DAY_1, DAY_2, DAY_3, DAY_4, DAY_5],
		"decisões e relatórios sobrevivem a novo processo")
	_check(fresh.get_snapshot(1, "day_3").get("snapshot", {}).get("day_results") == [DAY_1, DAY_2],
		"snapshot sobrevive a novo processo")


func _test_rejected_completions(slot: int) -> void:
	var path := _directory.path_join("slot_%d.json" % slot)
	var before := FileAccess.get_file_as_string(path)
	var backup := FileAccess.get_file_as_string(path + ".bak")
	var invalid := [
		CAPTURE, {"day": 5}, {"day": 5, "story": {"ending": "good"}},
		{"day": 5, "story": {"pursuit": "escaped", "ending": "bad"}},
		{"day": 5, "story": {"pursuit": "captured", "ending": "good"}},
		{"day": 5, "story": {"pursuit": "escaped", "ending": null}},
		{"day": 5, "story": {"pursuit": 1}},
	]
	for outcome: Dictionary in invalid:
		_check(_store.complete_campaign(slot, outcome).error == ERR_INVALID_DATA,
			"rejeita conclusão inválida: " + str(outcome))
		_check(FileAccess.get_file_as_string(path) == before
			and FileAccess.get_file_as_string(path + ".bak") == backup,
			"conclusão rejeitada preserva principal e backup")
	var current: Dictionary = _store.load_slot(slot).get("data", {})
	_check(current.get("checkpoint") == "day_5" and not current.get("completed", true),
		"Dia 5 continua disponível após tentativa fracassada")
	_check(current.get("day_results") == [DAY_1, DAY_2, DAY_3, DAY_4],
		"tentativa fracassada preserva exclusivamente os Dias 1 a 4")


func _test_completion_files() -> void:
	var path := _directory.path_join("slot_3.json")
	var data: Dictionary = _store.load_slot(1).data
	data.slot = 3
	data.completed = false
	data.day_results.pop_back()
	var open_day := JSON.stringify(data)
	for ending: Dictionary in [{}, {"ending": "intermediate"}]:
		var story := {"pursuit": "escaped"}
		story.merge(ending)
		_check(_write(path, open_day), "prepara Dia 5 em andamento")
		var result := _store.complete_campaign(3, {"day": 5, "story": story})
		_check(result.error == OK and result.get("data", {}).get("completed", false),
			"persiste fuga válida: " + str(story))
		_check(_store.load_slot(3).get("data", {}).get("completed", false), "relê conclusão válida")
		_check(_store.get_snapshot(3, "day_5").snapshot.day_results == [DAY_1, DAY_2, DAY_3, DAY_4],
			"snapshot do Dia 5 mantém somente os resultados anteriores")
		data = result.data
	data.day_results[-1] = CAPTURE
	var invalid := JSON.stringify(data)
	_check(_write(path, invalid), "simula conclusão capturada no principal")
	_check(_store.load_slot(3).status == Store.Status.RECOVERED, "recupera Dia 5 do backup")
	_check(_store.load_slot(3).get("data", {}).get("day_results") == [DAY_1, DAY_2, DAY_3, DAY_4],
		"lê somente resultados consolidados antes da captura")
	_check(_write(path + ".bak", invalid), "simula conclusão inválida também no backup")
	_check(_store.load_slot(3).status == Store.Status.CORRUPT, "rejeita conclusão inválida no disco")
	_check(_store.delete_slot(3).error == OK and _store.create_campaign(3).error == OK,
		"restaura fixture independente do slot 3")


func _test_recovery() -> void:
	var primary := _directory.path_join("slot_2.json")
	var backup := primary + ".bak"
	var temp := primary + ".tmp"
	_check(_store.register_checkpoint(2, "tutorial").error == OK, "prepara backup")
	_check(_write(primary, "{"), "simula principal truncado")
	var result := _store.load_slot(2)
	_check(result.status == Store.Status.RECOVERED and result.data.checkpoint == "prologue",
		"recupera backup válido")
	_check(_store.create_campaign(2).error == ERR_ALREADY_EXISTS, "backup válido ocupa o slot")
	var original_backup := FileAccess.get_file_as_string(backup)
	_check(_store.register_checkpoint(2, "tutorial").error == OK, "grava após recuperar")
	_check(FileAccess.get_file_as_string(backup) == original_backup, "preserva backup bom")
	_check(DirAccess.make_dir_absolute(temp) == OK, "bloqueia abertura de temporário")
	var before := FileAccess.get_file_as_string(primary)
	_check(_store.register_checkpoint(2, "day_1").error != OK, "propaga falha de escrita")
	_check(FileAccess.get_file_as_string(primary) == before, "falha mantém principal")
	_check(DirAccess.remove_absolute(temp) == OK, "remove bloqueio da fixture")
	_check(_write(temp, before), "simula temporário escrito antes da publicação")
	_check(DirAccess.rename_absolute(primary, backup) == OK, "simula interrupção após rotação")
	_check(_store.load_slot(2).status == Store.Status.RECOVERED, "ignora temporário não confirmado")
	_check(_store.delete_slot(2).error == OK, "exclui slot com backup e temporário")
	_check(
		not (FileAccess.file_exists(backup) or FileAccess.file_exists(temp)),
		"limpa arquivos associados",
	)
	_check(_store.load_slot(2).status == Store.Status.EMPTY, "backup excluído não reaparece")
	for payload: String in ["", "{}", "[1]", '{"version":1,"slot":2}']:
		_check(_write(primary, payload), "prepara dado inválido")
		_check(_store.validate_slot(2).status == Store.Status.CORRUPT, "rejeita campos ausentes")
		_check(_store.create_campaign(2).error != OK, "slot corrompido não sobrescreve")
	_check(_write(backup, "{"), "corrompe backup")
	_check(_store.load_slot(2).status == Store.Status.CORRUPT, "ambos inválidos")
	_check(_store.delete_slot(2).error == OK, "exclui explicitamente slot corrompido")
	_check(_store.create_campaign(2).error == OK, "recria slot")
	_check(_store.register_checkpoint(2, "tutorial").error == OK, "repõe backup válido")
	var future := '{"version":2,"slot":2}'
	_check(_write(primary, future), "salva versão futura com backup anterior válido")
	_check(_store.load_slot(2).status == Store.Status.INCOMPATIBLE, "não regride versão futura")
	_check(_store.register_checkpoint(2, "day_1").error == ERR_UNAVAILABLE, "bloqueia atualização")
	_check(FileAccess.get_file_as_string(primary) == future, "preserva versão futura")
	_check(_store.delete_slot(2).error == OK and _store.create_campaign(2).error == OK,
		"permite exclusão explícita e recriação")
	var valid: Dictionary = _store.load_slot(2).data
	valid.slot = 3
	_check(_write(backup, future), "prepara backup futuro")
	_check(_store.load_slot(2).error == OK, "principal válido pode ser lido")
	_check(_store.register_checkpoint(2, "tutorial").error == ERR_UNAVAILABLE, "protege backup futuro")
	_check(_store.delete_slot(2).error == OK, "remove versão futura explicitamente")
	_check(_write(primary, JSON.stringify(valid)), "prepara slot divergente")
	_check(_store.load_slot(2).status == Store.Status.CORRUPT, "rejeita identificação divergente")
	_check(_store.delete_slot(2).error == OK and _store.get_slot_metadata(3).occupied,
		"excluir nunca remove outro slot")


func _test_encoding() -> void:
	var path := _directory.path_join("slot_2.json")
	var backup := path + ".bak"
	_check(_store.create_campaign(2).error == OK, "prepara slot para testar UTF-8")
	_check(_store.register_checkpoint(2, "tutorial").error == OK, "avança tutorial para o teste")
	_check(_store.register_checkpoint(2, "day_1").error == OK, "abre Dia 1 para o teste")
	var result := {"day": 1, "story": {"description": UNICODE_TEXT}}
	_check(_store.register_checkpoint(2, "day_2", result).error == OK, "aceita texto Unicode")
	var loaded: Dictionary = _store.load_slot(2).get("data", {})
	_check(loaded.get("day_results") == [result], "preserva acentos, emoji, ideogramas e U+FFFD")
	var valid := FileAccess.get_file_as_string(path)
	var valid_backup := FileAccess.get_file_as_string(backup)
	var invalid := _invalid_utf8(valid)
	_check(_write_bytes(path, invalid), "corrompe texto sem quebrar a estrutura JSON")
	_check(_store.load_slot(2).status == Store.Status.RECOVERED, "UTF-8 inválido recupera backup")
	_check(_write_bytes(backup, invalid), "corrompe UTF-8 também no backup")
	var damaged := _store.get_slot_metadata(2)
	_check(damaged.status == Store.Status.CORRUPT and damaged.occupied,
		"principal e backup inválidos mantêm slot ocupado e corrompido")
	_check(_write(path, valid) and _write(backup, valid_backup), "restaura arquivos da fixture")
	var with_bom := PackedByteArray([0xef, 0xbb, 0xbf]) + valid.to_utf8_buffer()
	_check(_write_bytes(path, with_bom), "prepara UTF-8 válido com BOM")
	_check(_store.load_slot(2).get("data", {}).get("day_results") == [result],
		"BOM opcional preserva Unicode válido")
	_check(_write(path, valid), "restaura principal da fixture após teste com BOM")
	var corrupted := InvalidTemporaryStore.new(_directory).register_checkpoint(2, "day_3", DAY_2)
	_check(corrupted.error == ERR_FILE_CORRUPT, "validação do temporário bloqueia sua publicação")
	_check(FileAccess.get_file_as_string(path) == valid
		and FileAccess.get_file_as_string(backup) == valid_backup,
		"temporário inválido preserva principal e backup")
	var future := '{"version":2,"slot":2,"description":"%s"}' % UNICODE_TEXT
	_check(_write(path, future), "grava versão incompatível com Unicode válido")
	_check(_store.load_slot(2).status == Store.Status.INCOMPATIBLE, "reconhece versão incompatível")
	_check(_store.register_checkpoint(2, "day_3", DAY_2).error == ERR_UNAVAILABLE,
		"arquivo incompatível segue protegido")
	_check(FileAccess.get_file_as_string(path) == future, "preserva bytes da versão futura")
	_check(_store.delete_slot(2).error == OK, "limpa slot do teste de UTF-8")


func _test_failed_publication() -> void:
	var primary := _directory.path_join("slot_2.json")
	var backup := primary + ".bak"
	_check(_store.create_campaign(2).error == OK, "cria fixture para falha de publicação")
	_check(DirAccess.rename_absolute(primary, backup) == OK, "mantém somente backup válido")
	var before := FileAccess.get_file_as_string(backup)
	var failed := BlockedPublicationStore.new(_directory).register_checkpoint(2, "tutorial")
	_check(failed.status == Store.Status.IO_ERROR and FileAccess.file_exists(primary + ".tmp"),
		"força erro depois da validação do temporário")
	_check(FileAccess.get_file_as_string(backup) == before, "falha preserva a última cópia válida")
	_check(DirAccess.remove_absolute(primary.path_join("blocker")) == OK
		and DirAccess.remove_absolute(primary) == OK, "retira o bloqueio da publicação")
	var restored := _store.load_slot(2)
	_check(restored.status == Store.Status.RECOVERED and restored.data.checkpoint == "prologue",
		"publicação interrompida não aceita temporário")
	_check(_store.delete_slot(2).error == OK, "limpa slot do teste de publicação")


func _test_safe_deletion() -> void:
	var path := _directory.path_join("slot_2.json")
	var backup := path + ".bak"
	var temp := path + ".tmp"
	var marker := path + Store.DELETION_MARKER_SUFFIX
	var other := FileAccess.get_file_as_string(_directory.path_join("slot_1.json"))
	_check(_store.delete_slot(2).error == OK, "excluir slot vazio é idempotente")
	for blocked_path in [path, backup, temp]:
		_test_blocked_deletion(path, backup, temp, marker, blocked_path)
	_check(_store.create_campaign(2).error == OK, "prepara slot para falha de limpeza")
	_check(_store.register_checkpoint(2, "tutorial").error == OK, "prepara backup válido")
	var previous := FileAccess.get_file_as_string(backup)
	var original := FileAccess.get_file_as_string(path)
	_check(_write(marker, "bloqueia confirmação"), "prepara falha no caminho do marcador")
	_check(_store.delete_slot(2).error != OK, "rejeita marcador de tipo incorreto")
	_check(FileAccess.get_file_as_string(path) == original
		and FileAccess.get_file_as_string(backup) == previous,
		"falha no marcador preserva principal e backup antes da primeira remoção")
	_check(DirAccess.remove_absolute(marker) == OK, "libera o caminho do marcador")
	_check(_write(temp, FileAccess.get_file_as_string(path)), "prepara resíduo de publicação")
	var interrupted := InterruptedCleanupStore.new(_directory).delete_slot(2)
	_check(interrupted.error == OK and interrupted.get("cleanup_error") == ERR_FILE_CANT_WRITE
		and interrupted.get("cleanup_pending", false), "distingue exclusão de falha na limpeza")
	_check(FileAccess.file_exists(path) and FileAccess.file_exists(backup)
		and not FileAccess.file_exists(temp) and DirAccess.dir_exists_absolute(marker),
		"falha após a primeira remoção conserva marcador e cópias residuais")
	_check_deleted_after_restart()
	_check(DirAccess.make_dir_absolute(temp) == OK, "bloqueia limpeza durante recriação")
	_check(_store.create_campaign(2).error != OK, "recriação espera limpeza segura")
	_check(_store.load_slot(2).status == Store.Status.EMPTY, "resíduos seguem indisponíveis")
	_check(DirAccess.remove_absolute(temp) == OK, "desbloqueia a limpeza")
	_check(_store.create_campaign(2).error == OK, "recria após limpar toda a exclusão anterior")
	_check(_store.load_slot(2).get("data", {}).get("checkpoint") == "prologue"
		and not FileAccess.file_exists(backup) and not DirAccess.dir_exists_absolute(marker),
		"novo slot começa sem backup nem marcador antigos")
	_check(DirAccess.make_dir_absolute(marker) == OK, "simula parada logo após o marcador")
	_check_deleted_after_restart()
	_check(DirAccess.remove_absolute(path) == OK, "simula parada após remover a última cópia")
	_check_deleted_after_restart()
	_check(_store.delete_slot(2).error == OK and not DirAccess.dir_exists_absolute(marker),
		"exclusão repetida termina limpeza do marcador")
	_check(_store.load_slot(2).status == Store.Status.EMPTY, "nenhum save reaparece após limpeza")
	_check(FileAccess.get_file_as_string(_directory.path_join("slot_1.json")) == other
		and _store.get_slot_metadata(3).occupied, "preserva os outros slots")


func _test_blocked_deletion(
	path: String, backup: String, temp: String, marker: String, blocked: String
) -> void:
	_check(_store.create_campaign(2).error == OK, "prepara exclusão bloqueada")
	_check(_store.register_checkpoint(2, "tutorial").error == OK, "prepara cópias válidas")
	var original := FileAccess.get_file_as_string(path)
	var previous := FileAccess.get_file_as_string(backup)
	if FileAccess.file_exists(blocked):
		_check(DirAccess.remove_absolute(blocked) == OK, "substitui arquivo pela fixture de diretório")
	_check(DirAccess.make_dir_absolute(blocked) == OK, "cria diretório inesperado")
	var contents := blocked.path_join("conteudo.txt")
	_check(_write(contents, "preservar"), "cria conteúdo no diretório inesperado")
	var rejected := _store.delete_slot(2)
	_check(rejected.error != OK and not DirAccess.dir_exists_absolute(marker),
		"falha antes da confirmação, sem criar marcador")
	_check(FileAccess.get_file_as_string(contents) == "preservar", "preserva conteúdo inesperado")
	if blocked != path:
		_check(FileAccess.get_file_as_string(path) == original, "preserva principal válido")
	if blocked != backup:
		_check(FileAccess.get_file_as_string(backup) == previous, "preserva backup válido")
	_check(DirAccess.remove_absolute(contents) == OK and DirAccess.remove_absolute(blocked) == OK,
		"remove bloqueio criado pelo teste")
	var expected := Store.Status.RECOVERED if blocked == path else Store.Status.READY
	_check(_store.load_slot(2).status == expected, "última cópia válida continua disponível")
	_check(_store.delete_slot(2).error == OK and not (
		FileAccess.file_exists(path) or FileAccess.file_exists(backup)
		or FileAccess.file_exists(temp) or DirAccess.dir_exists_absolute(marker)
	),
		"exclusão normal após retirar o bloqueio")


func _check_deleted_after_restart() -> void:
	var output: Array = []
	var exit := OS.execute(OS.get_executable_path(), PackedStringArray([
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", SCRIPT,
		"--", "--read-deleted-slot", _directory,
	]), output, true)
	_check(exit == 0 and "\n".join(output).contains("CAMPAIGN_SAVE_RESULT checks=1 failures=0"),
		"exclusão confirmada sobrevive a outro processo: " + str(output))


func _invalid_utf8(source: String) -> PackedByteArray:
	var offset := source.left(source.find("Recepção")).to_utf8_buffer().size()
	var bytes := source.to_utf8_buffer()
	bytes[offset] = 0xff
	return bytes


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return false
	var ok := file.store_buffer(bytes)
	file.close()
	return ok


func _write(path: String, contents: String) -> bool:
	return _write_bytes(path, contents.to_utf8_buffer())
