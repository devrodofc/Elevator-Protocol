class_name CampaignSaveStore
extends RefCounted
## Armazenamento de campanha. O chamador define quando um resultado pode ser consolidado.

enum Status { EMPTY, READY, RECOVERED, CORRUPT, INCOMPATIBLE, IO_ERROR, INVALID_SLOT }

const Format = preload("res://src/gameplay/saves/campaign_save_format.gd")
const CHECKPOINTS := Format.CHECKPOINTS
const SLOT_COUNT := 3
const DEFAULT_DIRECTORY := "user://campaign_saves"
const MAX_FILE_BYTES := 1024 * 1024
const DELETION_MARKER_SUFFIX := ".deleted"

static var _mutex := Mutex.new()
static var _replay_write_blocked := false
var _directory: String


func _init(directory := DEFAULT_DIRECTORY) -> void:
	_directory = ProjectSettings.globalize_path(directory)


func list_slots() -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	for slot in range(1, SLOT_COUNT + 1):
		slots.append(get_slot_metadata(slot))
	return slots


func get_slot_metadata(slot: int) -> Dictionary:
	var result := load_slot(slot)
	var data: Dictionary = result.get("data", {})
	result.erase("data")
	result.slot = slot
	result.occupied = result.status not in [Status.EMPTY, Status.INVALID_SLOT]
	if not data.is_empty():
		result.merge({
			"version": int(data.version), "created_at": int(data.created_at),
			"updated_at": int(data.updated_at), "checkpoint": data.checkpoint,
			"completed": data.completed, "completed_days": range(1, data.day_results.size() + 1),
		})
	return result


func load_slot(slot: int) -> Dictionary:
	return _with_slot(slot, _load)


## Valida o slot e informa se o estado veio do backup, sem regravar arquivos.
func validate_slot(slot: int) -> Dictionary:
	return get_slot_metadata(slot)


func create_campaign(slot: int, start_at_tutorial := false) -> Dictionary:
	return _with_slot(slot, _create.bind(start_at_tutorial), true)


## Entra na próxima etapa. Ao sair de um dia, exige o resultado consolidado desse dia.
func register_checkpoint(slot: int, checkpoint: String, day_result: Dictionary = {}) -> Dictionary:
	return _with_slot(slot, _advance.bind(checkpoint, day_result), true)


## Consolida o Dia 5 e marca a campanha concluída após o desfecho efetivo.
func complete_campaign(slot: int, day_result: Dictionary) -> Dictionary:
	return _with_slot(slot, _complete.bind(day_result), true)


func get_snapshot(slot: int, checkpoint: String) -> Dictionary:
	var result := load_slot(slot)
	if result.error != OK:
		return result
	var snapshot := snapshot_from_validated_save(result.data, checkpoint)
	if snapshot.is_empty():
		return _result(result.status, ERR_INVALID_PARAMETER, "Checkpoint indisponível neste slot.")
	result.erase("data")
	result.snapshot = snapshot
	return result


## Usa a mesma leitura validada para conferir a conclusão e extrair seus snapshots.
static func snapshot_from_validated_save(data: Dictionary, checkpoint: String) -> Dictionary:
	var index := CHECKPOINTS.find(checkpoint)
	if index < 0 or index >= data.snapshots.size():
		return {}
	var count := maxi(0, index - Format.FIRST_DAY_INDEX)
	return {
		"checkpoint": checkpoint, "entered_at": int(data.snapshots[index].entered_at),
		"day_results": data.day_results.slice(0, count, 1, true),
	}


## Exclusão explícita. A chamada também aceita slots corrompidos ou de versão incompatível.
func delete_slot(slot: int) -> Dictionary:
	return _with_slot(slot, _delete, true)


## CampaignRun mantém esta proteção durante toda a sessão, inclusive entre reinícios.
static func set_replay_write_blocked(blocked: bool) -> void:
	_mutex.lock()
	_replay_write_blocked = blocked
	_mutex.unlock()


