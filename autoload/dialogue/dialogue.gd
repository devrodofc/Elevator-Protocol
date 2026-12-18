extends CanvasLayer
## Caixa de fala global (autoload "Dialogue"). Só exibe; o jogador não responde.
##   Dialogue.display_dialogue("Carlos", "Andar 2, por favor.")
##   Dialogue.clear_dialogue()
## A fala fica na tela até clear_dialogue(), para o jogador ler enquanto decide.
##
## Fala maior que o balão é dividida em páginas: Espaço passa para a próxima.
##
## Falas aceleráveis (ex.: Marta) mostram o aviso "[Espaço] acelerar":
##   Dialogue.display_dialogue("Marta", texto, true)
##   await Dialogue.wait_for_advance(10.0)  # termina no tempo ou quando o jogador aperta Espaço

## Emitido quando o texto termina de aparecer.
signal finished

const SfxCatalog := preload("res://autoload/audio/sfx_catalog.gd")
const BLIP_EVERY := 3
const BLIP_GAP := 0.07
const BLIP_PITCH_JITTER := 0.03

## Letras por segundo. 0 = o texto aparece inteiro na hora.
@export var chars_per_second: float = 40.0
## Ação que acelera a fala (ui_accept = Espaço ou Enter).
@export var skip_action: StringName = &"ui_accept"

var page_navigation := false
var show_continue_hint := true
var visible_page := 0
var _tween: Tween
var _typing_multiplier := 1.0
var _skippable: bool = false
var _advance_requested: bool = false
var _dialogue_version: int = 0
## Páginas da fala atual (cada uma cabe no balão) e a que está na tela
var _pages: PackedStringArray = []
var _page: int = 0
var _live_ratio := 1.0
## Sprint 45.6: blip (G01) a cada BLIP_EVERY letras que a digitação revela, no máximo um a cada
## BLIP_GAP s de digitação; pitch por personagem (catálogo), variação de ±3%. Só acompanha o texto.
var _blip: AudioStreamPlayer
var _blip_pitch := 1.0
var _blip_chars := 0
var _blip_time := -1.0

@onready var _name_label: Label = %NameLabel
@onready var _text_label: Label = %TextLabel
@onready var _skip_hint: Label = %SkipHint


func _ready() -> void:
	clear_dialogue()


func display_dialogue(speaker: String, text: String, skippable: bool = false) -> void:
	_dialogue_version += 1
	_kill_tween()
	_skippable = skippable
	_advance_requested = false
	_name_label.text = tr(speaker)
	_name_label.visible = not speaker.is_empty()
	visible = true
	_typing_multiplier = 2.0 if speaker == "Marta" and text == "Bom, vamos começar?" else 1.0
	_blip_pitch = SfxCatalog.BLIP_PITCH.get(speaker, 1.0)
	# Traduz a fala inteira antes de paginar: as páginas são pedaços dela.
	_pages = _paginate(tr(text))
	_show_page(0)


func _show_page(index: int) -> void:
	_kill_tween()
	_page = index
	visible_page = index
	_skip_hint.visible = _skippable and show_continue_hint
	_skip_hint.text = "[Espaço/clique] continuar" if page_navigation else "[Espaço/clique] acelerar"
	_text_label.text = _pages[index]

	var char_count := _text_label.get_total_character_count()
	if chars_per_second <= 0.0 or char_count == 0:
		_on_text_complete()
		return

	_set_live_ratio(0.0)
	_tween = create_tween()
	_tween.tween_method(
		_set_live_ratio, 0.0, 1.0, char_count / (chars_per_second * _typing_multiplier)
	)
	_tween.finished.connect(_on_text_complete)


func clear_dialogue() -> void:
	_dialogue_version += 1
	_kill_tween()
	_skippable = false
	_advance_requested = true # encerra qualquer wait_for_advance() em andamento
	visible = false
	_pages.clear()
	_page = 0
	visible_page = 0
	_live_ratio = 1.0
	_name_label.text = ""
	_name_label.visible = false
	_text_label.text = ""
	_text_label.visible_ratio = 1.0
	_skip_hint.text = ""
	_skip_hint.visible = false


