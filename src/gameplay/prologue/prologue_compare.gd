extends SceneTree
## Ferramenta de conferência (não é teste): renderiza o 1º quadro 3D do tutorial (sem editá-lo) e o
## último quadro do prólogo, no mesmo viewport e fator inteiro, e grava lado a lado + diferença.
## Precisa de janela:
## godot --path . --resolution 1280x720 -s res://src/gameplay/prologue/prologue_compare.gd -- <saida.png>
const TUTORIAL := "res://src/gameplay/reception_25d/scenes/tutorial_3d.tscn"
const Walk = preload("res://src/gameplay/prologue/prologue_walk.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_run(args[0] if args.size() > 0 else "user://prologue_compare.png")


func _run(out: String) -> void:
	var out_dir := out.get_base_dir()
	var tutorial: Node = (load(TUTORIAL) as PackedScene).instantiate()
	root.add_child(tutorial)
	for i in 30:
		await process_frame
	# Luzes ligadas sem a gagueira de abertura, Marta no balcão como em _ready_tutorial.
	tutorial.director.lights_now(true)
	tutorial.marta.ground.show()
	tutorial.marta.orientation.face_when_idle(tutorial.marta.orientation.camera)
	for i in 120:
		await process_frame
	var tutorial_cam: Camera3D = tutorial.get_node("RoomViewport/Room/ReceptionCamera")
	var tutorial_image: Image = tutorial.get_node("RoomViewport").get_texture().get_image()
	var tutorial_post := (tutorial.get_node("RoomView") as Sprite2D).material != null
	print("tutorial cam global: ", tutorial_cam.global_position, " rot ", tutorial_cam.global_rotation_degrees, " fov ", tutorial_cam.fov)
	print("tutorial viewport size: ", tutorial.get_node("RoomViewport").size, " post: ", tutorial_post)
	tutorial.queue_free()
	await process_frame

	var node: Node = (load("res://src/gameplay/prologue/prologue.tscn") as PackedScene).instantiate()
	node.auto_start = false
	root.add_child(node)
	await process_frame
	node.get_node("Overlay/Black").color.a = 0.0
	node.walk.t_marta = node.walk.t_f
	node.walk_time = node.walk.end_time()
	node.marta.appear()
	node._apply_walk(node.walk_time)
	for i in 120:
		await process_frame
	var pro_image: Image = node.get_node("StreetViewport").get_texture().get_image()
	print("prologue cam global: ", node.camera.global_position, " rot ", node.camera.global_rotation_degrees, " fov ", node.camera.fov)
	print("prologue viewport size: ", node.get_node("StreetViewport").size)

	tutorial_image.convert(Image.FORMAT_RGB8)
	pro_image.convert(Image.FORMAT_RGB8)
	tutorial_image.resize(960, 540, Image.INTERPOLATE_NEAREST)
	pro_image.resize(960, 540, Image.INTERPOLATE_NEAREST)
	var size := tutorial_image.get_size()
	if pro_image.get_size() != size:
		pro_image.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
	var diff := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var sum_t := 0.0
	var sum_p := 0.0
	var sum_d := 0.0
	var changed := 0
	for y in size.y:
		for x in size.x:
			var a := tutorial_image.get_pixel(x, y)
			var b := pro_image.get_pixel(x, y)
			var d := absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			sum_t += a.get_luminance()
			sum_p += b.get_luminance()
			sum_d += d / 3.0
			if d > 0.12:
				changed += 1
			var v := clampf(d * 2.0, 0.0, 1.0)
			diff.set_pixel(x, y, Color(v, v, v))
	var n := float(size.x * size.y)
	print("luminância média tutorial=%.4f prólogo=%.4f | diferença média=%.4f | pixels com diferença>0.12: %.2f%%" % [sum_t / n, sum_p / n, sum_d / n, 100.0 * changed / n])
	var sheet := Image.create(size.x * 3, size.y, false, Image.FORMAT_RGB8)
	sheet.blit_rect(tutorial_image, Rect2i(Vector2i.ZERO, size), Vector2i(0, 0))
	sheet.blit_rect(pro_image, Rect2i(Vector2i.ZERO, size), Vector2i(size.x, 0))
	sheet.blit_rect(diff, Rect2i(Vector2i.ZERO, size), Vector2i(size.x * 2, 0))
	sheet.save_png(out)
	print("saved ", out)
	quit()
