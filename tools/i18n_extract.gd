extends SceneTree
## Gera ou atualiza translations/strings.csv com os textos em português do jogo.
## A chave é o próprio texto em português. Traduções "en" (e "pt_BR" editadas) já preenchidas
## são preservadas. Chaves novas entram no fim com "en" vazio; as removidas são listadas.
##
##   godot --headless --path . -s res://tools/i18n_extract.gd [-- opção]
## Sem opção, grava o CSV. --dry-run só lista; --check sai com 1 se o CSV estiver desatualizado;
## --prune descarta também as chaves removidas que tinham "en" preenchido.
##
## Percorre src/ e autoload/ (*.gd, *.tres, *.tscn), sem testes, console de desenvolvimento,
## menu de cheats e ferramentas de arte. Em .gd, fica só o literal que parece texto de tela
## (com espaço, acento ou palavra capitalizada) e não é caminho, chamada de depuração ou
## argumento de get_node/connect/etc. Um literal """...""" é uma chave só, com as quebras de
## linha dele. Em .tscn, entram text/tooltip_text/title/itens de menu e
## os nomes das abas de TabContainer; nós com auto_translate_mode = 2 ficam de fora.
## As chaves com quebra de linha são gravadas com \n (o .import usa unescape_keys=true).

const CSV_PATH := "res://translations/strings.csv"
const HEADER := ["keys", "en", "pt_BR"]
const ROOTS := ["res://src", "res://autoload"]
const EXTENSIONS := ["gd", "tres", "tscn"]
const SKIP_PATHS := [
	"/tests/", "/test/", "res://src/ui/dev_console/", "res://autoload/cheat_menu/",
	"/art_pipeline/", "res://src/gameplay/prologue/prologue_compare.gd",
	"res://src/gameplay/prologue/prologue_contact_sheet.gd", "res://autoload/locale/",
]
const SKIP_SUFFIXES := ["_test.gd", "_preview.gd"]
## Chamadas cujo argumento textual não é exibido.
const SKIP_CALLS := [
	"print", "prints", "printt", "printerr", "print_rich", "print_debug", "push_error",
	"push_warning", "assert", "get_node", "get_node_or_null", "has_node", "find_child",
	"find_children", "get_meta", "set_meta", "has_meta", "remove_meta", "connect",
	"disconnect", "is_connected", "emit_signal", "has_signal", "has_method", "call",
	"call_deferred", "callv", "is_action_pressed", "is_action_just_pressed",
	"is_action_released", "is_action_just_released", "get_action_strength", "get_axis",
	"get_vector", "action_press", "action_release", "add_theme_color_override",
	"add_theme_font_override", "add_theme_font_size_override", "add_theme_constant_override",
	"add_theme_stylebox_override", "add_theme_icon_override", "get_theme_color",
	"get_theme_font", "get_theme_font_size", "get_theme_constant", "get_theme_stylebox",
	"get_setting", "set_setting", "get_setting_with_override", "has_setting", "get_value",
	"set_value", "has_section", "has_section_key", "erase_section_key", "load", "preload",
	"get_bus_index", "add_to_group", "is_in_group", "get_nodes_in_group", "call_group",
	"get_environment", "set_shader_parameter", "get_shader_parameter", "play", "travel",
	"has_animation", "get_animation", "find_key", "get_tree_string", "begins_with", "ends_with",
	"trim_prefix", "trim_suffix", "contains", "find", "rfind", "replace", "split", "has",
	"get_slice", "count", "match", "matchn", "set_name", "is_class",
]
const TSCN_PROPERTIES := [
	"text", "tooltip_text", "placeholder_text", "title", "dialog_text", "ok_button_text",
	"cancel_button_text",
]
## Palavras técnicas que passam na heurística (nomes de nós, barramentos, servidor gráfico).
const IGNORED := [
	"Asphalt", "Body", "Book", "Canopy", "Clipboard", "Common", "Company", "Furniture", "Glass",
	"Handle", "Left", "Master", "Music", "Paving", "Plaza", "Plinth", "Right", "Sidewalk",
	"Wayland",
]
const TRES_SKIP_PROPERTIES := [
	"script", "resource_name", "resource_path", "resource_local_to_scene",
]
## Conteúdo de um valor entre aspas, com aspas escapadas.
const QUOTED := '"((?:[^"\\\\]|\\\\.)*)"'

