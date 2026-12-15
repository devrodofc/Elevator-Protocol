extends SceneTree
## Ferramenta de conferência visual (não é teste): renderiza vários ângulos do prólogo numa imagem.
## Precisa de janela (sem --headless):
## godot --path . -s res://src/gameplay/prologue/prologue_contact_sheet.gd -- <saida.png>

const Pro = preload("res://src/gameplay/prologue/prologue.gd")
const CELL := Vector2i(640, 360)

var _shots: Array[Dictionary] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://prologue_contact_sheet.png"
	_run(out)


func _run(out: String) -> void:
	var node: Node = (load("res://src/gameplay/prologue/prologue.tscn") as PackedScene).instantiate()
	node.auto_start = false
	root.add_child(node)
	await process_frame
	node.get_node("Overlay/Black").color.a = 0.0
	var walk = node.walk
	var tb: float = walk.seconds_a
	# t = instante da caminhada; phone = 0/1; yaw/pitch extra para olhar ao redor.
	var plan: Array[Dictionary] = [
		{"t": 2.0, "phone": 0.0, "label": "inicio (olhando a rua)"},
		{"t": 14.0, "phone": 1.0, "label": "caminhando com celular"},
		{"t": 14.0, "phone": 1.0, "label": "celular de perto", "lookdown": 1.0},
		{"t": walk.seconds_phone_away + 1.0, "phone": 0.0, "label": "predio aparece"},
		{"t": tb, "phone": 0.0, "label": "fim de A"},
		{"t": tb + walk.seconds_b, "phone": 0.0, "label": "diante da porta"},
		{"t": tb, "phone": 0.0, "label": "olhar para a rua (carros)", "extra_yaw": -90.0},
		{"t": tb + walk.seconds_b, "phone": 0.0, "label": "porta de perto", "fov": 40.0},
	]
	var sheet := Image.create(CELL.x * 2, CELL.y * 4, false, Image.FORMAT_RGB8)
	var step := 0
	for shot in plan:
		node.walk_time = shot["t"]
		node.phone.raise_amount = shot["phone"]
		node.camera.fov = shot.get("fov", 70.0)
		node._apply_walk(shot["t"])
		if shot.has("lookdown"):
			node.camera.rotation.x = deg_to_rad(-25.0)
		if shot.has("extra_yaw"):
			node.rig.rotation.y += deg_to_rad(shot["extra_yaw"])
		for i in 90:  # deixa pedestres e carros andarem
			await process_frame
		var image: Image = node.get_node("StreetViewport").get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(CELL.x, CELL.y, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i((step % 2) * CELL.x, (step / 2) * CELL.y))
		print("shot ", step, ": ", shot["label"])
		step += 1
	sheet.save_png(out)
	print("saved ", out)
	quit()
