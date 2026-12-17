extends SceneTree
## Audita a cobertura de translations/strings.csv contra as fontes reais de texto do jogo.
## Só leitura: não grava CSV nem recursos.
##
##   godot --headless --path . -s res://tools/i18n_coverage.gd
##
## (a) texto das fontes que não é chave do CSV (miss do extrator);
## (b) chave com "en" vazio;
## (c) texto montado em código: % sem tr(), concatenado com +, ou valor sem tr() encaixado num
##     modelo traduzido (um nome com "en" próprio sai em português). É uma lista para revisão:
##     inclui mensagens internas, que nunca aparecem na tela, e valores que não se traduzem.
## Sai com 1 se houver (a) ou (b), e com 2 se alguma fonte não puder ser lida.
## (c) não muda o código de saída.
##
## Os textos não vêm do parser de i18n_extract.gd, senão o auditor repetiria os pontos cegos dele:
## recursos são carregados e percorridos por propriedade, roteiros em .gd pelas constantes do
## script e cenas pelo SceneState. Do extrator só se usam o leitor do CSV e a lista de exclusões.

const Extract = preload("res://tools/i18n_extract.gd")

## Recursos percorridos: rótulo -> arquivos ou diretórios.
const RESOURCE_SOURCES := {
	"falas de NPC": ["res://src/npcs/dialogue", "res://src/npcs/resources"],
	"agendas": ["res://src/gameplay/schedules"],
	"tutorial_intro": ["res://src/gameplay/tutorial/resources/tutorial_intro.tres"],
	"company_directory": ["res://src/gameplay/resources/company_directory.tres"],
}
## Só se desce em recursos com estes scripts (texturas, cenas e animações ficam de fora).
const TEXT_RESOURCE_SCRIPTS := [
	"npc_dialogue.gd", "visitor_data.gd", "name_list.gd", "phrase_set.gd", "day_schedule.gd",
	"day_interaction.gd", "marta_rule.gd", "tutorial_script.gd", "tutorial_step.gd",
	"company_directory.gd", "company_data.gd",
]
## Propriedades textuais que são identificadores, nunca texto de tela.
const NON_TEXT_PROPERTIES := [
	"script", "resource_name", "resource_path", "resource_scene_unique_id", "id", "tags",
	"chave_escolha", "evento",
]

## Roteiros em .gd: rótulo -> script cujas constantes são o texto.
const SCRIPT_SOURCES := {
	"story_lines": "res://src/gameplay/reception_25d/scripts/story_lines.gd",
	"prologue_lines": "res://src/gameplay/prologue/prologue_lines.gd",
	"day5_lines": "res://src/gameplay/day5/scripts/day5_lines.gd",
	"finais": "res://src/gameplay/day5/endings/day5_ending_texts.gd",
}
## Constantes e campos de dicionário que são códigos, nunca texto de tela.
const NON_TEXT_CONSTANTS := ["THOUGHT", "MARTA"]
const NON_TEXT_FIELDS := ["kind", "id", "cue"]
## Listas de passos ["M", "fala"] / ["desce"]: só o segundo elemento é texto.
const STEP_CONSTANTS := ["LUCAS_D1", "DAY2_VISIT"]

## Regras do Livro que nascem em código, além das agendas e de story_lines.
const BOOK_SCRIPTS := [
	"res://src/gameplay/reception_25d/scripts/desk_modal.gd",
	"res://src/gameplay/reception_25d/scripts/desk_models.gd",
	"res://src/gameplay/reception_25d/scripts/story_director.gd",
	"res://src/gameplay/hud/scripts/rules_board.gd",
]
## Constantes de tabela exibidas por menus e HUD: script -> nomes das constantes.
const TABLE_CONSTANTS := {
	"res://src/ui/menus/scripts/save_selection.gd": ["CHECKPOINT_LABELS"],
	"res://src/ui/menus/scripts/menu_urban_preferences.gd": ["GRAPHICS_OPTIONS"],
	"res://src/ui/menus/scripts/end_screen.gd": ["CREDITOS"],
	"res://src/gameplay/reception_25d/scripts/screen_hud.gd": ["STATUS"],
}
## Estilos de CREDITOS (primeiro elemento de cada linha).
const CREDIT_STYLES := ["titulo", "sub", "secao", "nome", "espaco"]

