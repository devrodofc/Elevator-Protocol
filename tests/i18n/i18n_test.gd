extends SceneTree
## I18N-1: idioma padrão, troca e gravação, tr() de chave conhecida, queda no português,
## marcadores entre pt e en, seletores e paridade do CSV final.
## Exige user:// isolado e vazio, como as demais suítes de preferências:
##   qa="$(mktemp -d)"
##   ELEVATOR_QA_DIR="$qa" XDG_DATA_HOME="$qa/data" XDG_CONFIG_HOME="$qa/config" \
##     XDG_CACHE_HOME="$qa/cache" godot --headless --path . -s res://tests/i18n/i18n_test.gd

const Parity = preload("res://tools/i18n_parity.gd")
const Extract = preload("res://tools/i18n_extract.gd")
const CSV := "res://translations/strings.csv"
const LOCALE_SCRIPT := "res://autoload/locale/locale.gd"
const PREFERENCES := "res://src/ui/menus/scripts/menu_urban_preferences.gd"
const OPTIONS_PAUSE := "res://src/ui/menus/scenes/options_pause.tscn"
const OPTIONS := "res://src/ui/menus/scenes/options.tscn"
const PANELS := "res://src/ui/menus/scenes/menu_urban_panels.tscn"

var _locale: Node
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
	_locale = root.get_node_or_null("Locale")
	if _locale == null or not OS.get_environment(_locale.ENVIRONMENT).is_empty():
		printerr("Autoload Locale ausente ou %s definido." % "ELEVATOR_LOCALE")
		quit(2)
		return
	if FileAccess.file_exists(_locale.PATH) or FileAccess.file_exists(_locale.BACKUP):
		printerr("Use um diretório de QA vazio.")
		quit(2)
		return
	print("I18N sistema=%s user://=%s" % [OS.get_locale(), data])
	_test_default()
	await _test_translation()
	_test_saving()
	await _test_selectors()
	_test_tools()
	_test_csv()
	print("I18N_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


func _test_default() -> void:
	_check(_locale.current == "en" and TranslationServer.get_locale() == "en",
		"padrão inglês sem preferência gravada (sistema %s)" % OS.get_locale())
	var loaded := TranslationServer.get_loaded_locales()
	_check(loaded.has("en") and loaded.has("pt_BR"), "traduções en e pt_BR carregadas: %s" % loaded)
	_check(_locale.normalize("pt-BR") == "pt_BR" and _locale.normalize("pt") == "pt_BR",
		"pt e pt-BR viram pt_BR")
	_check(_locale.normalize("en_US") == "en" and _locale.normalize("fr").is_empty(),
		"en_US vira en; idioma sem tradução é recusado")


func _test_translation() -> void:
	_check(tr("Opções") == "Options", "tr() de chave conhecida em inglês: " + tr("Opções"))
	var untranslated := _first_untranslated()
	# Com o CSV todo traduzido não há chave vazia; o fallback segue coberto pelo texto fora do CSV.
	_check(untranslated.is_empty() or tr(untranslated) == untranslated,
		"chave sem 'en' cai no português: " + (untranslated.left(40) if untranslated else "(nenhuma)"))
	_check(tr("Texto que não está no CSV") == "Texto que não está no CSV",
		"texto fora do CSV continua em português")
	_check(tr("Advertências: %d/%d") % [1, 3] == "Warnings: 1/3",
		"modelo traduzido antes de formatar: " + tr("Advertências: %d/%d") % [1, 3])
	var label := Label.new()
	label.text = "Opções"
	root.add_child(label)
	await process_frame
	var english_width := label.get_minimum_size().x
	TranslationServer.set_locale("pt_BR")
	await process_frame
	var portuguese_width := label.get_minimum_size().x
	_check(tr("Opções") == "Opções" and tr("Advertências: %d/%d") % [1, 3] == "Advertências: 1/3",
		"em pt_BR, tr() devolve o português")
	_check(label.text == "Opções" and english_width != portuguese_width,
		"Label de cena é traduzido automaticamente (%s → %s px)" % [portuguese_width, english_width])
	TranslationServer.set_locale(_locale.current)
	label.free()


func _test_saving() -> void:
	var config := ConfigFile.new()
	config.set_value("meta", "version", 1)
	config.set_value("audio", "Master", 40.0)
	config.set_value("graphics", "scale", 75)
	config.save(_locale.PATH)

	_check(_locale.set_language("pt_BR") == OK, "troca para português")
	_check(_locale.current == "pt_BR" and TranslationServer.get_locale() == "pt_BR",
		"TranslationServer em pt_BR")
	config = _read(_locale.PATH)
	_check(config.get_value("locale", "language", "") == "pt_BR", "idioma gravado nas preferências")
	_check(config.get_value("audio", "Master", 0.0) == 40.0
		and config.get_value("graphics", "scale", 0) == 75
		and config.get_value("meta", "version", 0) == 1, "demais preferências preservadas")
	_check(load(LOCALE_SCRIPT).read_saved() == "pt_BR", "a próxima abertura lê pt_BR")

	var preferences: RefCounted = load(PREFERENCES).new()
	_check(preferences.save() == OK, "preferências do menu gravam depois do idioma")
	_check(_read(_locale.PATH).get_value("locale", "language", "") == "pt_BR",
		"gravação das preferências mantém o idioma")

	_check(_locale.set_language("fr") == ERR_INVALID_PARAMETER and _locale.current == "pt_BR",
		"idioma sem tradução é recusado sem mudar o atual")

	var newer := ConfigFile.new()
	newer.set_value("meta", "version", 2)
	newer.set_value("locale", "language", "pt_BR")
	newer.save(_locale.PATH)
	var bytes := FileAccess.get_file_as_bytes(_locale.PATH)
	_check(_locale.set_language("en") == ERR_UNAVAILABLE,
		"arquivo de versão mais nova não é regravado")
	_check(FileAccess.get_file_as_bytes(_locale.PATH) == bytes and _locale.current == "en",
		"arquivo intacto; o idioma vale na sessão")
	DirAccess.remove_absolute(_locale.PATH)
	DirAccess.remove_absolute(_locale.BACKUP)
	_check(_locale.set_language("pt_BR") == OK
		and _read(_locale.PATH).get_value("meta", "version", 0) == 1,
		"sem arquivo, cria preferências v1 só com o idioma")


func _test_selectors() -> void:
	for path in [OPTIONS_PAUSE, OPTIONS]:
		var scene: Control = load(path).instantiate()
		root.add_child(scene)
		await process_frame
		var option: OptionButton = scene.find_child("Language")
		var label: Label = scene.find_child("LanguageText")
		_check(option.item_count == 2 and option.get_selected_metadata() == _locale.current,
			"%s: seletor mostra o idioma atual" % path.get_file())
		_check(option.get_item_text(0) == "Português" and option.get_item_text(1) == "English"
			and option.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED
			and label.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED,
			"%s: PT e EN sem tradução automática" % path.get_file())
		var target := 1 - option.selected
		option.select(target)
		option.item_selected.emit(target)
		_check(_locale.current == option.get_item_metadata(target)
			and _read(_locale.PATH).get_value("locale", "language", "") == _locale.current,
			"%s: escolher %s aplica e grava" % [path.get_file(), _locale.current])
		scene.free()
	var panels: Control = load(PANELS).instantiate()
	root.add_child(panels)
	await process_frame
	var language: OptionButton = panels._language
	_check(language.item_count == 2 and language.get_selected_metadata() == _locale.current
		and panels._dropdowns.has(language), "menu urbano: seletor na aba Vídeo")
	panels.free()


func _test_tools() -> void:
	var existing := [["Olá", "Hello", "Olá"], ["Velho", "", "Velho"], ["Antigo", "Old", "Antigo"]]
	var result: Dictionary = Extract.merge(existing, {"Olá": "a.gd:1", "Novo": "b.gd:2"})
	_check(result.rows == [["Olá", "Hello", "Olá"], ["Antigo", "Old", "Antigo"], ["Novo", "", "Novo"]],
		"extrator preserva 'en', mantém removida traduzida e acrescenta nova com 'en' vazio")
	_check(result.added == ["Novo"] and result.removed == ["Velho", "Antigo"]
		and result.kept == ["Antigo"], "extrator lista novas e removidas")
	_check(Extract.merge(existing, {"Olá": "a.gd:1"}, true).rows.size() == 1,
		"--prune descarta removidas")
	_check(Extract.unescape(Extract.escape("Linha\nOutra \\ fim")) == "Linha\nOutra \\ fim",
		"escape do CSV ida e volta")
	_check(Extract.looks_like_text("Volume geral") and Extract.looks_like_text("Prólogo")
		and Extract.looks_like_text("Janela") and not Extract.looks_like_text("ui_accept")
		and not Extract.looks_like_text("res://a b.tscn") and not Extract.looks_like_text("nome"),
		"heurística de texto de tela")
	_check(Parity.compare("Advertências: %d/%d", "Warnings: %d/%d").is_empty()
		and Parity.compare("TELEFONE · %s", "PHONE · %s").is_empty(), "paridade aceita marcadores iguais")
	_check(not Parity.compare("Advertências: %d/%d", "Warnings: %d").is_empty()
		and not Parity.compare("Vou receber {nome}.", "I'm expecting {name}.").is_empty()
		and not Parity.compare("%s sumiu", "%d vanished").is_empty()
		and not Parity.compare(" · %s", "· %s").is_empty()
		and not Parity.compare("Confirmar ", "Confirm").is_empty(),
		"paridade recusa marcador perdido, trocado ou espaço da ponta")


func _test_csv() -> void:
	var report := Parity.check_csv(CSV)
	for error: String in report.errors:
		printerr(error)
	_check(report.rows > 0 and report.en_filled > 0 and report.errors.is_empty(),
		"CSV final: %d chaves, %d com 'en', %d erros" % [
			report.rows, report.en_filled, report.errors.size(),
		])


func _first_untranslated() -> String:
	var file := FileAccess.open(CSV, FileAccess.READ)
	file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() == 3 and line[1].is_empty() and not line[0].contains("\\"):
			return line[0]
	return ""


func _read(path: String) -> ConfigFile:
	var config := ConfigFile.new()
	config.load(path)
	return config


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		printerr("  FAIL ", message)
