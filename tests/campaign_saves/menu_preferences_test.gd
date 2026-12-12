extends SceneTree
## Preferências confirmadas e recuperação pelo menu urbano em processos independentes.

const SCRIPT := "res://tests/campaign_saves/menu_preferences_test.gd"
const URBAN := "res://src/ui/menus/scenes/menu_urban_blockout.tscn"

var _prefs: RefCounted
var _menu: CanvasLayer
var _panel: Control
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var isolated := OS.get_environment("ELEVATOR_QA_DIR").simplify_path()
	var data := ProjectSettings.globalize_path("user://")
	if (
		not isolated.is_absolute_path() or isolated == "/"
		or not data.begins_with(isolated.path_join("data") + "/")
	):
		printerr("Use ELEVATOR_QA_DIR e XDG_DATA_HOME isolados. user:// = ", data)
		quit(2)
		return
	# O script de preferências depende dos autoloads.
	_prefs = load("res://src/ui/menus/scripts/menu_urban_preferences.gd").new()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_check(await _reopen(args[0]), "processo filho completou o cenário")
	elif FileAccess.file_exists(_prefs.PATH) or FileAccess.file_exists(_prefs.BACKUP):
		printerr("Use um diretório de QA vazio.")
		quit(2)
		return
	else:
		_check(await _test(), "cenário de preferências completou")
	print("MENU_PREFERENCES_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _test() -> bool:
	if not await _open_menu():
		return false
	var store := CampaignSaveStore.new()
	_check(store.create_campaign(2, true).error == OK, "fixture em outro slot")
	var path := CampaignSaveStore.DEFAULT_DIRECTORY.path_join("slot_2.json")
	var campaign_before := FileAccess.get_file_as_bytes(path)

	_open_settings()
	_edit_unconfirmed()
	_check(not FileAccess.file_exists(_prefs.PATH),
		"edições ainda não confirmadas ficam no formulário")
	_back()
	_open_settings()
	_check(_panel._fps.get_selected_id() == _prefs.defaults_video().fps,
		"reabrir descarta FPS pendente")
	_check(_panel._quality.get_selected_id() == _prefs.Quality.HIGH,
		"reabrir descarta preset pendente")
	_check(_grain().button_pressed, "reabrir descarta efeito pendente")

	_edit_unconfirmed()
	_panel._apply_button.pressed.emit()
	if not await _until(func(): return FileAccess.file_exists(_prefs.PATH)):
		return false
	var config := _read_config()
	_check(config.get_value("meta", "version", 0) == 1, "formato de preferências v1")
	_check(config.get_value("video", "fps", 0) == 45, "Aplicar confirma vídeo")
	_check(config.get_value("graphics", "scale", 0) == 85, "Aplicar confirma preset")
	_check(config.get_value("effects", "grain_enabled", true) == false, "Aplicar confirma efeito")
	_check(root.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA
		and is_equal_approx(root.scaling_3d_scale, 0.85), "preset aplicado ao viewport real")
	var confirmed := FileAccess.get_file_as_bytes(_prefs.PATH)

	# O retorno deve salvar o ajuste mesmo antes de o timer do teclado disparar.
	var audio: HSlider = _panel.get_node("Settings/Content/Tabs/Áudio/Rows/Music/Slider")
	audio.value = 37
	_check(not _panel._audio_save_timer.is_stopped(), "edição de áudio agenda a gravação")
	_back()
	config = _read_config()
	_check(is_equal_approx(float(config.get_value("audio", "Music", 0)), 37.0),
		"Voltar confirma áudio que ainda aguardava o timer")
	_check(config.get_value("video", "fps", 0) == 45
		and config.get_value("graphics", "scale", 0) == 85
		and not config.get_value("effects", "grain_enabled", true),
		"gravação de áudio preserva vídeo, gráficos e efeitos")
	_check(FileAccess.get_file_as_bytes(_prefs.BACKUP) == confirmed, "backup é a versão anterior")
	_run_child("--confirmed")

	_check(_write_primary("arquivo inválido"), "simula preferência principal ilegível")
	_run_child("--backup")
	_check(FileAccess.get_file_as_bytes(_prefs.BACKUP) == confirmed
		and FileAccess.get_file_as_string(_prefs.PATH) == "arquivo inválido",
		"restaurar preferências é uma leitura")

	_check(_write_primary("[meta]\nversion=2\n[video]\nfps=90\n"), "simula versão futura")
	_run_child("--future")
	_check(FileAccess.get_file_as_bytes(_prefs.BACKUP) == confirmed, "versão futura preserva backup")

	var invalid := ConfigFile.new()
	invalid.set_value("meta", "version", 1)
	invalid.set_value("audio", "Music", 144)
	invalid.set_value("video", "fps", 59)
	invalid.set_value("graphics", "scale", "inválido")
	invalid.set_value("effects", "grain_enabled", 0)
	invalid.set_value("effects", "grain_percent", 255)
	_check(invalid.save(_prefs.PATH) == OK, "prepara campos inválidos")
	_run_child("--invalid-fields")
	_check(FileAccess.get_file_as_bytes(path) == campaign_before
		and store.load_slot(2).data.checkpoint == "tutorial", "preferências preservam a campanha")
	return true


func _reopen(mode: String) -> bool:
	var before := FileAccess.get_file_as_bytes(_prefs.PATH)
	if not await _open_menu():
		return false
	_open_settings()
	var audio: Dictionary = _prefs.read_audio()
	var graphics: Dictionary = _prefs.read_graphics()
	var effects: Dictionary = _prefs.read_effects()
	match mode:
		"--confirmed", "--backup":
			var volume: float = 37.0 if mode == "--confirmed" else _prefs.defaults_audio().Music
			_check(is_equal_approx(audio.Music, volume), "restaura o áudio da cópia selecionada")
			_check(Engine.max_fps == 45 and _panel._fps.get_selected_id() == 45, "restaura FPS")
			_check(graphics.scale == 85
				and _panel._quality.get_selected_id() == _prefs.Quality.MEDIUM,
				"restaura preset")
			_check(not effects.grain_enabled and not _grain().button_pressed, "restaura efeito")
		"--future":
			_check(Engine.max_fps == _prefs.defaults_video().fps, "ignora configurações futuras")
			_check(_prefs.save() == ERR_UNAVAILABLE, "gravação protege preferência futura")
		"--invalid-fields":
			_check(is_equal_approx(audio.Music, 100.0), "volume numérico é limitado a 100%")
			_check(Engine.max_fps == _prefs.defaults_video().fps, "FPS inválido usa padrão")
			_check(graphics.scale == 100, "escala com tipo incorreto usa padrão")
			_check(effects.grain_enabled and effects.grain_percent == 100, "efeito inválido usa padrão")
		_:
			return false
	_check(FileAccess.get_file_as_bytes(_prefs.PATH) == before, "reabrir preserva o principal")
	return true


func _run_child(mode: String) -> void:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), [
		"--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", SCRIPT, "--", mode,
	], output, true)
	var transcript := "\n".join(output)
	_check(code == 0 and transcript.contains("MENU_PREFERENCES_RESULT")
		and not transcript.contains("SCRIPT ERROR"), "reabertura " + mode + "\n" + transcript)