func is_open() -> bool:
	return visible


## Espera até max_seconds ou até o jogador apertar Espaço com a fala já completa.
## max_seconds <= 0: sem limite de tempo, espera só o jogador.
func wait_for_advance(max_seconds: float = 0.0) -> void:
	var version := _dialogue_version
	_advance_requested = false
	var elapsed := 0.0
	while (max_seconds <= 0.0 or elapsed < max_seconds) and not _advance_requested:
		await get_tree().process_frame
		if version != _dialogue_version:
			return
		elapsed += get_process_delta_time()
	_advance_requested = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event.is_action_pressed(skip_action) or _is_click_on_board(event)):
		return
	if visible_page != _page:
		_review_page(_page)
		get_viewport().set_input_as_handled()
		return
	var has_next_page: bool = _page < _pages.size() - 1
	if not _skippable and not has_next_page:
		return
	get_viewport().set_input_as_handled()
	_advance_live_page(has_next_page)


func _advance_live_page(has_next_page: bool) -> void:
	if _is_typing():
		if not _skippable:
			return
		# 1º aperto: completa o texto na hora
		_kill_tween()
		_on_text_complete()
	elif has_next_page:
		# Fala longa: próxima página
		_show_page(_page + 1)
	else:
		# Última página: encerra a espera
		_advance_requested = true


