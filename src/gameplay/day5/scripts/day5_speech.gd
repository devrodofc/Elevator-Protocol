extends Node
## Falas de personagens do Dia 5 no balão oficial do jogo (autoload Dialogue, dialogue.gd), com o
## nome do falante. Clique, Espaço/Enter ou → completam a digitação, passam a página e, na última,
## emitem `advanced`; ← volta a página. A dica "[Espaço/clique] continuar" aparece só no primeiro
## balão da cena. O estado global do balão é restaurado quando a fala fecha e quando a cena sai.
## Com um ator, o balão segue o falante: fica ao lado da cabeça projetada na câmera, com a ponta
## apontando para ela, dentro da tela e sem cobrir o falante. O corpo do balão é desenhado no
## estilo PAPER da arte original (fundo claro, borda escura, cantos chanfrados), do tamanho do
## texto. Sem ator (ou com o ator atrás da câmera), fica no alto, centralizado e sem ponta.

## A jogadora pediu a próxima fala (a atual já estava inteira, na última página).
signal advanced

## Largura máxima do texto e linhas por página, no espaço 640×360 da interface.
const MAX_TEXT_WIDTH := 168.0
const MIN_TEXT_WIDTH := 56.0
const MAX_LINES := 4
const PADDING := Vector2(9.0, 6.0)
## Comprimento da ponta, distância mínima da borda da tela e folga em volta do falante.
const TAIL := 14.0
const TAIL_BASE := 5.0
const MARGIN := 6.0
const GAP := 3.0
const FILL := Color8(251, 251, 251)
const BORDER := Color8(59, 59, 59)

var speaker: String = ""
var text: String = ""
## Quem fala agora; o balão segue a cabeça dele.
var actor: Node3D
## Retângulo do corpo do balão e ponta (coordenadas da interface); a ponta é Vector2.INF sem ator.
var body_rect: Rect2
var tail_tip: Vector2 = Vector2.INF
## Sala desenhada num SubViewport (recepção do Dia 5): a câmera dela e o mapa dos pixels do
## SubViewport para a interface. Sem câmera, vale a do próprio viewport, sem mapa.
var view_camera: Camera3D
var view_to_screen := Transform2D.IDENTITY
## D5-AJUSTES: recorte opcional (coordenadas da interface) do que o balão pode mostrar, para ele
## ficar "atrás" de algo da cena (a porta do E3, day5.gd). Devolve Rect2 (vazio: nada aparece) ou
## null (sem recorte). Avaliado a cada quadro.
var clip_provider: Callable
## Parte do balão (corpo e ponta) visível depois do recorte; igual ao balão inteiro sem recorte.
var visible_rect: Rect2
var _hint_used: bool = false
var _owns_balloon: bool = false
var _saved: Dictionary = {}
var _board_saved: Dictionary = {}
var _shape: BalloonShape


## Corpo do balão e ponta, desenhados atrás dos rótulos originais.
class BalloonShape:
	extends Control

	var outline := PackedVector2Array()

	func _draw() -> void:
		if outline.size() < 3:
			return
		draw_colored_polygon(outline, FILL)
		var closed := outline.duplicate()
		closed.append(outline[0])
		draw_polyline(closed, BORDER, 1.0)


func is_speaking() -> bool:
	return _owns_balloon and _balloon().is_open()


## Mostra `line` (texto original, traduzido pelo balão) dita por `who`, presa a `speaker_actor`
## quando há um. Repetir a fala atual não reinicia a digitação. Texto vazio fecha o balão.
func say(who: String, line: String, speaker_actor: Node3D = null) -> void:
	if line.is_empty():
		clear()
		return
	actor = speaker_actor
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
	_restyle_board()
	balloon.display_dialogue(who, line, true)
	layout()


func clear() -> void:
	speaker = ""
	text = ""
	actor = null
	if _owns_balloon:
		_owns_balloon = false
		_balloon().clear_dialogue()
	_restore_board()


func _process(_delta: float) -> void:
	if is_speaking():
		layout()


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


