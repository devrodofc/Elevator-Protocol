extends SceneTree

const Lines = preload("res://src/gameplay/reception_25d/scripts/story_lines.gd")
const PAPER_DIALOGUE := "res://src/gameplay/reception_25d/scripts/paper_dialogue.gd"
const BOOK := "Pediu o 5º andar? Mande para o 2º."
const PT := (
	"O Arquivo está passando por uma auditoria. Quem pedir o 5º, manda para o RH, queridinha."
	+ " Eles recebem toda a documentação."
)
const EN := (
	"The Archive is under audit. Whoever asks for the 5th, send them to HR, sweetheart."
	+ " They're taking in all the paperwork."
)

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var room := SubViewport.new()
	stage.add_child(room)
	var paper: Node3D = load(PAPER_DIALOGUE).new()
	paper.fixed_to_actor = true
	room.add_child(paper)
	var balloon: CanvasLayer = paper.dialogue
	var body: Label = balloon.get_node("Board/TextLabel")
	var line: Array = Lines.RULES[BOOK]
	_check(line == [PT, ""], "Archive uses the audit line and preserves the book key")
	var expected_lines := {"pt_BR": PT, "en": EN}
	for locale: String in expected_lines:
		TranslationServer.set_locale(locale)
		balloon.display_dialogue("Marta", line[0], true)
		_check(
			"".join(balloon._pages) == expected_lines[locale],
			"Complete translated speech in " + locale
		)
		for page in balloon._pages:
			body.text = page
			_check(
				body.get_line_count() <= body.get_visible_line_count(),
				"Archive rule page fits in " + locale
			)
	stage.free()
	print("DAY2_ARCHIVE_RESULT checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