func _with_slot(slot: int, operation: Callable, writes := false) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT:
		return _result(Status.INVALID_SLOT, ERR_INVALID_PARAMETER, "Slot fora do intervalo de 1 a 3.")
	_mutex.lock()
	if writes and _replay_write_blocked:
		_mutex.unlock()
		return _result(Status.IO_ERROR, ERR_UNAUTHORIZED, "O replay não grava campanhas.")
	var result: Dictionary = operation.call(slot)
	_mutex.unlock()
	return result


func _path(slot: int) -> String:
	return _directory.path_join("slot_%d.json" % slot)


func _load(slot: int) -> Dictionary:
	var path := _path(slot)
	var directory := DirAccess.open(_directory)
	var marker := path.get_file() + DELETION_MARKER_SUFFIX
	if directory:
		if directory.is_link(marker) or directory.file_exists(marker):
			return _result(Status.IO_ERROR, ERR_FILE_CANT_READ, "Marcador de exclusão inválido.")
		if directory.dir_exists(marker):
			var deleted := _result(Status.EMPTY, ERR_FILE_NOT_FOUND, "Slot excluído.")
			deleted.cleanup_pending = true
			return deleted
	return _load_files(path, slot)


func _load_files(path: String, slot: int) -> Dictionary:
	var primary := _read(path, slot)
	if primary.status in [Status.INCOMPATIBLE, Status.IO_ERROR]:
		return primary
	var backup := _read(path + ".bak", slot)
	if primary.error == OK:
		if backup.status in [Status.INCOMPATIBLE, Status.IO_ERROR]:
			primary.write_error = backup.error
			primary.message = "Save carregado. Backup protegido: " + backup.message
		return primary
	if backup.error == OK:
		backup.status = Status.RECOVERED
		backup.message = "Dados recuperados do backup."
		return backup
	if backup.status != Status.EMPTY:
		return backup
	return primary


func _read(path: String, slot: int) -> Dictionary:
	if DirAccess.dir_exists_absolute(path):
		return _result(Status.IO_ERROR, ERR_FILE_CANT_READ, "O caminho do save é um diretório.")
	if not FileAccess.file_exists(path):
		return _result(Status.EMPTY, ERR_FILE_NOT_FOUND, "Arquivo de save ausente.")
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return _result(Status.IO_ERROR, FileAccess.get_open_error(), "Falha ao abrir o save.")
	var size := file.get_length()
	if size > MAX_FILE_BYTES:
		return _result(Status.IO_ERROR, ERR_FILE_CANT_READ, "O save excede o limite de 1 MiB.")
	var bytes := file.get_buffer(size)
	file.close()
	if bytes.size() != size:
		return _result(Status.IO_ERROR, ERR_FILE_CANT_READ, "Falha ao ler o save completo.")
	return _decode(bytes, slot)


func _decode(bytes: PackedByteArray, slot: int) -> Dictionary:
	var source := bytes.get_string_from_utf8()
	var has_bom := bytes.size() >= 3 and bytes[0] == 0xef and bytes[1] == 0xbb and bytes[2] == 0xbf
	var utf8 := bytes.slice(3) if has_bom else bytes
	# O decodificador pode substituir bytes inválidos ou parar em um NUL literal.
	if source.to_utf8_buffer() != utf8:
		return _result(Status.CORRUPT, ERR_FILE_CORRUPT, "Codificação UTF-8 inválida.")
	var json := JSON.new()
	if json.parse(source) != OK or not json.data is Dictionary:
		return _result(Status.CORRUPT, ERR_FILE_CORRUPT, "JSON do save vazio ou inválido.")
	var data: Dictionary = json.data
	var version: Variant = data.get("version")
	if Format.is_integer(version, 1) and version != Format.VERSION:
		return _result(Status.INCOMPATIBLE, ERR_UNAVAILABLE, "Versão de save incompatível.")
	var problem := Format.validate(data, slot)
	if not problem.is_empty():
		return _result(Status.CORRUPT, ERR_FILE_CORRUPT, problem)
	# JSON.parse lê números como float. A API devolve inteiros para campos com tipo definido.
	for key in ["version", "slot", "created_at", "updated_at"]:
		data[key] = int(data[key])
	for snapshot: Dictionary in data.snapshots:
		snapshot.entered_at = int(snapshot.entered_at)
	for day: Dictionary in data.day_results:
		day.day = int(day.day)
		var report: Dictionary = day.get("report", {})
		for key in report:
			report[key] = int(report[key])
	return _result(Status.READY, OK, "", data)


