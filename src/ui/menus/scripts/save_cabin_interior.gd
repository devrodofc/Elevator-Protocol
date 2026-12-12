extends Control
## Perspectiva frontal compartilhada. Os pontos usam as proporções da abertura.

const METAL := preload("res://src/gameplay/reception_25d/textures/elevator_01/metal.png")
const BACK_WALL := Rect2(0.19, 0.16, 0.62, 0.64)

@export var lamp_color := Color("ded1a2")
@export_range(0.0, 1.0) var lamp_intensity := 0.85
@export var wall_tint := Color("757d72")


func _ready() -> void:
	resized.connect(queue_redraw)


func _draw() -> void:
	var left := BACK_WALL.position
	var right := Vector2(BACK_WALL.end.x, left.y)
	var foot := BACK_WALL.end
	var heel := Vector2(left.x, foot.y)
	_surface([Vector2.ZERO, Vector2.RIGHT, right, left], Color("363e3a"))
	_surface([Vector2.ZERO, left, heel, Vector2.DOWN], Color("454d47"))
	_surface([Vector2.RIGHT, Vector2.ONE, foot, right], Color("333d39"))
	_surface([heel, foot, Vector2.ONE, Vector2.DOWN], Color("464842"))
	var wall := Rect2(left * size, BACK_WALL.size * size)
	draw_rect(wall, Color("555d54"))
	draw_texture_rect(METAL, wall, false, wall_tint)
	_surface([left, right, Vector2(0.75, 0.52), Vector2(0.25, 0.52)],
		Color(lamp_color, 0.09 * lamp_intensity))
	for x in [0.36, 0.64]:
		_seam(Vector2(x, left.y), Vector2(x, foot.y), Color("303932"))
		_seam(Vector2(x, left.y) + Vector2(1.0 / size.x, 0),
			Vector2(x, foot.y) + Vector2(1.0 / size.x, 0), Color("757c6c"))
	for x in [0.33, 0.5, 0.67]:
		_seam(Vector2(lerpf(left.x, right.x, x), foot.y), Vector2(x, 1), Color("303631"))
	_seam(Vector2(0.11, 0.89), Vector2(0.89, 0.89), Color("363a34"))
	_seam(heel, foot, Color("222b27"), 2.0)
	_seam(left, heel, Color("262e2a"))
	_seam(right, foot, Color("262e2a"))
	_surface([Vector2(0.30, 0.06), Vector2(0.70, 0.06),
		Vector2(0.66, 0.125), Vector2(0.34, 0.125)], Color("171f1d"))
	_surface([Vector2(0.32, 0.07), Vector2(0.68, 0.07),
		Vector2(0.65, 0.107), Vector2(0.35, 0.107)],
		Color("5a5544").lerp(lamp_color, lamp_intensity))
	_draw_fittings()


func _draw_fittings() -> void:
	var rail := [Vector2(0.03, 0.59), Vector2(0.19, 0.56), Vector2(0.81, 0.56)]
	for index in range(rail.size() - 1):
		_seam(rail[index] + Vector2(0, 0.014), rail[index + 1] + Vector2(0, 0.014),
			Color("2b312d"), 3.0)
		_seam(rail[index], rail[index + 1], Color("9a9b87"), 2.0)
	_surface([Vector2(0.84, 0.34), Vector2(0.95, 0.30),
		Vector2(0.95, 0.64), Vector2(0.84, 0.60)], Color("181f1d"))
	for row in range(4):
		for column in range(2):
			var center := Vector2(0.87 + column * 0.043, 0.39 + row * 0.053)
			var color := lamp_color if row == 2 and column == 0 else Color("7c8170")
			draw_circle(center * size, 1.4, color)


func _surface(points: Array, color: Color) -> void:
	var vertices := PackedVector2Array()
	for point: Vector2 in points:
		vertices.append(point * size)
	draw_colored_polygon(vertices, color)


func _seam(from: Vector2, to: Vector2, color: Color, width := 1.0) -> void:
	draw_line(from * size, to * size, color, width)