## Ajusta o balão ao texto da página e o posiciona junto ao falante. Chamado a cada quadro.
func layout() -> void:
	var board := _board()
	if _board_saved.is_empty():
		return
	var name_label: Label = board.get_node("NameLabel")
	var text_label: Label = board.get_node("TextLabel")
	var hint: Label = board.get_node("SkipHint")
	var width := clampf(_text_width(text_label, text_label.text), MIN_TEXT_WIDTH, MAX_TEXT_WIDTH)
	width = maxf(width, _text_width(name_label, name_label.text))
	if _balloon().show_continue_hint:
		width = maxf(width, _text_width(hint, hint.text))
	width = minf(width, MAX_TEXT_WIDTH)
	text_label.size.x = width
	var lines := _wrapped_lines(text_label, width)
	var name_height := _line_height(name_label) if name_label.visible else 0.0
	var text_height := _lines_height(text_label, lines)
	var hint_height := _line_height(hint) if _balloon().show_continue_hint else 0.0
	var size := Vector2(width, name_height + text_height + hint_height) + PADDING * 2.0
	_place(size)
	# Com recorte, o Board vira a janela visível (clip_contents) e o conteúdo é deslocado por
	# `offset` para continuar no mesmo lugar da tela.
	var clip: Variant = clip_provider.call() if clip_provider.is_valid() else null
	var content := body_rect
	if tail_tip != Vector2.INF:
		content = content.expand(tail_tip)
	visible_rect = content
	if clip is Rect2:
		visible_rect = content.intersection(clip) if content.intersects(clip) else Rect2()
	var window := visible_rect if clip is Rect2 else body_rect
	var offset := body_rect.position - window.position
	board.clip_contents = clip is Rect2 or _board_saved["clip_contents"]
	board.visible = visible_rect.has_area()
	name_label.position = PADDING + offset
	name_label.size = Vector2(width, name_height)
	text_label.position = PADDING + Vector2(0.0, name_height) + offset
	text_label.size = Vector2(width, text_height)
	hint.position = PADDING + Vector2(0.0, name_height + text_height) + offset
	hint.size = Vector2(width, hint_height)
	board.position = window.position
	board.size = window.size
	var tip := tail_tip - body_rect.position if tail_tip != Vector2.INF else Vector2.INF
	_shape.position = offset
	_shape.outline = _outline(Rect2(Vector2.ZERO, body_rect.size), tip)
	_shape.queue_redraw()


## Ponto da cabeça do ator (topo do sprite) e o retângulo dele na tela. Vazio: sem ator visível.
func _actor_on_screen(camera: Camera3D) -> Dictionary:
	if actor == null or not is_instance_valid(actor) or not actor.is_inside_tree():
		return {}
	var visual := actor.get_node_or_null("Sprite") as VisualInstance3D
	if visual == null:
		for child in actor.find_children("*", "VisualInstance3D", true, false):
			visual = child
			break
	var box: AABB
	if visual:
		box = visual.global_transform * visual.get_aabb()
	else:
		box = AABB(actor.global_position, Vector3(0.0, 1.7, 0.0))
	var head := box.get_center()
	head.y = box.end.y
	if camera.is_position_behind(head):
		return {}
	var rect := Rect2(view_to_screen * camera.unproject_position(head), Vector2.ZERO)
	for corner in 8:
		var point := box.get_endpoint(corner)
		if not camera.is_position_behind(point):
			rect = rect.expand(view_to_screen * camera.unproject_position(point))
	return {"head": view_to_screen * camera.unproject_position(head), "rect": rect}


## Escolhe onde o corpo fica: acima da cabeça (à direita ou à esquerda) ou ao lado do falante,
## sempre dentro da tela; prefere a posição que não cobre o falante.
func _place(size: Vector2) -> void:
	var screen := get_viewport().get_visible_rect()
	var inner := screen.grow(-MARGIN)
	var camera := view_camera if view_camera else get_viewport().get_camera_3d()
	var found := _actor_on_screen(camera) if camera else {}
	if found.is_empty():
		body_rect = Rect2(Vector2(screen.get_center().x - size.x * 0.5, inner.position.y), size)
		tail_tip = Vector2.INF
		return
	var head: Vector2 = found["head"]
	var speaker_rect: Rect2 = found["rect"]
	var above := head.y - GAP - TAIL * 0.6 - size.y
	var middle := head.y - size.y * 0.5
	var candidates: Array[Vector2] = [
		Vector2(head.x + TAIL * 0.5, above),
		Vector2(head.x - TAIL * 0.5 - size.x, above),
		Vector2(speaker_rect.end.x + GAP + TAIL, middle),
		Vector2(speaker_rect.position.x - GAP - TAIL - size.x, middle),
	]
	var best := Rect2()
	var best_cost := INF
	for index in candidates.size():
		var wanted := Rect2(candidates[index], size)
		var rect := _clamped(wanted, inner)
		var cost := rect.intersection(speaker_rect).get_area() * 4.0
		cost += rect.position.distance_to(wanted.position) + index
		if cost < best_cost:
			best_cost = cost
			best = rect
	body_rect = best
	tail_tip = head.clamp(inner.position, inner.end)
	if body_rect.grow(TAIL_BASE).has_point(tail_tip):
		tail_tip = Vector2.INF


