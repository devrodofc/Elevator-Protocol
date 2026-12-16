extends Control
## Dicas das Configurações. A dica nativa da Godot segue o mouse, não quebra linha e cobre o campo;
## esta fica abaixo do controle (ou acima, se não couber) e dentro da tela.

const FONT_SIZE := 8
const MAX_WIDTH_RATIO := 0.3
const PADDING := Vector2(5, 4)
const GAP := 3.0
const MARGIN := 2.0
const DELAY := 0.5
const META := &"menu_hint"

var box: Panel
var _label: Label
var _timer: Timer
var _target: Control


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box = Panel.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.063, 0.063, 0.063, 0.96)
	style.border_color = Color(0.91, 0.773, 0.278, 0.68)
	style.set_border_width_all(1)
	box.add_theme_stylebox_override("panel", style)
	box.hide()
	add_child(box)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_constant_override("line_spacing", 0)
	box.add_child(_label)
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = DELAY
	_timer.timeout.connect(func(): show_for(_target))
	add_child(_timer)


## Assume os tooltip_text autorados abaixo de root.
func attach(root: Node) -> void:
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.tooltip_text.is_empty():
			continue
		control.set_meta(META, control.tooltip_text)
		control.accessibility_description = control.tooltip_text
		control.tooltip_text = ""
		control.mouse_entered.connect(_entered.bind(control))
		control.mouse_exited.connect(dismiss)
		control.gui_input.connect(_control_input)
		control.visibility_changed.connect(dismiss)


func show_for(control: Control) -> void:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return
	var screen := get_viewport_rect()
	var max_width := floorf(screen.size.x * MAX_WIDTH_RATIO) - 2.0 * PADDING.x
	var text: String = control.get_meta(META)
	var font := _label.get_theme_font("font")
	var natural := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var width := minf(ceilf(natural) + 1.0, max_width)
	_label.text = text
	_label.size = Vector2(width, 0)
	var line_height := font.get_height(FONT_SIZE)
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, FONT_SIZE)
	var height := ceilf(maxf(measured.y, _label.get_line_count() * line_height))
	_label.position = PADDING
	_label.size = Vector2(width, height)
	box.size = _label.size + 2.0 * PADDING
	box.global_position = place(control.get_global_rect(), box.size, screen)
	box.show()


static func place(anchor: Rect2, hint_size: Vector2, screen: Rect2) -> Vector2:
	var x := clampf(anchor.position.x, screen.position.x + MARGIN, screen.end.x - MARGIN - hint_size.x)
	var y := anchor.end.y + GAP
	if y + hint_size.y > screen.end.y - MARGIN:
		y = anchor.position.y - GAP - hint_size.y
	return Vector2(x, y).floor()


func dismiss() -> void:
	_timer.stop()
	_target = null
	box.hide()


func _entered(control: Control) -> void:
	dismiss()
	_target = control
	if is_inside_tree():
		_timer.start()


func _control_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		dismiss()