static var _letter := RegEx.create_from_string("\\p{L}")
static var _technical := RegEx.create_from_string("[_/\\\\.:#@{}=$<>|]")
static var _accented := RegEx.create_from_string("[^\\x00-\\x7F]")
static var _bbcode := RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")
static var _single_word := RegEx.create_from_string("^[A-Z][a-z]+$|^[A-Z]{4,}$")
## Uma palavra com pontuação final é fala ("SORRIA.", "Socorro!"), não nome técnico.
static var _spoken_word := RegEx.create_from_string("^[A-ZÀ-Ý][A-Za-zÀ-ÿ]+[.!?…]+$")

var _string_re := RegEx.create_from_string('(&|\\^)?"((?:[^"\\\\]|\\\\.)*)"')
var _call_re := RegEx.create_from_string("([A-Za-z_][A-Za-z0-9_]*)\\s*\\(\\s*$")
var _header_re := RegEx.create_from_string(
	"^\\[node name=" + QUOTED + " type=\"(\\w+)\"(?: parent=" + QUOTED + ")?"
)
var _instance_re := RegEx.create_from_string(
	"^\\[node name=" + QUOTED + "(?: parent=" + QUOTED + ")?"
)
var _property_re := RegEx.create_from_string("^([A-Za-z0-9_/]+) = (.*)$")
## Nome de nó criado por código: node.name = "Street".
var _name_re := RegEx.create_from_string("(^|[^A-Za-z0-9_])name\\s*=\\s*$")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var dry_run := args.has("--dry-run") or args.has("--check")
	var found := extract()
	var result := merge(read_csv(CSV_PATH), found, args.has("--prune"))
	_report(result)
	if args.has("--check"):
		quit(int(not (result.added.is_empty() and result.removed.is_empty())))
		return
	if not dry_run:
		var error := write_csv(CSV_PATH, result.rows)
		if error != OK:
			printerr("Falha ao gravar %s: %s" % [CSV_PATH, error_string(error)])
			quit(1)
			return
		print("Gravado: %s (%d chaves)" % [CSV_PATH, result.rows.size()])
	quit()


## Chave -> primeira origem ("arquivo:linha"), na ordem dos arquivos.
func extract() -> Dictionary:
	var found := {}
	for path in _source_files():
		var text := FileAccess.get_file_as_string(path)
		var entries: Array = []
		match path.get_extension():
			"gd":
				entries = _from_gdscript(text)
			"tscn":
				entries = _from_scene(text)
			"tres":
				entries = _from_resource(text)
		for entry: Array in entries:
			if not found.has(entry[0]):
				found[entry[0]] = "%s:%d" % [path.trim_prefix("res://"), entry[1]]
	return found


## Mescla o CSV existente com as chaves encontradas, preservando a ordem e as traduções.
static func merge(existing: Array, found: Dictionary, prune := false) -> Dictionary:
	var rows: Array = []
	var known := {}
	var removed: Array[String] = []
	var kept: Array[String] = []
	for row: Array in existing:
		var key: String = row[0]
		if known.has(key):
			continue
		known[key] = true
		if found.has(key):
			rows.append(row)
		else:
			removed.append(key)
			if not prune and not str(row[1]).is_empty():
				kept.append(key)
				rows.append(row)
	var added: Array[String] = []
	for key: String in found:
		if not known.has(key):
			added.append(key)
			rows.append([key, "", key])
	return {"rows": rows, "added": added, "removed": removed, "kept": kept, "found": found}


static func read_csv(path: String) -> Array:
	var rows: Array = []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return rows
	var first := true
	while not file.eof_reached():
		var line := file.get_csv_line()
		if first:
			first = false
			continue
		if line.size() == 0 or (line.size() == 1 and line[0].is_empty()):
			continue
		var key := unescape(line[0])
		if key.is_empty():
			continue
		var english := unescape(line[1]) if line.size() > 1 else ""
		var portuguese := unescape(line[2]) if line.size() > 2 else key
		rows.append([key, english, portuguese if not portuguese.is_empty() else key])
	return rows


static func write_csv(path: String, rows: Array) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_csv_line(PackedStringArray(HEADER))
	for row: Array in rows:
		file.store_csv_line(PackedStringArray([escape(row[0]), escape(row[1]), escape(row[2])]))
	file.close()
	return OK


