extends SceneTree
## Valida translations/strings.csv: cabeçalho, chaves únicas, pt_BR preenchido e os mesmos
## marcadores (%s, %d, %02d, %%, {nome}...) e espaços nas pontas entre o português e cada tradução.
##   godot --headless --path . -s res://tools/i18n_parity.gd [-- caminho.csv]
## Também é usado por tests/i18n/i18n_test.gd (check_csv).

const CSV_PATH := "res://translations/strings.csv"
const HEADER := ["keys", "en", "pt_BR"]

const PLACEHOLDER := (
	"%(?:%|[-+ 0#]*(?:\\d+|\\*)?(?:\\.(?:\\d+|\\*))?[scdoxXfv])|\\{[A-Za-z_][A-Za-z0-9_]*\\}"
)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var report := check_csv(args[0] if not args.is_empty() else CSV_PATH)
	print("I18N_PARITY rows=%d en_filled=%d errors=%d" % [
		report.rows, report.en_filled, report.errors.size(),
	])
	for error: String in report.errors:
		printerr(error)
	quit(int(not report.errors.is_empty()))


static func check_csv(path: String) -> Dictionary:
	var report := {"rows": 0, "en_filled": 0, "errors": []}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		report.errors.append("CSV ausente: %s" % path)
		return report
	var header := file.get_csv_line()
	if Array(header) != HEADER:
		report.errors.append("Cabeçalho %s; esperado %s" % [header, HEADER])
	var seen := {}
	var number := 1
	while not file.eof_reached():
		var line := file.get_csv_line()
		number += 1
		if line.size() == 1 and line[0].is_empty():
			continue
		report.rows += 1
		if line.size() != HEADER.size():
			report.errors.append("Linha %d: %d colunas" % [number, line.size()])
			continue
		var key := line[0].c_unescape()
		var where := "Linha %d (%s)" % [number, line[0]]
		if key.is_empty():
			report.errors.append("%s: chave vazia" % where)
			continue
		if seen.has(key):
			report.errors.append("%s: chave repetida da linha %d" % [where, seen[key]])
		seen[key] = number
		var english := line[1].c_unescape()
		var portuguese := line[2].c_unescape()
		if portuguese.is_empty():
			# Sem pt_BR, a Godot cai no idioma de fallback (inglês) em vez da chave.
			report.errors.append("%s: pt_BR vazio" % where)
		else:
			report.errors.append_array(compare(key, portuguese, where + " pt_BR"))
		if not english.is_empty():
			report.en_filled += 1
			report.errors.append_array(compare(key, english, where + " en"))
	return report


## Diferenças de marcadores e de espaços nas pontas entre a chave e a tradução.
static func compare(source: String, translated: String, where := "") -> Array[String]:
	var errors: Array[String] = []
	var expected := placeholders(source)
	var found := placeholders(translated)
	if expected != found:
		errors.append("%s: marcadores %s, esperado %s" % [where, found, expected])
	if _edges(source) != _edges(translated):
		errors.append("%s: espaços nas pontas diferentes" % where)
	return errors


## Marcadores em ordem de aparição (%s e %d trocados de lugar mudam o sentido do formato).
static func placeholders(text: String) -> Array[String]:
	var found: Array[String] = []
	for hit in RegEx.create_from_string(PLACEHOLDER).search_all(text):
		found.append(hit.get_string())
	return found


static func _edges(text: String) -> Array:
	var stripped := text.strip_edges()
	if stripped.is_empty():
		return [text, ""]
	var start := text.find(stripped)
	return [text.substr(0, start), text.substr(start + stripped.length())]
