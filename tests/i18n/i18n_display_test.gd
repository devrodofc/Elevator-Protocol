extends SceneTree
## I18N-1b: chaves reais passam pelos pontos centrais de exibição e saem em inglês; uma chave
## inexistente continua em português. Não grava preferências (Locale.apply_language).
##   godot --headless --path . -s res://tests/i18n/i18n_display_test.gd

const HUD := "res://src/gameplay/reception_25d/scripts/screen_hud.gd"
const STORY := "res://src/gameplay/reception_25d/scripts/story_director.gd"
const STORY_LINES := "res://src/gameplay/reception_25d/scripts/story_lines.gd"
const SUBTITLES := "res://src/gameplay/prologue/prologue_subtitles.gd"
const DAY5_ROOM := "res://src/gameplay/day5/scripts/day5_room.gd"
const DAY5_LINES := "res://src/gameplay/day5/scripts/day5_lines.gd"
const DAY5_SPEECH := "res://src/gameplay/day5/scripts/day5_speech.gd"
const MISSING := "Frase que não existe no CSV, de propósito."

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var locale := root.get_node("Locale")
	_check(locale.apply_language("en") == OK and TranslationServer.get_locale() == "en",
		"inglês aplicado sem gravar")
	await _speech()
	await _hud()
	await _report()
	await _prologue()
	_day5()
	print("I18N_DISPLAY_RESULT checks=%d failures=%d" % [_checks, _failures])
	quit(int(_failures > 0))


## Caixa de fala (balões, Marta do Prólogo): traduz antes de paginar.
func _speech() -> void:
	var dialogue: CanvasLayer = root.get_node("Dialogue")
	var line := "Eu sou a Marta, sua supervisora!"
	dialogue.display_dialogue("Marta", line)
	await process_frame
	var shown: String = dialogue._text_label.text
	_check(_english(line) and shown == tr(line), "fala: " + shown)
	dialogue.display_dialogue("", MISSING)
	await process_frame
	_check(dialogue._text_label.text == MISSING, "chave inexistente cai no português na fala")
	dialogue.clear_dialogue()


func _hud() -> void:
	var hud: CanvasLayer = load(HUD).new()
	root.add_child(hud)
	await process_frame
	hud.toast("Chamada perdida")
	_check(_english("Chamada perdida") and hud._toast.text == tr("Chamada perdida"),
		"HUD toast: " + hud._toast.text)
	hud.set_status("Aguarde o visitante")
	_check(hud.status_label.text == tr("Aguarde o próximo visitante...")
		and _english("Aguarde o próximo visitante..."), "HUD status: " + hud.status_label.text)
	hud.set_warnings(1, 3)
	_check(_english("Advertências: %d/%d")
		and hud.warnings_label.text == tr("Advertências: %d/%d") % [1, 3],
		"HUD advertências: " + hud.warnings_label.text)
	hud.toast(MISSING)
	_check(hud._toast.text == MISSING, "chave inexistente cai no português no HUD")
	hud.free()


## Relatório real do story_director, mostrado pelo HUD.
func _report() -> void:
	var presenter := GDScript.new()
	presenter.source_code = (
		"extends Node2D\nvar session := {\"served_count\": 4, \"wrong_dispatches\": 1}\n"
	)
	presenter.reload()
	var presentation: Node2D = presenter.new()
	var story: Node = load(STORY).new()
	story.presentation = presentation
	story.day = 1
	story.warnings = 2
	var text: String = story.report_text()
	var note: String = load(STORY_LINES).REPORT_NOTE[1]
	_check(_english("RELATÓRIO DO TURNO · DIA %d") and _english(note)
		and text.begins_with(tr("RELATÓRIO DO TURNO · DIA %d") % 1)
		and text.contains(tr("Atendidos: %d") % 4)
		and text.contains(tr("Advertências: %d/%d") % [2, 3]),
		"relatório traduz os modelos antes de formatar")
	var hud: CanvasLayer = load(HUD).new()
	root.add_child(hud)
	hud.show_report(text)
	var shown: String = hud._report_text.text
	_check(shown.begins_with(tr("RELATÓRIO DO TURNO · DIA %d") % 1),
		"relatório na tela: " + shown.get_slice("\n", 0))
	_check(shown.ends_with(tr(note)), "nota da Marta no relatório: " + tr(note))
	hud._report_done = true
	await process_frame
	await process_frame
	hud.free()
	story.free()
	presentation.free()


func _prologue() -> void:
	var subtitles: Control = load(SUBTITLES).new()
	root.add_child(subtitles)
	var line := "Eu precisava daquele emprego."
	subtitles.show_text(line, 0.01)
	await process_frame
	_check(_english(line) and subtitles._label.text == tr(line),
		"legenda do Prólogo: " + subtitles._label.text)
	subtitles.free()


## Fala do Dia 5 no balão oficial (D5-FINAL: antes legenda "%s: %s"): nome e texto traduzidos.
func _day5() -> void:
	var stub := GDScript.new()
	stub.source_code = (
		"extends CanvasLayer\nvar speech: Node\n"
		+ "func say(who: String, text: String, actor: Node3D = null) -> void:\n"
		+ "\tspeech.say(who, text, actor)\n"
	)
	stub.reload()
	var hud: CanvasLayer = stub.new()
	hud.speech = load(DAY5_SPEECH).new()
	root.add_child(hud.speech)
	var room: Node3D = load(DAY5_ROOM).new()
	room._hud = hud
	room._rescue_line_left = 1.0
	room._refresh_speech()
	var lines: GDScript = load(DAY5_LINES)
	var rescue: Dictionary = lines.RESCUE
	var dialogue: CanvasLayer = root.get_node("Dialogue")
	var shown: String = "".join(dialogue._pages)
	var speaker: String = dialogue.get_node("%NameLabel").text
	_check(
		_english(rescue["text"]) and shown == tr(rescue["text"])
		and speaker == tr(lines.speaker_name(rescue["speaker"])),
		"fala do Dia 5 no balão: %s: %s" % [speaker, shown]
	)
	room.free()
	hud.speech.free()
	hud.free()


## A chave tem tradução preenchida e diferente do português.
func _english(key: String) -> bool:
	return TranslationServer.translate(key) != key


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  ok   ", message)
	else:
		_failures += 1
		printerr("  FAIL ", message)