func _create(slot: int, start_at_tutorial: bool) -> Dictionary:
	var current := _load(slot)
	if current.error == OK:
		return _result(current.status, ERR_ALREADY_EXISTS, "O slot já contém uma campanha.")
	if current.status != Status.EMPTY:
		return current
	if current.get("cleanup_pending", false):
		var cleanup := _delete(slot)
		var error: Error = cleanup.get("cleanup_error", cleanup.error)
		if error != OK:
			return _result(Status.IO_ERROR, error, cleanup.message)
	var now := int(Time.get_unix_time_from_system())
	var checkpoint := CHECKPOINTS[0]
	var data := {
		"version": Format.VERSION, "slot": slot, "created_at": now, "updated_at": now,
		"checkpoint": checkpoint, "completed": false, "day_results": [],
		"snapshots": [{"checkpoint": checkpoint, "entered_at": now}],
	}
	if start_at_tutorial:
		data.checkpoint = CHECKPOINTS[1]
		data.snapshots.append({"checkpoint": data.checkpoint, "entered_at": now})
	return _write(slot, data, current.status)


func _advance(slot: int, checkpoint: String, day_result: Dictionary) -> Dictionary:
	var current := _for_update(slot)
	if current.error != OK:
		return current
	var data: Dictionary = current.data
	var index := CHECKPOINTS.find(data.checkpoint)
	if checkpoint == data.checkpoint and day_result.is_empty():
		return current
	if data.completed or CHECKPOINTS.find(checkpoint) != index + 1:
		return _result(current.status, ERR_INVALID_PARAMETER, "Escolha a próxima etapa da campanha.")
	var day := index - Format.FIRST_DAY_INDEX + 1
	if day > 0:
		if not Format.valid_day_result(day_result, day):
			return _result(current.status, ERR_INVALID_DATA, "Informe o resultado consolidado do dia.")
		data.day_results.append(day_result)
	elif not day_result.is_empty():
		return _result(current.status, ERR_INVALID_DATA, "Esta etapa não consolida um dia.")
	data.checkpoint = checkpoint
	data.updated_at = _next_timestamp(data)
	data.snapshots.append({"checkpoint": checkpoint, "entered_at": data.updated_at})
	return _write(slot, data, current.status)


func _complete(slot: int, day_result: Dictionary) -> Dictionary:
	var current := _for_update(slot)
	if current.error != OK:
		return current
	var data: Dictionary = current.data
	if data.completed or data.checkpoint != Format.FINAL_CHECKPOINT:
		return _result(current.status, ERR_INVALID_PARAMETER, "Campanha fora da conclusão do Dia 5.")
	if not Format.valid_completion(day_result):
		return _result(current.status, ERR_INVALID_DATA, "Informe uma fuga válida no Dia 5.")
	data.day_results.append(day_result)
	data.completed = true
	data.updated_at = _next_timestamp(data)
	return _write(slot, data, current.status)


func _for_update(slot: int) -> Dictionary:
	var current := _load(slot)
	if current.has("write_error"):
		return _result(current.status, current.write_error, current.message)
	return current


func _write(slot: int, data: Dictionary, previous_status: Status) -> Dictionary:
	var problem := Format.validate(data, slot)
	if not problem.is_empty():
		return _result(previous_status, ERR_INVALID_DATA, problem)
	var error := DirAccess.make_dir_recursive_absolute(_directory)
	if error != OK:
		return _result(Status.IO_ERROR, error, "Falha ao criar o diretório de saves.")
	var path := _path(slot)
	var temp := path + ".tmp"
	var staged := _stage(temp, slot, data)
	if staged.error != OK:
		return staged
	# Um principal corrompido nunca substitui o backup que permitiu a recuperação.
	if previous_status == Status.READY:
		error = DirAccess.rename_absolute(path, path + ".bak")
		if error != OK:
			return _result(Status.IO_ERROR, error, "Falha ao preservar o save anterior.")
	error = DirAccess.rename_absolute(temp, path)
	if error != OK:
		return _result(Status.IO_ERROR, error, "Falha ao confirmar o save.")
	return staged


