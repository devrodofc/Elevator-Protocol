extends Node
## Idioma do jogo (autoload "Locale"). O texto-fonte é o português, que também serve de chave
## em translations/strings.csv. O padrão é inglês, mesmo com o sistema em português: só o
## seletor "Idioma / Language" muda o idioma, e a escolha fica nas preferências do menu.
##   Locale.set_language(Locale.PORTUGUESE)
##   Locale.apply_language("pt_BR")  # só nesta execução, sem gravar (testes)
##   Locale.bind_selector($Language)  # preenche um OptionButton com PT e EN

signal changed(locale: String)

const ENGLISH := "en"
const PORTUGUESE := "pt_BR"
const DEFAULT := ENGLISH
## Nomes exibidos no seletor, sempre no próprio idioma (sem tradução).
const NAMES := {PORTUGUESE: "Português", ENGLISH: "English"}
## Mesmo arquivo e versão de menu_urban_preferences.gd. Só a seção [locale] é escrita aqui.
const PATH := "user://menu_preferences.cfg"
const BACKUP := PATH + ".bak"
const VERSION := 1
const SECTION := "locale"
const KEY := "language"
## Força um idioma sem gravar (QA e testes), ex.: ELEVATOR_LOCALE=pt_BR.
const ENVIRONMENT := "ELEVATOR_LOCALE"

var current := DEFAULT


func _ready() -> void:
	var forced := normalize(OS.get_environment(ENVIRONMENT))
	if not forced.is_empty():
		_apply(forced)
	elif str(ProjectSettings.get_setting("internationalization/locale/test", "")).is_empty():
		_apply(read_saved())
	else:
		current = normalize(TranslationServer.get_locale())


## Aceita "en", "en_US", "pt", "pt-BR"... Devolve "" para idiomas sem tradução.
static func normalize(locale: String) -> String:
	var language := locale.strip_edges().to_lower().replace("-", "_").get_slice("_", 0)
	if language == "en":
		return ENGLISH
	if language == "pt":
		return PORTUGUESE
	return ""


static func read_saved() -> String:
	for path in [PATH, BACKUP]:
		var config := ConfigFile.new()
		if config.load(path) == OK:
			var saved := normalize(str(config.get_value(SECTION, KEY, "")))
			if not saved.is_empty():
				return saved
	return DEFAULT


## Aplica e grava o idioma. Preserva as demais seções do arquivo de preferências.
func set_language(locale: String) -> Error:
	var result := apply_language(locale)
	return result if result != OK else save(current)


## Aplica sem gravar (testes e QA). Idioma sem tradução devolve ERR_INVALID_PARAMETER.
func apply_language(locale: String) -> Error:
	var chosen := normalize(locale)
	if chosen.is_empty():
		return ERR_INVALID_PARAMETER
	_apply(chosen)
	return OK


static func save(locale: String) -> Error:
	var config := ConfigFile.new()
	var result := config.load(PATH)
	var version: Variant = config.get_value("meta", "version", 0) if result == OK else 0
	if version is int and int(version) > VERSION:
		return ERR_UNAVAILABLE # arquivo de uma versão mais nova: não mexe
	if version != VERSION:
		# Igual às preferências: arquivo principal ausente ou inválido usa o backup válido.
		config.clear()
		if config.load(BACKUP) != OK or config.get_value("meta", "version", 0) != VERSION:
			config.clear()
		config.set_value("meta", "version", VERSION)
	config.set_value(SECTION, KEY, locale)
	var temp := PATH + ".tmp"
	result = config.save(temp)
	if result != OK:
		return result
	if version == VERSION:
		result = DirAccess.copy_absolute(PATH, BACKUP)
		if result != OK:
			return result
	return DirAccess.rename_absolute(temp, PATH)


## Preenche um OptionButton com PT e EN, seleciona o atual e aplica a escolha.
func bind_selector(option: OptionButton) -> void:
	option.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	option.clear()
	for locale: String in NAMES:
		option.add_item(NAMES[locale])
		option.set_item_metadata(option.item_count - 1, locale)
		if locale == current:
			option.select(option.item_count - 1)
	option.item_selected.connect(
		func(index: int) -> void: set_language(str(option.get_item_metadata(index)))
	)


func _apply(locale: String) -> void:
	current = locale
	TranslationServer.set_locale(locale)
	changed.emit(locale)