func _clamped(rect: Rect2, inner: Rect2) -> Rect2:
	var top_left := rect.position.clamp(inner.position, (inner.end - rect.size).max(inner.position))
	return Rect2(top_left, rect.size)


## Contorno do corpo com cantos chanfrados e, se houver, a ponta inserida no lado mais próximo.
func _outline(rect: Rect2, tip: Vector2) -> PackedVector2Array:
	var c := 3.0
	var l := rect.position.x
	var t := rect.position.y
	var r := rect.end.x
	var b := rect.end.y
	# Sentido horário a partir do canto superior esquerdo: lados topo, direita, base, esquerda.
	var sides: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(l + c, t), Vector2(r - c, t)]),
		PackedVector2Array([Vector2(r, t + c), Vector2(r, b - c)]),
		PackedVector2Array([Vector2(r - c, b), Vector2(l + c, b)]),
		PackedVector2Array([Vector2(l, b - c), Vector2(l, t + c)]),
	]
	var side := -1
	if tip != Vector2.INF:
		if tip.y > b:
			side = 2
		elif tip.y < t:
			side = 0
		elif tip.x > r:
			side = 1
		else:
			side = 3
	var points := PackedVector2Array()
	for index in sides.size():
		var edge := sides[index]
		points.append(edge[0])
		if index == side:
			var along := (edge[1] - edge[0]).normalized()
			var length := edge[0].distance_to(edge[1])
			var foot := clampf(
				(tip - edge[0]).dot(along), TAIL_BASE + 2.0, length - TAIL_BASE - 2.0
			)
			points.append(edge[0] + along * (foot - TAIL_BASE))
			points.append(tip)
			points.append(edge[0] + along * (foot + TAIL_BASE))
		points.append(edge[1])
	return points


func _text_width(label: Label, value: String) -> float:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	return ceilf(font.get_string_size(tr(value), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 2.0


## Linhas da página inteira na largura dada. O Label, durante a digitação, só quebra os caracteres
## já visíveis (VC_CHARS_BEFORE_SHAPING); o balão tem o tamanho da página completa desde o início.
func _wrapped_lines(label: Label, width: float) -> int:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var flags := (
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	)
	var height := (
		font
		. get_multiline_string_size(
			tr(label.text), HORIZONTAL_ALIGNMENT_LEFT, width, size, -1, flags
		)
		. y
	)
	return maxi(roundi(height / font.get_height(size)), 1)


func _line_height(label: Label) -> float:
	return ceilf(label.get_theme_font("font").get_height(label.get_theme_font_size("font_size")))


func _lines_height(label: Label, lines: int) -> float:
	var spacing := label.get_theme_constant("line_spacing")
	return _line_height(label) * lines + spacing * (lines - 1) + 2.0


## Troca a arte fixa pelo corpo desenhado e dimensiona o texto para a paginação (MAX_LINES).
func _restyle_board() -> void:
	var board := _board()
	if _board_saved.is_empty():
		_board_saved = {
			"texture": board.texture,
			"position": board.position,
			"size": board.size,
			"clip_contents": board.clip_contents,
			"visible": board.visible,
		}
		for path in ["NameLabel", "TextLabel", "SkipHint"]:
			var label: Label = board.get_node(path)
			_board_saved[path] = Rect2(label.position, label.size)
		board.texture = null
		_shape = BalloonShape.new()
		_shape.name = "Day5BalloonShape"
		_shape.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board.add_child(_shape)
		board.move_child(_shape, 0)
	var text_label: Label = board.get_node("TextLabel")
	text_label.size = Vector2(MAX_TEXT_WIDTH, _lines_height(text_label, MAX_LINES))


func _restore_board() -> void:
	if _board_saved.is_empty():
		return
	var board := _board()
	if is_instance_valid(_shape):
		_shape.free()
	_shape = null
	board.texture = _board_saved["texture"]
	board.position = _board_saved["position"]
	board.size = _board_saved["size"]
	board.clip_contents = _board_saved["clip_contents"]
	board.visible = _board_saved["visible"]
	for path in ["NameLabel", "TextLabel", "SkipHint"]:
		var label: Label = board.get_node(path)
		var rect: Rect2 = _board_saved[path]
		label.position = rect.position
		label.size = rect.size
	_board_saved = {}


func _clicked(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	return click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT


func _balloon() -> CanvasLayer:
	return get_node("/root/Dialogue") as CanvasLayer


func _board() -> TextureRect:
	return _balloon().get_node("Board") as TextureRect


func _exit_tree() -> void:
	clear()
	if not _saved.is_empty():
		var balloon := _balloon()
		balloon.page_navigation = _saved["page_navigation"]
		balloon.show_continue_hint = _saved["show_continue_hint"]