func _stage(temp: String, slot: int, data: Dictionary) -> Dictionary:
	var bytes := JSON.stringify(data, "", true, true).to_utf8_buffer()
	if bytes.size() > MAX_FILE_BYTES:
		return _result(Status.IO_ERROR, ERR_INVALID_DATA, "Os dados excedem o limite de 1 MiB.")
	if DirAccess.dir_exists_absolute(temp):
		return _result(Status.IO_ERROR, ERR_FILE_CANT_WRITE, "O caminho temporário é um diretório.")
	if FileAccess.file_exists(temp):
		var removal := DirAccess.remove_absolute(temp)
		if removal != OK:
			return _result(Status.IO_ERROR, removal, "Falha ao liberar o caminho temporário.")
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return _result(Status.IO_ERROR, FileAccess.get_open_error(), "Falha ao abrir o temporário.")
	var written := file.store_buffer(bytes)
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK:
		return _result(Status.IO_ERROR, ERR_FILE_CANT_WRITE, "Falha ao gravar o temporário.")
	var staged := _read(temp, slot)
	return staged if staged.error == OK else (
		_result(Status.IO_ERROR, staged.error, "O temporário falhou na validação.")
	)


func _delete(slot: int) -> Dictionary:
	var directory := DirAccess.open(_directory)
	if not directory:
		var error := DirAccess.get_open_error()
		var exists := DirAccess.dir_exists_absolute(_directory) or FileAccess.file_exists(_directory)
		return (
			_result(Status.IO_ERROR, error, "Falha ao abrir o diretório de saves.")
			if exists else _result(Status.EMPTY, OK, "")
		)
	var name := _path(slot).get_file()
	var marker := name + DELETION_MARKER_SUFFIX
	if directory.is_link(marker) or directory.file_exists(marker):
		return _result(Status.IO_ERROR, ERR_FILE_CANT_WRITE, "Marcador de exclusão inválido.")
	var files: Array[String] = [name + ".tmp", name + ".bak", name]
	var invalid := _invalid_delete_path(directory, files)
	if not directory.dir_exists(marker):
		if not invalid.is_empty():
			return _result(Status.IO_ERROR, ERR_FILE_CANT_WRITE, "Caminho inválido: " + invalid)
		# A criação do marcador confirma a exclusão antes de remover qualquer cópia.
		var error := directory.make_dir(marker)
		if error != OK:
			return _result(Status.IO_ERROR, error, "Falha ao confirmar a exclusão do slot.")
	var error := ERR_FILE_CANT_WRITE if not invalid.is_empty() else (
		_cleanup_deleted_slot(directory, files, marker)
	)
	if error == OK:
		return _result(Status.EMPTY, OK, "")
	var result := _result(Status.EMPTY, OK, "Slot excluído. Limpeza de arquivos pendente.")
	result.cleanup_pending = true
	result.cleanup_error = error
	return result


func _invalid_delete_path(directory: DirAccess, files: Array[String]) -> String:
	var entries := directory.get_files()
	for file in files:
		if directory.is_link(file) or directory.dir_exists(file):
			return file
		if entries.has(file) and not FileAccess.file_exists(_directory.path_join(file)):
			return file
	return ""


func _cleanup_deleted_slot(directory: DirAccess, files: Array[String], marker: String) -> Error:
	for file in files:
		if directory.file_exists(file):
			var error := directory.remove(file)
			if error != OK:
				return error
	# Enquanto o marcador existir, cópias residuais permanecem fora do carregamento.
	return directory.remove(marker)


static func _next_timestamp(data: Dictionary) -> int:
	return maxi(int(data.updated_at), int(Time.get_unix_time_from_system()))


static func _result(
	status: Status, error: Error, message: String, data: Dictionary = {}
) -> Dictionary:
	var result := {"status": status, "error": error, "message": message}
	if not data.is_empty():
		result.data = data
	return result