func _open_menu() -> bool:
	var main: String = ProjectSettings.get_setting("application/run/main_scene")
	if main != URBAN or change_scene_to_file(main) != OK:
		return false
	await scene_changed
	_menu = current_scene.get_node("MainMenuInterface")
	_panel = _menu.get_node("Overlay/Panels")
	return await _until(func(): return not _menu._loading)


func _open_settings() -> void:
	_menu.get_node("Overlay/SafeArea/Stack/Actions/Settings").pressed.emit()


func _back() -> void:
	_panel.get_node("Settings/Content/Footer/Back").pressed.emit()


func _edit_unconfirmed() -> void:
	var fps: OptionButton = _panel._fps
	fps.select(fps.get_item_index(45))
	fps.item_selected.emit(fps.selected)
	var quality: OptionButton = _panel._quality
	quality.select(quality.get_item_index(_prefs.Quality.MEDIUM))
	quality.item_selected.emit(quality.selected)
	_grain().button_pressed = false


func _grain() -> Button:
	return _panel.get_node("Settings/Content/Tabs/Gráficos/EffectRows/Grain/Enabled")


func _read_config() -> ConfigFile:
	var config := ConfigFile.new()
	_check(config.load(_prefs.PATH) == OK, "carrega preferências confirmadas")
	return config


func _write_primary(content: String) -> bool:
	var file := FileAccess.open(_prefs.PATH, FileAccess.WRITE)
	return file != null and file.store_string(content)


func _until(predicate: Callable) -> bool:
	for frame in 120:
		if predicate.call():
			return true
		await process_frame
	return false


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)