const SCENE_ROOTS := ["res://src", "res://autoload"]
const MENU_DIR := "res://src/ui/menus/"
const SCENE_PROPERTIES := [
	"text", "tooltip_text", "placeholder_text", "title", "dialog_text", "ok_button_text",
	"cancel_button_text",
]

## Um literal de uma linha, com escapes.
const LITERAL := '"((?:[^"\\\\\\n]|\\\\.)*)"'
## O que vem logo antes de um literal exibido como está (ou passado a tr()).
const SINKS := [
	"\\btr\\(\\s*",
	"(?:^|[\\s.])(?:text|tooltip_text|dialog_text|placeholder_text|title|status)\\s*=\\s*",
	"\\b(?:toast|_warn|set_status|add_item|set_tooltip|set_feedback|show_narration)\\(\\s*",
	"\\b(?:_set_monitor|set_monitor)\\(\\s*",
	"\\b(?:_set_monitor|set_monitor)\\(\\s*\"(?:[^\"\\\\\\n]|\\\\.)*\"\\s*,\\s*",
	"\\b(?:display_dialogue|speak|show_call|guarda)\\(\\s*",
	"\"(?:title|detail|action)\"\\s*:\\s*",
	"_names\\[[^\\]\\n]*\\]\\s*=\\s*",
]
## Palavras iguais nos dois idiomas, curtas demais para virar chave.
const SAME_IN_ANY_LANGUAGE := ["OK"]

var _letters := RegEx.create_from_string("\\p{L}.*\\p{L}")
var _word := RegEx.create_from_string("\\p{L}{3,}")
var _upper_or_accent := RegEx.create_from_string("\\p{Lu}|[^\\x00-\\x7F]")
var _format := RegEx.create_from_string(
	"%(?:%|[-+ 0#]*(?:\\d+|\\*)?(?:\\.(?:\\d+|\\*))?[scdoxXfv])"
)
var _bbcode := RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")

