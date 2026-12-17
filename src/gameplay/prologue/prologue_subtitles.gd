extends Control
## Legenda de pensamento: fonte e cor da narração do jogo, sem balão (distinta de NPC).

const FONT = preload("res://assets/fonts/pixeloid_sans.ttf")

var _label: Label
var _tween: Tween


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_label = Label.new()
	_label.add_theme_font_override("font", FONT)
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.9, 0.9, 0.88))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.set_anchors_preset(PRESET_FULL_RECT)
	_label.anchor_top = 0.82
	_label.offset_left = 40
	_label.offset_right = -40
	_label.offset_bottom = -16
	_label.modulate.a = 0.0
	add_child(_label)


## Mostra o texto (fade-in) e devolve quando ele deve sair da tela.
func show_text(text: String, fade: float) -> void:
	_label.text = tr(text)
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(_label, "modulate:a", 1.0, fade)
	await _tween.finished


func hide_text(fade: float) -> void:
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(_label, "modulate:a", 0.0, fade)
	await _tween.finished


func clear() -> void:
	_kill_tween()
	_label.modulate.a = 0.0
	_label.text = ""


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