## A left click on the balloon works like the skip action (the 3D paper forwards its own clicks as ui_accept).
func _is_click_on_board(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return false
	var board := get_node_or_null("Board") as Control
	return board != null and board.get_global_rect().has_point(click.position)


func _on_text_complete() -> void:
	if not visible:
		return
	_set_live_ratio(1.0)
	var has_next_page: bool = _page < _pages.size() - 1
	_skip_hint.visible = show_continue_hint and (page_navigation or _skippable or has_next_page)
	_skip_hint.text = "[Espaço/clique] continuar"
	# A fala só "termina" na última página
	if not has_next_page:
		finished.emit()


func can_browse(direction: int) -> bool:
	var target := visible_page + direction
	return page_navigation and visible and target >= 0 and target < _pages.size()


func browse(direction: int) -> void:
	if not can_browse(direction):
		return
	# Ao sair da página atual pela direita, avance a fala como no Espaço.
	if direction == 1 and visible_page == _page:
		_advance_live_page(true)
	else:
		_review_page(visible_page + direction)


func _review_page(index: int) -> void:
	visible_page = index
	_text_label.text = _pages[index]
	_text_label.visible_ratio = _live_ratio if index == _page else 1.0


func _set_live_ratio(ratio: float) -> void:
	_live_ratio = ratio
	if visible_page == _page:
		_text_label.visible_ratio = ratio
	_type_blip(ratio)


## Só durante a digitação (0 < ratio < 1): completar o texto ou passar a página não soa.
func _type_blip(ratio: float) -> void:
	if ratio <= 0.0 or ratio >= 1.0 or visible_page != _page or _tween == null:
		_blip_chars = 0
		_blip_time = -1.0
		return
	var shown := int(ratio * _text_label.get_total_character_count())
	if shown - _blip_chars < BLIP_EVERY:
		return
	_blip_chars = shown
	# Tempo da própria digitação (para junto com a pausa), não o relógio.
	var now := _tween.get_total_elapsed_time()
	if _blip_time >= 0.0 and now - _blip_time < BLIP_GAP:
		return
	_blip_time = now
	var audio := get_node_or_null(^"/root/Audio")
	if audio == null:
		return
	if _blip == null:
		var stream: AudioStream = audio.sfx_stream(&"G01")
		if stream == null:
			return
		_blip = AudioStreamPlayer.new()
		_blip.name = "Blip"
		_blip.bus = &"SFX"
		_blip.stream = stream
		_blip.volume_db = SfxCatalog.SFX[&"G01"]["db"]
		add_child(_blip)
	_blip.pitch_scale = _blip_pitch * randf_range(1.0 - BLIP_PITCH_JITTER, 1.0 + BLIP_PITCH_JITTER)
	_blip.play()
	audio.sfx_count[&"G01"] = int(audio.sfx_count.get(&"G01", 0)) + 1


## Slice the original string at verified line/page boundaries, including its whitespace.
func _paginate_world(text: String) -> PackedStringArray:
	if text.is_empty():
		return PackedStringArray([""])
	var ends := TextServerManager.get_primary_interface().string_get_character_breaks(text, "pt")
	var pages := PackedStringArray()
	var offset := 0
	while offset < ends.size():
		var start := ends[offset - 1] if offset > 0 else 0
		var low := offset
		var high := ends.size() - 1
		var last_fit := offset
		while low <= high:
			var middle := (low + high) / 2
			_text_label.text = text.substr(start, ends[middle] - start)
			if _text_label.get_line_count() <= _text_label.get_visible_line_count():
				last_fit = middle
				low = middle + 1
			else:
				high = middle - 1
		var cut := last_fit
		if cut + 1 < ends.size() and not text[ends[cut]].strip_edges().is_empty():
			for index in range(cut, offset, -1):
				if text[ends[index] - 1].strip_edges().is_empty():
					if not text.substr(start, ends[index] - start).strip_edges().is_empty():
						cut = index
					break
		pages.append(text.substr(start, ends[cut] - start))
		offset = cut + 1
	return pages


## Divide o texto em páginas que cabem no balão. Cada página termina, se der, no fim de uma
## frase (. ! ? ...); senão, entre palavras.
func _paginate(text: String) -> PackedStringArray:
	_text_label.visible_ratio = 1.0
	if page_navigation:
		return _paginate_world(text)
	var pages: PackedStringArray = []
	_text_label.text = text
	if _text_label.get_line_count() <= _text_label.get_visible_line_count():
		pages.append(text)
		return pages

	var max_lines: int = maxi(1, _text_label.get_visible_line_count())
	var words: PackedStringArray = text.split(" ", false)
	var current: Array[String] = []
	var i := 0
	while i < words.size():
		current.append(words[i])
		_text_label.text = " ".join(current)
		if _text_label.get_line_count() > max_lines and current.size() > 1:
			current.pop_back()
			# Volta até o fim da última frase da página (sem deixar a página quase vazia)
			var cut: int = current.size()
			for j in range(current.size() - 1, current.size() / 2 - 1, -1):
				if current[j].ends_with(".") or current[j].ends_with("!") or current[j].ends_with("?"):
					cut = j + 1
					break
			pages.append(" ".join(current.slice(0, cut)))
			i -= current.size() - cut # as palavras depois do corte vão para a próxima página
			current.clear()
		else:
			i += 1
	if not current.is_empty():
		pages.append(" ".join(current))
	_balance_last_page(pages)
	return pages


## Evita a última página com 1-2 palavras soltas: passa o fim da página anterior para ela,
## cortando de preferência depois de uma vírgula ou fim de frase.
func _balance_last_page(pages: PackedStringArray) -> void:
	const MIN_WORDS := 4
	if pages.size() < 2:
		return
	var last: PackedStringArray = pages[-1].split(" ", false)
	if last.size() >= MIN_WORDS:
		return
	var previous: PackedStringArray = pages[-2].split(" ", false)
	var cut: int = previous.size() - (MIN_WORDS - last.size())
	for j in range(previous.size() - 2, maxi(0, previous.size() - 10), -1):
		var w: String = previous[j]
		if w.ends_with(",") or w.ends_with(".") or w.ends_with("!") or w.ends_with("?") or w.ends_with(":"):
			cut = j + 1
			break
	cut = clampi(cut, 1, previous.size() - 1)
	pages[-2] = " ".join(previous.slice(0, cut))
	pages[-1] = " ".join(previous.slice(cut)) + " " + pages[-1]


func _is_typing() -> bool:
	return _tween != null and _tween.is_running()


func _kill_tween() -> void:
	if _tween:
		_tween.kill()
		_tween = null
