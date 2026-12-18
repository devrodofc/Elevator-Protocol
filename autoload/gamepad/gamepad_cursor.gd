extends CanvasLayer
## Cursor visível do ponteiro virtual do controle (ver GamepadSupport).
##
## Aparece na posição exata de `GamepadSupport.cursor` só enquanto o ponteiro virtual vale
## (`pointer_active()`): controle em uso, cena de clique, mouse livre e sem pausa. Some com mouse,
## teclado ou toque (o cursor do sistema volta) e no Dia 5 em primeira pessoa.
## Camada alta, acima de todas as telas, e não intercepta cliques.

## Altura do cursor, em pixels, numa janela de REFERENCE_HEIGHT de altura. Escala com a janela.
const CURSOR_SIZE := 56.0
const REFERENCE_HEIGHT := 1080.0
const TOP_LAYER := 128
const FILL := Color(0.898039, 0.882353, 0.835294, 1.0)
const FILL_HOVER := Color(0.909804, 0.772549, 0.278431, 1.0)
const OUTLINE := Color(0.062745, 0.062745, 0.062745, 0.95)
## Seta de papel, em fração da altura, com a ponta (ponto ativo) na origem.
const ARROW: PackedVector2Array = [
	Vector2(0.0, 0.0),
	Vector2(0.0, 0.82),
	Vector2(0.19, 0.64),
	Vector2(0.31, 0.95),
	Vector2(0.43, 0.90),
	Vector2(0.31, 0.60),
	Vector2(0.58, 0.60),
]
const OUTLINE_WIDTH := 0.09

## O desenho, um Control sem tamanho cuja origem é a ponta da seta.
var arrow: Control
## Altura atual do cursor, em unidades do viewport (a janela escala o conteúdo).
var height := 0.0
var hovering := false


func _ready() -> void:
	layer = TOP_LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	arrow = Control.new()
	arrow.name = "Arrow"
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.visible = false
	arrow.draw.connect(_draw_arrow)
	add_child(arrow)


## Altura do cursor em pixels da janela.
static func height_for_window(window_height: float) -> float:
	return CURSOR_SIZE * window_height / REFERENCE_HEIGHT


func _process(_delta: float) -> void:
	var support := get_parent()
	if support == null or not support.has_method(&"pointer_active"):
		arrow.visible = false
		return
	var window := Vector2(get_tree().root.size)
	var active: bool = support.pointer_active() and support.cursor.x >= 0.0 and window.y > 0.0
	arrow.visible = active
	if not active:
		return
	update_at(support.cursor, window)


## Posiciona e dimensiona o cursor para um ponteiro em pixels da janela.
func update_at(pointer: Vector2, window: Vector2) -> void:
	var to_viewport := get_tree().root.get_final_transform().affine_inverse()
	arrow.position = to_viewport * pointer
	var scale_y := get_tree().root.get_final_transform().get_scale().y
	var new_height := height_for_window(window.y) / maxf(scale_y, 0.0001)
	var new_hover := _over_clickable()
	if not is_equal_approx(new_height, height) or new_hover != hovering:
		height = new_height
		hovering = new_hover
		arrow.queue_redraw()


## Há um botão ativo (ou controle com mão de cursor) sob o ponteiro.
func _over_clickable() -> bool:
	var control := get_tree().root.gui_get_hovered_control()
	if control == null or control == arrow:
		return false
	if control is BaseButton:
		return not (control as BaseButton).disabled
	return control.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND


func _draw_arrow() -> void:
	var points := PackedVector2Array()
	for point in ARROW:
		points.append(point * height)
	var closed := points.duplicate()
	closed.append(points[0])
	arrow.draw_colored_polygon(points, FILL_HOVER if hovering else FILL)
	arrow.draw_polyline(closed, OUTLINE, maxf(OUTLINE_WIDTH * height, 1.0), true)