## Só \, quebra de linha, tab e CR: o resto fica legível para quem traduz.
static func escape(text: String) -> String:
	return text.replace("\\", "\\\\").replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r")


static func unescape(text: String) -> String:
	return text.c_unescape()


## Texto de tela: tem letra, não é caminho/identificador e tem espaço, acento ou capitalização.
static func looks_like_text(text: String) -> bool:
	var stripped := text.strip_edges()
	var words := _bbcode.sub(stripped, "", true)
	if words.is_empty() or not _letter.search(words) or IGNORED.has(stripped):
		return false
	for prefix in ["res://", "uid://", "user://", "http://", "https://", "--"]:
		if stripped.begins_with(prefix):
			return false
	if stripped.contains(" ") or stripped.contains("\n"):
		return true
	if _spoken_word.search(stripped):
		return true
	if _technical.search(stripped):
		return false
	if _accented.search(stripped):
		return true
	# Uma palavra ASCII: "Janela", "Marta", "ALARME". Fica fora "nome", "ui_accept", "SFX".
	return _single_word.search(stripped) != null


func _source_files() -> PackedStringArray:
	var files := PackedStringArray()
	for root in ROOTS:
		_collect(root, files)
	files.sort()
	return files


func _collect(directory: String, files: PackedStringArray) -> void:
	for skip in SKIP_PATHS:
		if (directory + "/").contains(skip):
			return
	for name in DirAccess.get_files_at(directory):
		var path := directory.path_join(name)
		if not EXTENSIONS.has(name.get_extension()) or _skipped(path):
			continue
		files.append(path)
	for name in DirAccess.get_directories_at(directory):
		if not name.begins_with("."):
			_collect(directory.path_join(name), files)


func _skipped(path: String) -> bool:
	for skip in SKIP_PATHS:
		if path.contains(skip):
			return true
	for suffix in SKIP_SUFFIXES:
		if path.ends_with(suffix):
			return true
	return false


func _from_gdscript(text: String) -> Array:
	var entries: Array = []
	var lines := text.split("\n")
	var index := 0
	while index < lines.size():
		var raw := lines[index]
		index += 1
		var number := index
		# Literais """...""" saem inteiros daqui; o resto da linha segue o caminho normal.
		var open := raw.find('"""')
		while open >= 0 and _strip_comment(raw.substr(0, open)) == raw.substr(0, open):
			var before := raw.substr(0, open)
			var body := raw.substr(open + 3)
			while not body.contains('"""') and index < lines.size():
				body += "\n" + lines[index]
				index += 1
			var close := body.find('"""')
			if close < 0:
				raw = before
				break
			var value := body.substr(0, close).replace("\r\n", "\n").c_unescape()
			if _is_multiline_text(before, value):
				entries.append([value, number])
			raw = before + body.substr(close + 3)
			open = raw.find('"""')
		var line := _strip_comment(raw)
		var stripped := line.strip_edges()
		# Anotações sem atribuição (@export_enum, @warning_ignore...) só aparecem no editor.
		if stripped.is_empty() or stripped.begins_with("@") and not stripped.contains("="):
			continue
		for hit in _string_re.search_all(line):
			if not hit.get_string(1).is_empty():
				continue # &"StringName" e ^"NodePath"
			var before := line.substr(0, hit.get_start())
			if before.ends_with("$") or before.ends_with("%"):
				continue
			var call := _call_re.search(before)
			if call and SKIP_CALLS.has(call.get_string(1)):
				continue
			if _inside_skipped_call(before) or _name_re.search(before):
				continue
			var value := hit.get_string(2).c_unescape()
			if looks_like_text(value):
				entries.append([value, number])
	return entries


func _is_multiline_text(before: String, value: String) -> bool:
	if value.strip_edges().begins_with("shader_type"):
		return false # código de shader embutido
	var call := _call_re.search(before)
	if call and SKIP_CALLS.has(call.get_string(1)):
		return false
	if _inside_skipped_call(before) or _name_re.search(before):
		return false
	return looks_like_text(value)


## Argumentos seguintes de print("...", "...") também ficam de fora.
func _inside_skipped_call(before: String) -> bool:
	var depth := 0
	var index := before.length() - 1
	while index >= 0:
		var character := before[index]
		if character == ")":
			depth += 1
		elif character == "(":
			if depth == 0:
				var call := _call_re.search(before.substr(0, index + 1))
				return call != null and SKIP_CALLS.has(call.get_string(1))
			depth -= 1
		index -= 1
	return false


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