## rótulo -> {texto -> primeira origem}
var _sources := {}
var _broken: Array[String] = []
var _visited := {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for label: String in RESOURCE_SOURCES:
		_sources[label] = {}
		_visited = {}
		for root_path: String in RESOURCE_SOURCES[label]:
			var paths := PackedStringArray([root_path])
			if not root_path.get_extension():
				paths = _files(root_path, "tres")
			for path in paths:
				var resource: Resource = load(path)
				if resource == null:
					_broken.append("%s: não carregou" % path)
				else:
					_walk_resource(label, resource, path)
	for label: String in SCRIPT_SOURCES:
		_sources[label] = {}
		var path: String = SCRIPT_SOURCES[label]
		var script: GDScript = load(path)
		if script == null or script.get_script_constant_map().is_empty():
			_broken.append("%s: não carregou ou não tem constantes" % path)
			continue
		var constants := script.get_script_constant_map()
		for constant: String in constants:
			if not NON_TEXT_CONSTANTS.has(constant):
				_walk_constant(label, constants[constant], _short(path) + " " + constant, constant)
	_collect_book()
	_collect_scenes()
	_collect_tables()
	_collect_code()

	var rows := Extract.read_csv(Extract.CSV_PATH)
	if rows.is_empty():
		_broken.append("%s: ausente ou vazio" % Extract.CSV_PATH)
	var keys := {}
	var empty: Array[String] = []
	for row: Array in rows:
		keys[row[0]] = true
		if str(row[1]).strip_edges().is_empty():
			empty.append(row[0])

	var missing := {} # texto -> [rótulos e origens]
	var unique := {}
	print("Fontes:")
	for label: String in _sources:
		var texts: Dictionary = _sources[label]
		var misses := 0
		for text: String in texts:
			unique[text] = true
			if keys.has(text):
				continue
			misses += 1
			if not missing.has(text):
				missing[text] = []
			missing[text].append("%s: %s" % [label, texts[text]])
		print("  %-28s %4d textos  %3d fora do CSV" % [label, texts.size(), misses])
		if texts.is_empty():
			_broken.append("fonte \"%s\" não devolveu nenhum texto" % label)

	print("\n(a) Fora do CSV: %d" % missing.size())
	for text: String in missing:
		print("  + %s" % Extract.escape(text))
		for where: String in missing[text]:
			print("      %s" % where)
	print("\n(b) Chaves com en vazio: %d" % empty.size())
	for key in empty:
		print("  ? %s" % Extract.escape(key))
	var assembled := _assembled(keys)
	print("\n(c) Montadas por código (revisar; não muda o código de saída): %d" % assembled.size())
	for line in assembled:
		print("  ~ " + line)
	if not _broken.is_empty():
		printerr("\nFontes com problema: %d" % _broken.size())
		for problem in _broken:
			printerr("  ! " + problem)
	print("\nI18N_COVERAGE texts=%d keys=%d missing=%d en_empty=%d assembled=%d broken=%d" % [
		unique.size(), keys.size(), missing.size(), empty.size(), assembled.size(), _broken.size(),
	])
	if not _broken.is_empty():
		quit(2)
	else:
		quit(int(not (missing.is_empty() and empty.is_empty())))


func _add(label: String, text: String, where: String) -> void:
	var words := _bbcode.sub(_format.sub(text, "", true), "", true)
	if not _letters.search(words) or SAME_IN_ANY_LANGUAGE.has(text.strip_edges()):
		return
	if text.begins_with("res://") or text.begins_with("uid://"):
		return
	if not _sources.has(label):
		_sources[label] = {}
	if not _sources[label].has(text):
		_sources[label][text] = where


func _walk_resource(label: String, value: Variant, where: String) -> void:
	match typeof(value):
		TYPE_STRING:
			_add(label, value, where)
		TYPE_PACKED_STRING_ARRAY, TYPE_ARRAY:
			for item: Variant in value:
				_walk_resource(label, item, where)
		TYPE_DICTIONARY:
			for item: Variant in value.values():
				_walk_resource(label, item, where)
		TYPE_OBJECT:
			var resource := value as Resource
			if resource == null or _visited.has(resource.get_instance_id()):
				return
			var script := resource.get_script() as Script
			if script == null or not TEXT_RESOURCE_SCRIPTS.has(script.resource_path.get_file()):
				return
			_visited[resource.get_instance_id()] = true
			var origin := resource.resource_path if not resource.resource_path.is_empty() else where
			for property: Dictionary in resource.get_property_list():
				var name: String = property.name
				if not property.usage & PROPERTY_USAGE_STORAGE or NON_TEXT_PROPERTIES.has(name):
					continue
				if name.begins_with("metadata/"):
					continue
				# O nome de um visitante sorteado é só o rótulo do recurso.
				if name == "nome" and resource.get("nome_aleatorio") == true:
					continue
				_walk_resource(label, resource.get(name), "%s [%s]" % [_short(origin), name])


func _walk_constant(label: String, value: Variant, where: String, constant: String) -> void:
	match typeof(value):
		TYPE_STRING:
			_add(label, value, where)
		TYPE_PACKED_STRING_ARRAY:
			for item: String in value:
				_add(label, item, where)
		TYPE_ARRAY:
			if STEP_CONSTANTS.has(constant):
				for step: Array in value:
					if step.size() > 1:
						_add(label, step[1], where)
				return
			for item: Variant in value:
				_walk_constant(label, item, where, constant)
		TYPE_DICTIONARY:
			# Batidas de ação do Prólogo levam o nome da ação em "text".
			if value.get("kind") == "action":
				return
			# As chaves não são exibidas (em RULES, são o texto antigo usado para casar a regra).
			for key: Variant in value:
				if not NON_TEXT_FIELDS.has(str(key)):
					_walk_constant(label, value[key], where, constant)


func _collect_book() -> void:
	var label := "regras do Livro"
	_sources[label] = {}
	_visited = {}
	for path in _files("res://src/gameplay/schedules", "tres"):
		var schedule: Resource = load(path)
		if schedule == null:
			continue
		for property in ["regras_marta", "regras_obrigatorias"]:
			var rules: Variant = schedule.get(property)
			if not rules is Array:
				continue
			for rule: Variant in rules:
				if rule != null:
					_add(label, str(rule.get("texto_prancheta")), "%s [%s]" % [_short(path), property])
	var lines: GDScript = load(SCRIPT_SOURCES["story_lines"])
	if lines:
		var constants := lines.get_script_constant_map()
		var rules: Dictionary = constants.get("RULES", {})
		for original: String in rules:
			var replacement := str(rules[original][1])
			_add(label, replacement if not replacement.is_empty() else original, "story_lines.gd RULES")
		_add(label, str(constants.get("LUCAS_D2_NOTE", "")), "story_lines.gd LUCAS_D2_NOTE")
	for path: String in BOOK_SCRIPTS:
		_scan_sinks(path, label)


func _collect_scenes() -> void:
	_sources["menus"] = {}
	_sources["outras cenas"] = {}
	for root_path: String in SCENE_ROOTS:
		for path in _files(root_path, "tscn"):
			var scene := load(path) as PackedScene
			if scene == null:
				_broken.append("%s: não carregou" % path)
				continue
			var label := "menus" if path.begins_with(MENU_DIR) else "outras cenas"
			var state := scene.get_state()
			var types := {}
			var disabled := {}
			for index in state.get_node_count():
				var node_path := str(state.get_node_path(index))
				var parent := str(state.get_node_path(index, true))
				types[node_path] = str(state.get_node_type(index))
				var mode := 0
				for property in state.get_node_property_count(index):
					if state.get_node_property_name(index, property) == &"auto_translate_mode":
						mode = state.get_node_property_value(index, property)
				var off: bool = mode == Node.AUTO_TRANSLATE_MODE_DISABLED
				if mode == Node.AUTO_TRANSLATE_MODE_INHERIT and node_path != ".":
					off = disabled.get(parent, false)
				disabled[node_path] = off
				if off:
					continue
				var where := "%s [%s]" % [_short(path), node_path]
				if node_path != "." and types.get(parent, "") == "TabContainer":
					_add(label, str(state.get_node_name(index)), where)
				for property in state.get_node_property_count(index):
					var name := str(state.get_node_property_name(index, property))
					var item := name.ends_with("/text") and name.contains("item_")
					var tab := name.begins_with("tab_") and name.ends_with("/title")
					if not (SCENE_PROPERTIES.has(name) or item or tab):
						continue
					var value: Variant = state.get_node_property_value(index, property)
					if value is String:
						_add(label, value, where)


func _collect_tables() -> void:
	for path: String in TABLE_CONSTANTS:
		var script: GDScript = load(path)
		var constants: Dictionary = script.get_script_constant_map() if script else {}
		var label := "menus" if path.begins_with(MENU_DIR) else "código: pontos de exibição"
		for constant: String in TABLE_CONSTANTS[path]:
			if not constants.has(constant):
				_broken.append("%s: constante %s não encontrada" % [path, constant])
				continue
			var value: Variant = constants[constant]
			if constant == "CREDITOS":
				for row: Array in value:
					if row.size() > 1 and CREDIT_STYLES.has(row[0]):
						_add(label, str(row[1]), _short(path) + " CREDITOS")
			else:
				_walk_constant(label, value, "%s %s" % [_short(path), constant], constant)


func _collect_code() -> void:
	for path in _game_scripts():
		_scan_sinks(path, "menus" if path.begins_with(MENU_DIR) else "código: pontos de exibição")


func _scan_sinks(path: String, label: String) -> void:
	var file_text := FileAccess.get_file_as_string(path)
	if file_text.is_empty():
		_broken.append("%s: não foi lido" % path)
		return
	var number := 0
	for raw in file_text.split("\n"):
		number += 1
		var line := _strip_comment(raw)
		if not line.contains('"'):
			continue
		for sink: String in SINKS:
			var pattern := RegEx.create_from_string(sink + LITERAL)
			for hit in pattern.search_all(line):
				var rest := line.substr(hit.get_end()).strip_edges()
				var in_tr := sink.begins_with("\\btr")
				# Fora de tr(), um literal seguido de % ou + é texto montado: entra em (c).
				if not in_tr and (rest.begins_with("%") or rest.begins_with("+")):
					continue
				var where := "%s:%d" % [_short(path), number]
				_add(label, hit.get_string(1).c_unescape(), where)
				# x = "A" if cond else "B"
				if rest.begins_with("if "):
					var other := RegEx.create_from_string("\\belse\\s*\\(?\\s*" + LITERAL).search(rest)
					if other:
						_add(label, other.get_string(1).c_unescape(), where)


func _assembled(keys: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var literal := RegEx.create_from_string(LITERAL)
	var internal := RegEx.create_from_string(
		"\\b(print\\w*|push_error|push_warning|assert|get_node\\w*)\\s*\\("
	)
	for path in _game_scripts():
		var number := 0
		for raw in FileAccess.get_file_as_string(path).split("\n"):
			number += 1
			var line := _strip_comment(raw)
			if internal.search(line):
				continue
			for hit in literal.search_all(line):
				var text := hit.get_string(1).c_unescape()
				var words := _format.sub(text, "", true)
				if not _word.search(words) or text.contains("://"):
					continue
				if not (words.strip_edges().contains(" ") or _upper_or_accent.search(words)):
					continue
				if not words.contains(" ") and (words.contains("/") or words.contains("_")):
					continue
				var before := line.substr(0, hit.get_start()).strip_edges()
				var after := line.substr(hit.get_end()).strip_edges()
				if before.ends_with("$") or before.ends_with("&"):
					continue
				var kind := ""
				if before.ends_with("tr("):
					var argument := after.trim_prefix(")").strip_edges()
					if not (text.contains("%s") and argument.begins_with("%") and not argument.contains("tr(")):
						continue
					kind = "valor sem tr()"
				elif after.begins_with("%"):
					kind = "% sem tr()"
				elif after.begins_with("+") or before.ends_with("+") or before.ends_with("+="):
					kind = "concatenada"
				else:
					continue
				found.append("%s:%d  %-14s  %-13s  %s" % [
					_short(path), number, kind,
					"modelo no CSV" if keys.has(text) else "fora do CSV", Extract.escape(text),
				])
	return found


## Os mesmos scripts que o extrator percorre (sem testes, console, cheats e ferramentas).
func _game_scripts() -> PackedStringArray:
	var scripts := PackedStringArray()
	for root_path: String in Extract.ROOTS:
		scripts.append_array(_files(root_path, "gd"))
	return scripts


func _files(directory: String, extension: String) -> PackedStringArray:
	var files := PackedStringArray()
	for skip: String in Extract.SKIP_PATHS:
		if (directory + "/").contains(skip):
			return files
	for name in DirAccess.get_files_at(directory):
		if name.get_extension() != extension:
			continue
		var path := directory.path_join(name)
		var skipped := false
		for skip: String in Extract.SKIP_PATHS:
			skipped = skipped or path.contains(skip)
		for suffix: String in Extract.SKIP_SUFFIXES:
			skipped = skipped or path.ends_with(suffix)
		if not skipped:
			files.append(path)
	for name in DirAccess.get_directories_at(directory):
		if not name.begins_with("."):
			files.append_array(_files(directory.path_join(name), extension))
	files.sort()
	return files


func _strip_comment(line: String) -> String:
	var quote := ""
	var index := 0
	while index < line.length():
		var character := line[index]
		if quote.is_empty():
			if character == "#":
				return line.substr(0, index)
			if character == '"' or character == "'":
				quote = character
		elif character == "\\":
			index += 1
		elif character == quote:
			quote = ""
		index += 1
	return line


func _short(path: String) -> String:
	return path.trim_prefix("res://")
