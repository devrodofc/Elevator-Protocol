extends Node
## Falas de personagens do Dia 5 no balão oficial do jogo (autoload Dialogue, dialogue.gd), com o
## nome do falante. Clique, Espaço/Enter ou → completam a digitação, passam a página e, na última,
## emitem `advanced`; ← volta a página. A dica "[Espaço/clique] continuar" aparece só no primeiro
## balão da cena. O estado global do balão é restaurado quando a cena sai.
## O balão preso ao ator (paper_dialogue.gd com fixed_to_actor) exige uma apresentação com RoomView
## num SubViewport, que o Subsolo 3D não tem; o balão da tela é o mesmo, sem editar os dois.

## A jogadora pediu a próxima fala (a atual já estava inteira, na última página).
signal advanced

var speaker: String = ""
var text: String = ""
var _hint_used: bool = false
var _owns_balloon: bool = false
var _saved: Dictionary = {}


func is_speaking() -> bool:
	return _owns_balloon and _balloon().is_open()


## Mostra `line` (texto original, traduzido pelo balão) dita por `who`. Repetir a fala atual não
## reinicia a digitação. Texto vazio fecha o balão.
func say(who: String, line: String) -> void:
	if line.is_empty():
		clear()
		return
	if is_speaking() and who == speaker and line == text:
		return
	var balloon := _balloon()
	if _saved.is_empty():
		_saved = {
			"page_navigation": balloon.page_navigation,
			"show_continue_hint": balloon.show_continue_hint,
		}
	speaker = who
	text = line
	_owns_balloon = true
	balloon.page_navigation = true
	balloon.show_continue_hint = not _hint_used
	_hint_used = true
	balloon.display_dialogue(who, line, true)


func clear() -> void:
	speaker = ""
	text = ""
	if _owns_balloon:
		_owns_balloon = false
		_balloon().clear_dialogue()


func _unhandled_input(event: InputEvent) -> void:
	if not is_speaking():
		return
	var balloon := _balloon()
	if event.is_action_pressed(&"ui_left"):
		balloon.browse(-1)
	elif (
		event.is_action_pressed(&"ui_accept")
		or event.is_action_pressed(&"ui_right")
		or _clicked(event)
	):
		next()
	else:
		return
	get_viewport().set_input_as_handled()


## Como o Espaço no jogo: completa o texto, passa a página ou, no fim, pede a próxima fala.
func next() -> void:
	var balloon := _balloon()
	if balloon.visible_page != balloon._page:
		balloon.browse(1)
	elif balloon._is_typing() or balloon.can_browse(1):
		balloon._advance_live_page(balloon.can_browse(1))
	else:
		advanced.emit()


func _clicked(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT


func _balloon() -> CanvasLayer:
	return get_node("/root/Dialogue") as CanvasLayer


func _exit_tree() -> void:
	clear()
	if not _saved.is_empty():
		var balloon := _balloon()
		balloon.page_navigation = _saved["page_navigation"]
		balloon.show_continue_hint = _saved["show_continue_hint"]