## Blocos do .tscn: cabeçalho [node ...] seguido das propriedades. Valores entre aspas podem
## ocupar várias linhas.
func _from_scene(text: String) -> Array:
	var entries: Array = []
	var types := {} # caminho do nó -> tipo
	var block: Dictionary = {}
	var lines := text.split("\n")
	var index := 0
	while index < lines.size():
		var line := lines[index]
		index += 1
		if line.begins_with("["):
			_flush_node(block, types, entries)
			block = {}
			var header := _header_re.search(line)
			var instance := _instance_re.search(line) if header == null else null
			if header:
				block = {"name": header.get_string(1), "type": header.get_string(2),
					"parent": header.get_string(3), "line": index, "props": []}
			elif instance and line.begins_with("[node"):
				block = {"name": instance.get_string(1), "type": "",
					"parent": instance.get_string(2), "line": index, "props": []}
			continue
		if block.is_empty():
			continue
		var property := _property_re.search(line)
		if property == null:
			continue
		var value := property.get_string(2)
		var start := index
		while value.begins_with('"') and not _closed(value) and index < lines.size():
			value += "\n" + lines[index]
			index += 1
		block.props.append([property.get_string(1), value, start])
	_flush_node(block, types, entries)
	return entries


func _flush_node(block: Dictionary, types: Dictionary, entries: Array) -> void:
	if block.is_empty():
		return
	var parent: String = block.parent
	var path: String = block.name if parent.is_empty() else (
		block.name if parent == "." else parent + "/" + block.name
	)
	if parent.is_empty():
		path = "."
	types[path] = block.type
	for property: Array in block.props:
		if property[0] == "auto_translate_mode" and property[1] == "2":
			return
	if not parent.is_empty() and types.get(parent, "") == "TabContainer":
		entries.append([block.name.c_unescape(), block.line])
	for property: Array in block.props:
		var key: String = property[0]
		var is_item: bool = key.begins_with("popup/item_") and key.ends_with("/text")
		if not (TSCN_PROPERTIES.has(key) or is_item):
			continue
		var value: String = property[1]
		if value.begins_with('"') and _closed(value):
			var string := value.substr(1, value.length() - 2).c_unescape()
			if _letter.search(string):
				entries.append([string, property[2]])


func _from_resource(text: String) -> Array:
	var entries: Array = []
	var lines := text.split("\n")
	var index := 0
	var in_resource := false
	while index < lines.size():
		var line := lines[index]
		index += 1
		if line.begins_with("["):
			in_resource = line.begins_with("[resource") or line.begins_with("[sub_resource")
			continue
		if not in_resource:
			continue
		var property := _property_re.search(line)
		if property == null:
			continue
		var name := property.get_string(1)
		var value := property.get_string(2)
		var start := index
		while value.count('"') % 2 == 1 and index < lines.size():
			value += "\n" + lines[index]
			index += 1
		if TRES_SKIP_PROPERTIES.has(name) or name.begins_with("metadata/"):
			continue
		for hit in _string_re.search_all(value):
			if not hit.get_string(1).is_empty():
				continue
			var before := value.substr(0, hit.get_start())
			if before.ends_with("Resource(") or before.ends_with("NodePath("):
				continue
			var string := hit.get_string(2).c_unescape()
			if looks_like_text(string):
				entries.append([string, start])
	return entries


## Aspas fechadas no fim, sem contar as escapadas.
static func _closed(value: String) -> bool:
	if value.length() < 2 or not value.ends_with('"'):
		return false
	var slashes := 0
	var index := value.length() - 2
	while index >= 0 and value[index] == "\\":
		slashes += 1
		index -= 1
	return slashes % 2 == 0


func _report(result: Dictionary) -> void:
	print("I18N_EXTRACT found=%d added=%d removed=%d kept_obsolete=%d rows=%d" % [
		result.found.size(), result.added.size(), result.removed.size(), result.kept.size(),
		result.rows.size(),
	])
	for key: String in result.added:
		print("+ %s  (%s)" % [escape(key), result.found[key]])
	for key: String in result.removed:
		print("- %s%s" % [escape(key), "  (mantida: tem 'en')" if result.kept.has(key) else ""])
